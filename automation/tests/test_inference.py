"""Pi JSONL contract. No provider, credentials or actual process required."""
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import ANY, Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import inference


def event(**values):
    message = {"role": "assistant", "provider": "Strata", "model": "served-test",
               "stopReason": "stop", "usage": {"input": 10, "output": 20},
               "content": [{"type": "text", "text": "example-answer"}]}
    message.update(values)
    return json.dumps({"type": "message_end", "message": message})


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


class TestInference(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.logs = Path(tmp.name).resolve()
        self.pi = self.logs / "pi.cmd"
        self.pi.touch()
        env = patch.dict(os.environ, JSIG_PI_CMD=str(self.pi), PI_CODING_AGENT_DIR="original")
        env.start()
        self.addCleanup(env.stop)
        profile = patch.object(inference.strata, "profile",
                               return_value=("served-test", {"FIXTURE_TOKEN": "child-only"}))
        self.profile = profile.start()
        self.addCleanup(profile.stop)
        self.cmd = Mock(return_value=event())
        self.log = Mock()

    def generate(self, **kwargs):
        return inference.model("text & echo %PATH%", self.logs, self.log, self.cmd, require, **kwargs)

    def test_isolation_stdin_and_generation_log(self):
        self.assertEqual(self.generate(timeout=42), "example-answer")
        self.assertEqual(os.environ["PI_CODING_AGENT_DIR"], "original")
        agent, = self.profile.call_args.args
        args, options = self.cmd.call_args
        self.assertEqual(options["child_env"], {
            "PI_CODING_AGENT_DIR": str(agent), "FIXTURE_TOKEN": "child-only"})
        self.assertEqual(options["timeout"], 42)
        self.assertEqual(args[0].parent, agent.parent)
        self.assertNotEqual(args[0], agent)
        self.assertFalse(agent.parent.exists())
        self.assertNotIn("child-only", args)
        self.assertEqual("text & echo %PATH%", options["prompt"])
        self.assertNotIn(options["prompt"], args)
        self.assertEqual(args[args.index("--mode")+1], "json")
        for flag in ("--print", "--no-tools", "--no-extensions", "--no-session", "--no-themes",
                     "--no-skills", "--no-prompt-templates", "--no-context-files", "--provider",
                     "Strata", "--model", "served-test"):
            self.assertIn(flag, args)
        self.log.assert_called_with("generation", model="served-test", stop="stop",
                                    input_tokens=10, output_tokens=20, elapsed_ms=ANY)
        self.assertGreaterEqual(self.log.call_args.kwargs["elapsed_ms"], 0)
        for secret in ("child-only", "example-answer", "%PATH%"):
            self.assertNotIn(secret, str(self.log.mock_calls))

    def test_only_final_assistant_text(self):
        self.cmd.return_value = "\r\n".join([
            '{"type":"session"}', '{"type":"message_end","message":{"role":"user","content":"ignore"}}',
            '{"type":"message_update","delta":"private"}',
            event(content=[{"type": "thinking", "thinking": "private"},
                           {"type": "text", "text": "hello"}, {"type": "text", "text": " world"}]),
            '{"type":"agent_end","messages":[{"role":"assistant","content":"ignore"}]}'])
        self.assertEqual(self.generate(), "hello world")
        self.assertNotIn("private", str(self.log.mock_calls))

    def test_no_implicit_generation_or_retry(self):
        def inspect(*args, child_env, **kwargs):
            path = Path(child_env["PI_CODING_AGENT_DIR"]) / "settings.json"
            settings = json.loads(path.read_text(encoding="utf-8"))
            self.assertFalse(settings["compaction"]["enabled"])
            self.assertFalse(settings["retry"]["enabled"])
            self.assertEqual(settings["retry"]["provider"]["maxRetries"], 0)
            return event()
        self.cmd.side_effect = inspect
        self.generate()
        self.cmd.assert_called_once()

    def test_length_never_returns_partial_text_or_retries(self):
        self.cmd.return_value = event(stopReason="length", content=[])
        with self.assertRaises(inference.Truncated) as caught:
            self.generate()
        self.cmd.assert_called_once()
        self.assertEqual(caught.exception.model, "served-test")
        self.assertEqual(self.log.call_args.kwargs["stop"], "length")
        self.cmd.return_value = event()
        self.generate(expanded=True, expected_model=caught.exception.model)
        self.assertTrue(self.profile.call_args.kwargs["expanded"])
        self.assertEqual(self.cmd.call_count, 2)

    def test_reject_unpinned_and_changed_retry(self):
        for expected in (None, "different"):
            with self.assertRaisesRegex(RuntimeError, "model changed"):
                self.generate(expanded=True, expected_model=expected)
        self.cmd.assert_not_called()

    def test_malformed_incomplete_and_ambiguous_events(self):
        for stream in ("", "not JSON", "{}", '{"type":"agent_end"}', event()+"\n"+event(),
                       event()+"\n{", '{"type":"message_end","type":"bad"}', event(usage=None),
                       event(usage={"input": True, "output": -1}), event(stopReason="private"),
                       event(stopReason="error", errorMessage="private"), event(stopReason="aborted"),
                       event(stopReason="toolUse"), event(model="private"), event(provider="other"),
                       event(content=[{"type": "text", "text": 13}]), event(content=[]),
                       event(content=[{"type": "toolCall", "name": "private"}])):
            with self.subTest(stream=stream), self.assertRaises(RuntimeError) as caught:
                self.cmd.return_value = stream
                self.generate()
            self.assertNotIsInstance(caught.exception, inference.Truncated)
            self.assertNotIn("private", str(caught.exception))
            self.assertNotIn("private", str(self.log.mock_calls))

    def test_setup_messages_before_the_reply_are_ignored(self):
        setup = [json.dumps({"type": "message_end", "message": {"role": role, "content": "private"}})
                 for role in ("system", "custom", "user")]
        self.cmd.return_value = "\n".join([*setup, event()])
        self.assertEqual(self.generate(), "example-answer")

    def test_unusable_reply_is_distinct_from_provider_error(self):
        for stream, expected in ((event(content=[]), inference.BadReply),
                                 (event(content=[{"type": "thinking"}]), inference.BadReply),
                                 (event(stopReason="toolUse"), inference.ToolCall),
                                 (event(stopReason="error", errorMessage="private"), RuntimeError),
                                 (event(stopReason="aborted"), RuntimeError)):
            self.cmd.return_value = stream
            with self.subTest(stream=stream), self.assertRaises(expected) as caught:
                self.generate()
            if expected is RuntimeError:
                self.assertNotIsInstance(caught.exception, inference.Unreadable)

    def test_profile_cleanup_on_failure(self):
        self.profile.side_effect = inference.strata.SelectionError("metadata unavailable")
        with self.assertRaises(inference.strata.SelectionError):
            self.generate()
        self.cmd.assert_not_called()
        self.assertEqual(list(self.logs.iterdir()), [self.pi])
        self.profile.side_effect = None
        self.cmd.side_effect = TimeoutError
        with self.assertRaises(TimeoutError):
            self.generate()
        self.assertEqual(list(self.logs.iterdir()), [self.pi])
