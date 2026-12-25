"""Fast checks of the local test runner, Git hook and retries."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
import zipfile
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

    def test_all_local_tests_are_registered(self):
        self.assertEqual(set(runner.LOCAL), {p.stem for p in runner.TOOLS.glob("*test*.gd")})
        self.assertGreaterEqual(len(runner.LOCAL), 20)
        for cases in runner.VEHICLES.values():
            self.assertTrue(cases)
            self.assertLessEqual(set(cases), runner.LOCAL.keys())

    def test_branches_and_tags_check_each_commit_once(self):
        branch = "HEAD a refs/heads/main 0"
        tag = "refs/tags/local b refs/tags/v1.0.0 0"
        delete = "HEAD 000 refs/tags/v1.0.0 a"
        with patch.object(pre_push, "git", return_value="commit"):
            for refs in [[branch], [tag], [tag, branch], [branch, tag], [delete]]:
                self.assertEqual(pre_push.commits(refs), ["commit"])
        with patch.object(pre_push, "git", side_effect=["first", "second"]):
            self.assertEqual(pre_push.commits([branch, delete, tag]), ["first", "second"])

    def test_hook_requests_quick_checks_and_rejects_partial_results(self):
        def export(*args):
            with zipfile.ZipFile(args[args.index("-o") + 1], "w") as archive:
                archive.writestr("tools/tests.py", "")

        rows = {name: dict(status="PASS", exit_code=0) for name in runner.LOCAL}

        def run(command, **kwargs):
            self.assertIn("--quick", command)
            report = command[command.index("--pre-push") + 1]
            report.mkdir()
            (report / "summary.json").write_text(json.dumps(rows), encoding="utf-8")
            return pre_push.subprocess.CompletedProcess(command, 0)

        with patch.object(Path, "cwd", return_value=self.stage), \
                patch.object(pre_push, "git", side_effect=export), \
                patch.object(pre_push, "reuse_parent"), \
                patch.object(pre_push.subprocess, "run", side_effect=run), patch("builtins.print"):
            self.assertEqual(pre_push.check("first", "godot", self.stage), 0)
            rows.clear()
            self.assertEqual(pre_push.check("second", "godot", self.stage), 1)

    def test_default_and_quick_run_only_local_checks(self):
        def fake(name, *args):
            runner.results[name] = dict(status="PASS", exit_code=0)

        for option in ([], ["--quick"]):
            runner.results.clear()
            with patch("sys.argv", ["tests.py", "--scratch", str(self.stage), *option]), \
                    patch.object(runner, "execute", side_effect=fake) as execute, \
                    patch.object(runner, "LOGS", self.stage / ("quick" if option else "default")), \
                    patch("builtins.print"):
                self.assertEqual(runner.main(), 0)
            self.assertEqual([call.args[0] for call in execute.call_args_list], list(runner.LOCAL))

    def test_missing_local_result_blocks_push(self):
        runner.results.update({name: dict(status="PASS", exit_code=0) for name in runner.LOCAL})
        del runner.results[self.local]
        with patch("builtins.print"):
            self.assertEqual(runner.suite_status(), 1)
        self.assertEqual(runner.results[self.local]["reason"], "missing result")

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

    def test_retry_with_fresh_profile_then_reuse_only_on_same_commit(self):
        profiles = []

        def run(name, command, folder, marker, timeout, profile):
            profiles.append(profile)
            if len(profiles) == 1:
                runner.results[name] = dict(status="FAIL", exit_code=1)
            else:
                runner.results[name] = dict(status="PASS", exit_code=0)

        with patch.object(runner, "execute", side_effect=run):
            self.run_case(runner.PushChecks(self.path), self.local)
            runner.results.clear()
            self.run_case(runner.PushChecks(self.path), self.local)
        self.assertEqual(profiles, [self.stage / self.local, self.stage / "retry" / self.local])
        self.assertTrue(runner.passed(runner.results[self.local]))
        other = runner.PushChecks(self.stage / ("b" * 40 + ".json"))
        self.assertTrue(other.pending(self.local))

    def test_test_edits_invalidate_dependents_shared_scripts_and_mods(self):
        cases = set(runner.LOCAL)
        tools = Path(__file__).parent
        def edits(path):
            return pre_push.affected_cases([path], tools, cases)
        self.assertEqual(edits("tools/wiesel_hud_test.gd"), {"wiesel_hud_test"})
        self.assertIn("marder_lod_test", edits("tools/marder_test.gd"))
        self.assertIn("reserve_test", edits("tools/infantry_test.gd"))
        self.assertIn("marder_hud_test", edits("tools/coax_test.gd"))
        for path in ["tools/tests.py", "tools/marder_fixture.gd", "project_bundeswehr/main.gd",
                     "project_bundeswehr/mod.json", "main.gd", "tools/unknown.gd"]:
            self.assertEqual(edits(path), cases)

    def test_parent_reuse_requires_matching_original_report(self):
        parent = self.path.stem
        folder = self.stage / ("20260101-100000-000000-" + parent[:12])
        folder.mkdir()
        report = folder / "summary.json"
        row = dict(status="PASS", exit_code=0, attempts=1, log_dir=str(folder))
        rows = {self.local: row}

        def verified(affected=()):
            return pre_push.verified_rows(rows, set(affected), parent)

        self.assertFalse(verified())
        report.write_text(json.dumps(rows), encoding="utf-8")
        self.assertFalse(verified([self.local]))
        self.assertEqual(verified()[self.local]["reused_from"], parent)
        row["attempts"] = 2
        self.assertFalse(verified())
        row["status"] = "FAIL"
        report.write_text(json.dumps(rows), encoding="utf-8")
        self.assertFalse(verified())

    def test_parent_checks_seed_only_verified_unchanged_passes(self):
        parent = self.path.stem
        folder = self.stage / ("20260101-100000-000000-" + parent[:12])
        folder.mkdir()
        changed = "wiesel_hud_test"
        rows = {k: dict(status="PASS", exit_code=0, attempts=1, log_dir=str(folder))
                for k in [self.local, changed, "obsolete_test"]}
        (folder / "summary.json").write_text(json.dumps(rows), encoding="utf-8")
        self.path.write_text(json.dumps(dict(commit=parent, rows=rows)), encoding="utf-8")
        child = "b" * 40
        with patch.object(pre_push, "git", side_effect=[child + " " + parent,
                   "tools/pre_push.py\0tools/wiesel_hud_test.gd\0"]):
            pre_push.reuse_parent(child, self.stage, Path(__file__).parent)
        checks = runner.PushChecks(self.stage / (child + ".json"))
        self.assertTrue(checks.pending(changed))
        self.assertFalse(checks.pending(self.local))
        self.assertNotIn("obsolete_test", checks.rows)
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
