"""Fast checks of push modes and retries, independent of Godot and the game."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

import pre_push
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

    def test_shared_hook_finds_runner_in_old_and_current_exports(self):
        with self.assertRaises(SystemExit):
            pre_push.find_runner(self.stage)
        for directory in ("werkzeug", "tools"):
            runner_path = self.stage / directory / "tests.py"
            runner_path.parent.mkdir()
            runner_path.touch()
            self.assertEqual(pre_push.find_runner(self.stage), runner_path)

    def test_faction_suite_includes_all_probes_and_both_network_roles(self):
        registered = set(runner.LOCAL) | set(runner.GAME)
        self.assertEqual(registered, {p.stem for p in runner.TOOLS.glob("*test*.gd")})
        self.assertTrue(all(name.startswith("faction_") for name in runner.GAME))
        self.assertGreaterEqual(len(runner.LOCAL), 20)
        self.assertGreaterEqual(len(runner.GAME), 20)
        self.assertGreaterEqual(sum(len(runner.role_keys(n))==2 for n in runner.GAME), 7)

    def test_release_depends_on_remote_version_tag_and_wins_for_same_commit(self):
        branch = "HEAD a refs/heads/main 0"
        tag = "refs/tags/local b refs/tags/v0.6.9-rc.1 0"
        with patch.object(pre_push, "git", return_value="commit"):
            for ref in [branch, "HEAD a refs/tags/preview 0", "HEAD 000 refs/tags/v1.0 0"]:
                self.assertEqual(pre_push.commits([ref]), {"commit": False})
            for refs in [[branch, tag], [tag, branch], ["HEAD a refs/tags/1.2.3 0"]]:
                self.assertEqual(pre_push.commits(refs), {"commit": True})

    def test_default_runs_only_local_checks(self):
        def fake(name, *args):
            runner.results[name] = dict(status="PASS", exit_code=0)

        with patch("sys.argv", ["tests.py", "--scratch", str(self.stage)]), \
                patch.object(runner, "execute", side_effect=fake) as execute, \
                patch.object(runner, "prepare") as prepare, \
                patch.object(runner, "LOGS", self.stage / "results"), patch("builtins.print"):
            self.assertEqual(runner.main(), 0)
        prepare.assert_not_called()
        self.assertEqual({call.args[0] for call in execute.call_args_list}, set(runner.LOCAL))

    def test_release_resumes_quick_results_and_requires_both_roles(self):
        rows = {name: dict(status="PASS", exit_code=0) for name in runner.LOCAL}
        rows[self.pair + ".client"] = dict(status="FAIL", attempts=1)
        self.path.write_text(json.dumps(dict(commit=self.path.stem, rows=rows)), encoding="utf-8")
        with patch("builtins.print"):
            runner.PushChecks(self.path, runner.LOCAL)
            self.assertEqual(runner.suite_status(False), 0)
            self.assertNotIn(self.pair + ".client", runner.results)
            release = runner.PushChecks(self.path)
            self.assertFalse(release.pending(self.local))
            self.assertTrue(release.pending(self.pair))
            for name in runner.GAME:
                for key in runner.role_keys(name):
                    runner.results[key] = dict(status="PASS", exit_code=0)
            self.assertEqual(runner.suite_status(True), 0)
            del runner.results[self.pair + ".client"]
            self.assertEqual(runner.suite_status(True), 1)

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

    def test_test_edits_invalidate_dependents_shared_scripts_and_mods(self):
        cases = set(runner.LOCAL) | set(runner.GAME)
        tools = Path(__file__).parent
        def edits(path):
            return pre_push.affected_cases([path], tools, cases)
        self.assertEqual(edits("tools/faction_leopard_test.gd"), {"faction_leopard_test"})
        self.assertIn("marder_lod_test", edits("tools/marder_test.gd"))
        self.assertIn("reserve_test", edits("tools/infantry_test.gd"))
        self.assertIn("marder_hud_test", edits("tools/coax_test.gd"))
        for path in ["tools/tests.py", "tools/mp_pair.gd", "bw_fraktion/main.gd",
                     "bw_fraktion/mod.json", "main.gd", "tools/unknown.gd"]:
            self.assertEqual(edits(path), cases)

    def test_parent_reuse_requires_original_report_and_complete_pairs(self):
        parent = self.path.stem
        folder = self.stage / ("20260101-100000-000000-" + parent[:12])
        folder.mkdir()
        report = folder / "summary.json"
        keys = runner.role_keys(self.pair)
        rows = {k: dict(status="PASS", exit_code=0, attempts=1, log_dir=str(folder))
                for k in [self.local, *keys]}
        def verified(affected=()):
            return pre_push.verified_rows(rows, set(affected), parent)
        self.assertFalse(verified())
        report.write_text(json.dumps(rows), encoding="utf-8")
        self.assertEqual(set(verified([self.local])), set(keys))
        self.assertEqual(verified()[self.local]["reused_from"], parent)
        rows[keys[1]]["game"] = "other build"
        report.write_text(json.dumps(rows), encoding="utf-8")
        self.assertEqual(set(verified()), {self.local})
        del rows[keys[1]]["game"]
        report.write_text(json.dumps(rows), encoding="utf-8")
        rows[keys[1]]["attempts"] = 2
        self.assertEqual(set(verified()), {self.local})
        rows[keys[1]]["status"] = "FAIL"
        report.write_text(json.dumps(rows), encoding="utf-8")
        self.assertEqual(set(verified()), {self.local})
        del rows[keys[1]]
        self.assertEqual(set(verified()), {self.local})
        rows[self.local]["exit_code"] = 1
        self.assertFalse(verified())

    def test_parent_checks_seed_only_verified_unchanged_passes(self):
        parent = self.path.stem
        folder = self.stage / ("20260101-100000-000000-" + parent[:12])
        folder.mkdir()
        changed = "faction_leopard_test"
        rows = {k: dict(status="PASS", exit_code=0, attempts=1, log_dir=str(folder))
                for k in [self.local, changed, *runner.role_keys(self.pair)]}
        (folder / "summary.json").write_text(json.dumps(rows), encoding="utf-8")
        self.path.write_text(json.dumps(dict(commit=parent, rows=rows)), encoding="utf-8")
        child = "b" * 40
        with patch.object(pre_push, "git", side_effect=[child + " " + parent,
                   "tools/pre_push.py\0tools/faction_leopard_test.gd\0"]):
            pre_push.reuse_parent(child, self.stage, Path(__file__).parent)
        checks = runner.PushChecks(self.stage / (child + ".json"))
        self.assertTrue(checks.pending(changed))
        self.assertFalse(checks.pending(self.local))
        self.assertFalse(checks.pending(self.pair))
        self.assertEqual(json.loads(self.path.read_text())["rows"], rows)

    def test_never_replace_existing_attempts_or_use_merge_parent(self):
        self.path.write_text("existing", encoding="utf-8")
        with patch.object(pre_push, "git") as git:
            pre_push.reuse_parent(self.path.stem, self.stage, self.stage)
            git.assert_not_called()
            self.assertEqual(self.path.read_text(), "existing")
            git.return_value = "child parent1 parent2"
            pre_push.reuse_parent("child", self.stage, self.stage)
            self.assertFalse((self.stage / "child.json").exists())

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
