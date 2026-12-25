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
        self.server.replies = [(200, {"data": [row("other-private-name")]})]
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
        self.assertEqual(strata.select(self.provider, {"data": data}), Q8)
        data = [row(Q4, "unloaded"), row(Q8)]
        self.assertEqual(strata.select(self.provider, {"data": data}), Q8)

    def test_no_implicit_model_or_quantization_switch(self):
        for data in ([], [row(Q4, "unloaded")], [row(Q4), row(Q8)],
                     [row(Q4), row(Q4)], [row(Q4, alias_of=Q8)],
                     [row("qwen4-current", aliases=[Q4, Q8])],
                     [row(Q4, loaded=False)], [row(Q4, "loading")],
                     [row(Q4), row("other", alias_of=Q8)],
                     [row("qwen4-unregistered")], [{"id": Q4}], [row("unsafe&name")]):
            with self.subTest(data=data), self.assertRaises(strata.SelectionError):
                strata.select(self.provider, {"data": data})
        registry = {"models": [{"id": Q8}]}
        with self.assertRaises(strata.SelectionError):
            strata.select(registry, {"data": [row(Q4, aliases=[Q8])]})
        for name in ("other-model", "qwen4-%PATH%", "qwen4-a&b", "qwen4-bad name"):
            with self.assertRaises(strata.SelectionError):
                strata.select({"models": [{"id": name}]}, {"data": [row(name)]})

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
