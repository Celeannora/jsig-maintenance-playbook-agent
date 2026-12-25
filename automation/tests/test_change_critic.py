"""Offline critic contracts. No live queue, model, commands or repository writes."""
import hashlib
import json
from pathlib import Path
import re
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import change_critic as critic
import quality


def approval(review_id, decision="ACCEPT", recipe="variance-record-location"):
    """Synthetic verdict for fake Pi callers, not a production fallback."""
    topic, preserve = critic.TERMS[recipe]
    result = {"ACCEPT": "PASS", "REVISE": "FAIL", "DEFER": "UNKNOWN"}[decision]
    reason = {"ACCEPT": f"The {topic} change handles the previously omitted case.",
              "REVISE": f"The {topic} change still drops the final field.",
              "DEFER": f"The required {topic} consumer behavior is undocumented."}[decision]
    return json.dumps({
        "review_id": review_id, "decision": decision,
        "change": {"evidence": "E1", "result": result, "reason": reason},
        "challenge": {
            "evidence": "E2", "result": "PASS",
            "steelman": "The original works when the environment already uses Unicode.",
            "case": f"An existing {topic} record contains accented names and trailing spaces.",
            "expected": f"Preserve {preserve} and retain accented names without changing field order.",
        },
    })


BASE, TREE = "a" * 40, "b" * 40
PATH = "execution-plan/tools/example.py"
PRIVATE = "unrelated-private-file-content"
OLD, NEW = "read_text()", "read_text(encoding='utf-8')"
INFO = dict(recipe="python-json-utf8", priority=1, title="Use explicit encoding",
            evidence="A locale default corrupts accented text.", steelman="Unicode hosts work.",
            acceptance="Retain accented names.", preserve="Keep existing field order.")


class ChangeCriticTests(unittest.TestCase):
    def setUp(self):
        self.recipe = SimpleNamespace(paths=lambda: [PATH], info=lambda path: INFO,
                                      examples=lambda path: (OLD, NEW),
                                      repair=lambda path, data: data.replace(OLD.encode(), NEW.encode()))
        modules = patch.dict(sys.modules, code_repairs=self.recipe, report_repairs=self.recipe)
        modules.start()
        self.addCleanup(modules.stop)
        before = f"{PRIVATE}\r\n{OLD}\r\n".encode()
        after = self.recipe.repair(PATH, before)
        self.plan = dict(INFO, id="JOB-" + "f" * 16, path=PATH, paths=[PATH], track="code",
                         before=before, after=after, fingerprint="c" * 64,
                         before_sha256=hashlib.sha256(before).hexdigest(),
                         after_sha256=hashlib.sha256(after).hexdigest())
        self.token = critic.review_id(self.plan, BASE, TREE)
        self.reply = json.loads(approval(self.token, recipe=INFO["recipe"]))

    def validate(self, **changes):
        return critic.validate_review(json.dumps(self.reply | changes), self.plan, BASE, TREE)

    def test_bounded_static_proof_both_tracks(self):
        for track in ("report", "code"):
            plan = self.plan | {"track": track}
            prompt = critic.review_prompt(plan, BASE, TREE)
            self.assertTrue(prompt.startswith("Independent change critic:"))
            token = re.search(r'"review_id":"([0-9a-f]{16})"', prompt)[1]
            self.assertLess(len(prompt), 8192)
            for text in (OLD, NEW, INFO["preserve"], INFO["steelman"]):
                self.assertIn(text, prompt)
            self.assertNotIn(PRIVATE, prompt)
            self.assertIsNone(critic.validate_review(approval(token, recipe=INFO["recipe"]), plan, BASE, TREE))

    def test_replay_binds_plan_base_tree_and_evidence(self):
        self.assertEqual(self.token, critic.review_id(dict(reversed(self.plan.items())), BASE, TREE))
        for plan, base, tree in ((self.plan, TREE, BASE), (self.plan, BASE, "d" * 40),
                                 (self.plan, "e" * 40, TREE),
                                 (self.plan | {"id": "JOB-" + "a" * 16}, BASE, TREE),
                                 (self.plan | {"fingerprint": "e" * 64}, BASE, TREE)):
            with self.assertRaises(ValueError):
                critic.validate_review(json.dumps(self.reply), plan, base, tree)
        self.recipe.examples = lambda path: ("read_text()", "encoding='utf-8'")
        with self.assertRaises(ValueError):
            self.validate()

    def test_reject_unknown_prose_scope_digest_or_unverified_change(self):
        altered = self.plan["after"] + b"more"
        for changes in ({"evidence": PRIVATE}, {"title": "x" * 10000}, {"unknown": PRIVATE},
                        {"before": b"changed"}, {"after_sha256": "0" * 64}, {"path": ".."},
                        {"paths": [PATH, "other"]}, {"track": "extra"}, {"references": [PRIVATE]},
                        {"after": altered, "after_sha256": hashlib.sha256(altered).hexdigest()}):
            with self.assertRaises(ValueError) as error:
                critic.review_prompt(self.plan | changes, BASE, TREE)
            self.assertNotIn(PRIVATE, str(error.exception))
        for examples in ((OLD, "wrong"), ("wrong", NEW), (PRIVATE, PRIVATE), (OLD, "a" * 1201)):
            self.recipe.examples = lambda path: examples
            with self.assertRaises(ValueError):
                critic.review_prompt(self.plan, BASE, TREE)

    def test_only_consistent_verdicts_and_specific_preservation_case(self):
        case, change = self.reply["challenge"], self.reply["change"]
        for update in ({"decision": "accept"}, {"decision": "DEFER"}, {"decision": "REVISE"},
                       {"challenge": None}, {"edits": []}, {"review_id": "wrong"},
                       {"change": change | {"evidence": "E2"}},
                       {"challenge": case | {"evidence": "E1"}},
                       {"challenge": case | {"result": "FAIL"}},
                       {"change": change | {"reason": "First thing sounds good"}},
                       {"challenge": case | {"case": "Second thing sounds good"}},
                       {"challenge": case | {"expected": "Third thing sounds good"}},
                       {"challenge": case | {"expected": case["case"]}},
                       {"challenge": case | {"steelman": "fine"}},
                       {"challenge": case | {"case": "control\ncharacter diagnostic detail"}},
                       {"change": change | {"result": "UNKNOWN"}}):
            with self.assertRaises(ValueError) as error:
                self.validate(**update)
            self.assertNotIsInstance(error.exception, quality.Revise)

    def test_revise_and_defer_are_distinct_and_do_not_echo(self):
        for decision, exception in (("REVISE", quality.Revise), ("DEFER", quality.Defer)):
            reply = json.loads(approval(self.token, decision, INFO["recipe"]))
            reply["change"]["reason"] += PRIVATE
            with self.assertRaises(exception) as error:
                self.validate(**reply)
            self.assertNotIn(PRIVATE, str(error.exception))
        with self.assertRaises(quality.Revise):
            self.validate(decision="REVISE", challenge=self.reply["challenge"] | {"result": "FAIL"})

    def test_bad_json_or_duplicate_keys_never_approve(self):
        for raw in (None, "[]", PRIVATE, "x" * 8193, '{"decision":"ACCEPT",' + approval(self.token)[1:]):
            with self.assertRaises(ValueError) as error:
                critic.validate_review(raw, self.plan, BASE, TREE)
            self.assertNotIn(PRIVATE, str(error.exception))
