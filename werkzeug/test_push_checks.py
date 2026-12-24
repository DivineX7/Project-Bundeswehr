"""Fast checks of push retries, independent of Godot and the game."""
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

import tests as runner


class PushChecksTest(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.stage = Path(tmp.name)
        self.path = self.stage / ("a" * 40 + ".json")
        self.local = next(iter(runner.LOCAL))
        self.pair = next(name for name in runner.GAME if name.endswith("_mp_test"))
        self.startPatch(patch.object(runner, "LOGS", self.stage))
        self.startPatch(patch.object(runner, "results", {}))

    def startPatch(self, mock):
        self.addCleanup(mock.stop)
        return mock.start()

    def run_case(self, checks, name):
        if checks.pending(name):
            checks.run(name, self.stage, [], self.stage, "", 1)

    def test_only_failure_retries_and_same_commit_stays_blocked(self):
        def fail(name, *args):
            runner.results[name] = dict(status="FAIL", exit_code=1)

        with patch.object(runner, "execute", side_effect=fail) as execute:
            self.run_case(runner.PushChecks(self.path), self.local)
            self.assertEqual(execute.call_count, 2)
            runner.results.clear()
            self.run_case(runner.PushChecks(self.path), self.local)
            self.assertEqual(execute.call_count, 2)
            self.run_case(runner.PushChecks(None), self.local)
            self.assertEqual(execute.call_count, 3)

    def test_retry_both_peers_then_reuse_only_on_same_commit(self):
        profiles = []

        def pair(name, stage, command, profile):
            profiles.append(profile)
            runner.results[name + ".host"] = dict(status="PASS", exit_code=0)
            runner.results[name + ".client"] = dict(
                status="FAIL" if len(profiles) == 1 else "PASS", exit_code=0)

        with patch.object(runner, "run_pair_once", side_effect=pair):
            self.run_case(runner.PushChecks(self.path), self.pair)
            runner.results.clear()
            self.run_case(runner.PushChecks(self.path), self.pair)
        self.assertEqual(profiles, [self.stage, self.stage / "retry"])
        self.assertTrue(all(runner.passed(runner.results[k]) for k in runner.role_keys(self.pair)))
        other = runner.PushChecks(self.stage / ("b" * 40 + ".json"))
        self.assertTrue(other.pending(self.pair))

    def test_interruption_preserves_success_and_counts_as_one_attempt(self):
        def run(name, *args):
            if name == self.local:
                runner.results[name] = dict(status="PASS", exit_code=0)
            else:
                raise KeyboardInterrupt

        other = list(runner.LOCAL)[1]
        with patch.object(runner, "execute", side_effect=run) as execute:
            checks = runner.PushChecks(self.path)
            self.run_case(checks, self.local)
            for _ in range(2):
                with self.assertRaises(KeyboardInterrupt):
                    self.run_case(runner.PushChecks(self.path), other)
            runner.results.clear()
            resumed = runner.PushChecks(self.path)
            self.assertFalse(resumed.pending(self.local))
            self.assertFalse(resumed.pending(other))
            self.assertEqual(execute.call_count, 3)


if __name__ == "__main__":
    unittest.main()
