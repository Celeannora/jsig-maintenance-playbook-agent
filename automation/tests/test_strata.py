"""Strata contract tests. Only synthetic profiles and a loopback HTTP fixture."""

from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from threading import Thread
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "automation"))
import strata

Q4 = "qwen4-35b-a3b-ud-q4_k_xl"
Q8 = "qwen4-35b-a3b-ud-q8_k_xl"
MUSE = "Muse-Glimmer"


def row(name, status="loaded", **extra):
    return dict(id=name, object="model", owned_by="strata", status={"value": status},
                architecture={"output_modalities": ["text"]}, **extra)


def fixture(test, home):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            self.server.requests.append((self.path, self.headers.get("Authorization")))
            code, data = self.server.replies.pop(0) if self.server.replies else (500, {})
            body = data if isinstance(data, bytes) else json.dumps(data).encode()
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            if code == 302:
                self.send_header("Location", "/not-allowed")
            self.end_headers()
            self.wfile.write(body)

    server = HTTPServer(("127.0.0.1", 0), Handler)
    server.requests = []
    server.replies = [(200, {"data": [row(Q4)]}), (200, {"data": [row(Q8)]})]
    thread = Thread(target=server.serve_forever, args=(0.02,), daemon=True)
    thread.start()
    test.addCleanup(server.server_close)
    test.addCleanup(thread.join)
    test.addCleanup(server.shutdown)
    config = home / ".pi" / "agent" / "models.json"
    config.parent.mkdir(parents=True)
    server.provider = dict(baseUrl=f"http://127.0.0.1:{server.server_port}/v1",
                           apiKey="fixture-only", models=[{"id": Q4}, {"id": Q8}])
    config.write_text(json.dumps({"providers": {"Strata": server.provider}}), encoding="utf-8")
    return server


class TestStrata(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name).resolve()
        self.server = fixture(self, self.home)
        self.provider = self.server.provider
        home = patch.object(Path, "home", return_value=self.home)
        home.start()
        self.addCleanup(home.stop)

    def configure(self, provider):
        config = self.home / ".pi" / "agent" / "models.json"
        config.write_text(json.dumps({"providers": {"Strata": provider}}), encoding="utf-8")
        return config

    def isolated(self, name):
        directory = self.home / name
        directory.mkdir()
        chosen, env = strata.profile(directory)
        self.assertEqual(set(env), {"PI_CODING_AGENT_DIR", "JSIG_STRATA_API_KEY"})
        self.assertEqual(env["PI_CODING_AGENT_DIR"], str(directory))
        contents = (directory / "models.json").read_text(encoding="utf-8")
        self.assertNotIn("fixture-only", contents)
        providers = json.loads(contents)["providers"]
        self.assertEqual(list(providers), ["Strata"])
        provider = providers["Strata"]
        self.assertEqual(provider["apiKey"], "JSIG_STRATA_API_KEY")
        self.assertEqual(provider["api"], "openai-completions")
        self.assertEqual([m["id"] for m in provider["models"]], [chosen])
        return env, provider["models"][0]

    def test_cli_metadata_only(self):
        cmd = [sys.executable, "-B", ROOT / "automation/orchestrator.py", "--check-model"]
        env = dict(os.environ, HOME=str(self.home), USERPROFILE=str(self.home),
                   JSIG_LOG_DIR=str(self.home / "logs"))
        before = list(self.home.rglob("*"))
        for expected in (Q4, Q8):
            result = subprocess.run(cmd, cwd=self.home, env=env, text=True,
                                    capture_output=True, timeout=15)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.strip(), "Strata/" + expected)
        self.assertEqual(self.server.requests, [("/v1/models", None)] * 2)
        self.assertEqual(list(self.home.rglob("*")), before)
        self.server.replies = [(200, {"data": [row("other-private-name"), row(Q4)]})]
        result = subprocess.run(cmd, cwd=self.home, env=env, text=True,
                                capture_output=True, timeout=15)
        self.assertNotEqual(result.returncode, 0)
        for private in ("other-private-name", "fixture-only", "127.0.0.1", str(self.home)):
            self.assertNotIn(private, result.stdout + result.stderr)
        dry = subprocess.run([*cmd, "--dry-run"], cwd=self.home, env=env, capture_output=True)
        self.assertNotEqual(dry.returncode, 0)
        self.assertEqual(len(self.server.requests), 3)

    def test_alias_image_and_unloaded_rows(self):
        image = row("image")
        image["architecture"]["output_modalities"] = ["image"]
        data = [row(Q4, aliases=["fast", Q8]), row("fast", alias_of=Q4),
                row(Q8, alias_of=Q4), image]
        self.assertEqual(strata.select(self.provider, {"data": data}), Q4)
        data = [row("qwen4-current"), row(Q8, alias_of="qwen4-current"), image]
        self.assertEqual(strata.select(self.provider, {"data": data}), "qwen4-current")
        data = [row(Q4, "unloaded"), row(Q8)]
        self.assertEqual(strata.select(self.provider, {"data": data}), Q8)

    def test_canonical_unregistered_ids(self):
        for name in (MUSE, "studio/Muse-Glimmer.gguf", "qwen4-unregistered", "other-model"):
            data = [row(name, aliases=[Q4, Q8]), row(Q8, alias_of=name)]
            self.assertEqual(strata.select({}, {"data": data}), name)

    def test_no_implicit_model_switch(self):
        foreign = dict(row(MUSE), owned_by="other")
        media = dict(row(MUSE), architecture={"output_modalities": ["audio"]})
        for data in ([], [row(Q4, "unloaded")], [row(Q4), row(Q8)],
                     [row(Q4), row(Q4)], [row(Q4, alias_of=Q8)],
                     [foreign], [media], [row(Q4, alias_of=Q4)],
                     [row(Q4, loaded=False)], [row(Q4, "loading")],
                     [row(Q4), row("other", alias_of=Q8)],
                     [row("unsafe&name")], [None], [row(MUSE, aliases="invalid")]):
            with self.subTest(data=data), self.assertRaises(strata.SelectionError):
                strata.select(self.provider, {"data": data})
        for name in ("../bad", "Strata/bad", "-model", "A//B", "a/b/c", "x\ny",
                     "qwen4-%PATH%", "qwen4-a&b", "qwen4-bad name", "x;test", "x!"):
            with self.assertRaises(strata.SelectionError):
                strata.select({"models": [{"id": name}]}, {"data": [row(name)]})

    def test_health_is_exact_and_not_catalog_fallback(self):
        listing = {"data": [{"id": MUSE}]}
        health = {"service": "strata", "loaded": True, "model": MUSE}
        for invalid in (dict(health, service="other"), dict(health, model=Q8),
                        dict(health, loaded=1), dict(health, loaded=False), {}):
            self.server.replies = [(200, listing), (200, invalid)]
            with self.assertRaisesRegex(strata.SelectionError, "health"):
                strata.resolve()
        self.server.replies = [(200, listing), (200, health)]
        self.assertEqual(strata.resolve(), MUSE)
        self.assertEqual(self.server.requests[-2:], [("/v1/models", None), ("/health", None)])
        self.server.replies = [(200, {"data": [{"id": MUSE}, {"id": Q8}]})]
        with self.assertRaisesRegex(strata.SelectionError, "Ambiguous"):
            strata.resolve()

    def test_fresh_private_profile_ignores_unrelated_models_and_commands(self):
        config = self.configure(dict(self.provider, models=[
            {"id": Q4, "reasoning": True, "baseUrl": "https://never.invalid/v1",
             "compat": {"supportsStore": True}, "headers": {"A": "!never-run"}}],
            headers={"B": "!never-run"}, api="untrusted-api",
            compat={"supportsStore": False, "openRouterRouting": {"only": ["invalid"]}}))
        before = config.read_bytes()
        self.server.replies = [(200, {"data": [row(Q4)]}),
                               (200, {"data": [row(MUSE, max_model_len=65536, context_length=32768,
                                                   limit={"context": 16384, "output": 8192})]})]
        env, first = self.isolated("first")
        self.assertEqual(env[strata.KEY_ENV], "fixture-only")
        self.assertTrue(first["reasoning"])
        self.assertNotIn("baseUrl", first)
        self.assertNotIn("headers", first)
        self.assertEqual(first["compat"], {"supportsStore": True})
        _, second = self.isolated("second")
        self.assertEqual(second, {"id": MUSE, "input": ["text"], "reasoning": False,
                                  "contextWindow": 16384, "maxTokens": 4096,
                                  "compat": {"supportsStore": False}})
        self.assertEqual(config.read_bytes(), before)
        self.assertNotEqual(os.environ.get(strata.KEY_ENV), "fixture-only")

    def test_no_model_list_and_invalid_limits(self):
        self.configure({"baseUrl": self.provider["baseUrl"]})
        self.server.replies = [(200, {"data": [row(MUSE, context_length=-1, max_model_len=True,
                                                  limit={"context": 2**50, "output": "1000"})]})]
        env, model = self.isolated("agent")
        self.assertEqual(env[strata.KEY_ENV], "strata-local")
        self.assertEqual(model["contextWindow"], 8192)
        self.assertEqual(model["maxTokens"], 2048)

    def test_adaptive_budgets_and_expanded_caps(self):
        for context, default, expanded in ((1, 1, 1), (1024, 256, 512), (8192, 2048, 4096),
                                           (16384, 4096, 8192), (32768, 8192, 16384),
                                           (65536, 8192, 16384)):
            model = row(MUSE, context_length=context)
            with self.subTest(context=context):
                self.assertEqual(strata._model({}, model)["maxTokens"], default)
                self.assertEqual(strata._model({}, model, expanded=True)["maxTokens"], expanded)
        model = row(MUSE, limit={"context": 65536, "output": 7000})
        settings = {"models": [{"id": MUSE, "contextWindow": 16384, "maxTokens": 6000}]}
        self.assertEqual(strata._model(settings, model)["maxTokens"], 4096)
        self.assertEqual(strata._model(settings, model, expanded=True)["maxTokens"], 6000)
        self.assertEqual(strata._model({}, model, expanded=True)["maxTokens"], 7000)
        self.assertEqual(strata._model(settings, row(MUSE, max_model_len=8192))["maxTokens"], 2048)

    def test_expanded_profile(self):
        self.server.replies = [(200, {"data": [row(MUSE, context_length=32768)]})]
        directory = self.home / "expanded"
        directory.mkdir()
        strata.profile(directory, expanded=True)
        profile = json.loads((directory / "models.json").read_text(encoding="utf-8"))
        self.assertEqual(profile["providers"]["Strata"]["models"][0]["maxTokens"], 16384)

    def test_no_auth_leak_to_plain_lan_or_commands(self):
        remote = dict(self.provider, baseUrl="http://192.0.2.1:1234/v1")
        self.configure(remote)
        with patch.object(strata, "metadata", return_value={"data": [row(MUSE)]}):
            env, _ = self.isolated("plain")
        self.assertEqual(env[strata.KEY_ENV], "strata-local")
        with self.assertRaisesRegex(strata.SelectionError, "HTTPS"):
            strata._key(remote)
        for index, key in enumerate(("!never-run", "ENV_API_KEY")):
            self.configure(dict(self.provider, apiKey=key))
            with self.assertRaisesRegex(strata.SelectionError, "authentication"):
                self.isolated(f"unsafe{index}")
            self.assertFalse((self.home / f"unsafe{index}" / "models.json").exists())

    def test_only_one_transient_retry(self):
        with patch.object(strata.time, "sleep"):
            self.server.replies = [(503, {}), (200, {"data": [row(MUSE)]})]
            self.assertEqual(strata.resolve(), MUSE)
            self.server.replies = [(500, {}), (502, {}), (200, {"data": [row(MUSE)]})]
            with self.assertRaisesRegex(strata.SelectionError, "unavailable"):
                strata.resolve()
            self.assertEqual(len(self.server.replies), 1)
            with patch.object(strata.http.client.HTTPConnection, "request",
                              side_effect=ConnectionRefusedError("private-address")) as request:
                with self.assertRaisesRegex(strata.SelectionError, "^Strata connection refused$"):
                    strata.resolve()
                self.assertEqual(request.call_count, 2)

    def test_refuse_redirect_large_body_and_invalid_urls(self):
        self.server.replies = [(302, {}), (200, b"x" * (strata.MAX_BODY + 1))]
        for _ in range(2):
            with self.assertRaises(strata.SelectionError):
                strata.metadata(self.provider)
        for bad in ("file:///v1", "http://user@localhost/v1", "http://localhost/v1?x",
                    "http://localhost/other", "http://localhost/v1#fragment"):
            with self.assertRaises(strata.SelectionError):
                strata.metadata(dict(self.provider, baseUrl=bad))
        self.assertEqual(self.server.requests, [("/v1/models", None)] * 2)

    def test_existing_literal_key_only_after_auth_challenge(self):
        self.server.replies = [(401, {}), (200, {"data": [row(Q4)]}), (401, {})]
        self.assertEqual(strata.metadata(self.provider)["data"][0]["id"], Q4)
        with self.assertRaises(strata.SelectionError):
            strata.metadata(dict(self.provider, apiKey="!never-run"))
        self.assertEqual([auth for _, auth in self.server.requests],
                         [None, "Bearer fixture-only", None])

    def test_timeout_and_parse_failure_are_sanitized(self):
        with patch.object(Path, "home", return_value=self.home):
            with patch.object(strata.http.client.HTTPConnection, "request",
                              side_effect=TimeoutError("private-url")):
                with self.assertRaises(strata.SelectionError) as caught:
                    strata.resolve()
                self.assertNotIn("private-url", str(caught.exception))
            self.server.replies = [(200, b'{"data":[], "data":[]}')]
            with self.assertRaises(strata.SelectionError):
                strata.resolve()
