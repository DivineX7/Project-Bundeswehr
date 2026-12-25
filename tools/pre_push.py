"""Install and run the local Defilade pre-push check for this Git clone."""
import argparse
from datetime import datetime
import json
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import zipfile


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


def install(game, godot):
    # Keep Git's shared hook directory so linked worktrees use the same check.
    if subprocess.run(["git", "config", "--get", "core.hooksPath"],
                      stdout=subprocess.DEVNULL).returncode != 1:
        raise SystemExit("Check core.hooksPath before installing. No hooks changed.")
    if not (game / "Defilade.exe").is_file() or not (game / "mods/DefiladeSE").is_dir():
        raise SystemExit("Expected a Defilade installation with DefiladeSE")
    if not godot.is_file():
        raise SystemExit("Godot console executable missing")
    hooks = Path(git("rev-parse", "--git-common-dir")).resolve() / "hooks"
    hooks.mkdir(exist_ok=True)
    hook, helper = hooks / "pre-push", hooks / "bw-pre-push.py"
    signature = "#!/bin/sh\n# Defilade Bundeswehr pre-push\n"
    for path, prefix in ((hook, signature), (helper, '"""Install and run the local Defilade pre-push check')):
        if path.is_symlink() or (path.exists() and not path.read_bytes().startswith(prefix.encode())):
            raise SystemExit(f"Existing file at {path}. No hooks changed.")
    command = [Path(sys.executable).as_posix(), "-I", helper.as_posix(),
               "--game", game.resolve().as_posix(), "--godot", godot.resolve().as_posix()]
    shutil.copyfile(__file__, helper)
    hook.write_bytes((signature + "exec " + shlex.join(command) + "\n").encode())
    hook.chmod(0o755)
    print(f"Installed {hook}")


def commits(lines):
    # Git supplies one line per updated ref. Peel annotated tags, deduplicate
    # branch/tag pairs, and check HEAD if there is only a deletion.
    tips = {}
    for line in lines:
        _, oid, remote_ref, _ = line.split()
        if oid.strip("0"):
            commit = git("rev-parse", "--verify", oid + "^{commit}")
            version = re.fullmatch(r"refs/tags/v?\d+(?:\.\d+)+(?:[-+][\w.+-]+)?", remote_ref)
            # A branch and a version tag can point to the same commit.
            tips[commit] = tips.get(commit, False) or bool(version)
    return tips or {git("rev-parse", "--verify", "HEAD"): False}


def affected_cases(changes, tools, cases):
    """Only independent test edits can reuse results. Shared inputs invalidate all."""
    affected = set()
    for path in changes:
        if path in {"README.md", "tools/pre_push.py", "tools/test_push_checks.py"}:
            continue
        match = re.fullmatch(r"tools/(\w+)\.gd", path)
        if not match or match[1] not in cases or not (tools / Path(path).name).is_file():
            return cases
        affected.add(match[1])
    # Local scripts can extend or preload another test, including indirectly.
    scripts = {p.stem: p.read_text(encoding="utf-8") for p in tools.glob("*.gd")}
    while affected:
        dependent = {key for key, text in scripts.items() if key not in affected
                     and any(name + ".gd" in text for name in affected)}
        if not dependent:
            break
        if not dependent <= cases:
            return cases
        affected.update(dependent)
    return affected


def verified_rows(rows, affected, parent):
    """Require the original completed report and both peers of the same run."""
    reports = {}
    keep = {}
    for name in {key.partition(".")[0] for key in rows} - affected:
        keys = [name + ".host", name + ".client"] if name.endswith("_mp_test") else [name]
        pair = [rows.get(key, {}) for key in keys]
        if not all(row.get("status") == "PASS" and row.get("exit_code") == 0 for row in pair):
            continue
        folder = pair[0].get("log_dir")
        if not folder or any(row.get("log_dir") != folder or row.get("game") != pair[0].get("game")
                             for row in pair):
            continue
        origin = pair[0].get("reused_from", parent)
        if not Path(folder).name.endswith("-" + origin[:12]):
            continue
        if folder not in reports:
            report = Path(folder) / "summary.json"
            try:
                reports[folder] = json.loads(report.read_text(encoding="utf-8"))
            except (OSError, ValueError):
                reports[folder] = {}
        originals = {key: {k: v for k, v in rows[key].items() if k != "reused_from"} for key in keys}
        if isinstance(reports[folder], dict) and all(
                reports[folder].get(key) == row for key, row in originals.items()):
            keep.update({key: dict(row, reused_from=origin) for key, row in originals.items()})
    return keep


def reuse_parent(commit, cache, tools):
    target = cache / (commit + ".json")
    if target.exists():
        return
    history = git("rev-list", "--parents", "-1", commit).split()
    if len(history) != 2:
        return
    parent = history[1]
    source = cache / (parent + ".json")
    if not source.is_file():
        return
    data = json.loads(source.read_text(encoding="utf-8"))
    if data["commit"] != parent:
        return
    rows = data["rows"]
    cases = {key.partition(".")[0] for key in rows}
    changes = git("diff", "--no-renames", "--name-only", "-z", parent, commit, "--")
    affected = affected_cases(changes.rstrip("\0").split("\0") if changes else [], tools, cases)
    if affected >= cases:
        return
    keep = verified_rows(rows, affected, parent)
    if keep:
        tmp = target.with_suffix(".tmp")
        tmp.write_text(json.dumps(dict(commit=commit, rows=keep), indent=2), encoding="utf-8")
        tmp.replace(target)
        count = len({key.partition(".")[0] for key in keep})
        print(f"Verified {count} unchanged tests from {parent[:12]}", flush=True)
        for version in sorted({r["game"] for r in keep.values() if r.get("game")}):
            print(f"Reused game results were recorded on {version}", flush=True)


def find_runner(root):
    # This hook is shared with linked worktrees that still use the old layout.
    for name in ("tools", "werkzeug"):
        runner = root / name / "tests.py"
        if runner.is_file():
            return runner
    raise SystemExit("Missing test runner in outgoing commit")


def check(commit, game, godot, cache, release):
    suite = "release" if release else "quick"
    print(f"Testing {commit[:12]} locally before push ({suite}) ...", flush=True)
    results = Path.cwd() / ("test-results" if (Path.cwd() / "tools/tests.py").is_file() else "Spieltest/results")
    results.mkdir(parents=True, exist_ok=True)
    run = results / (datetime.now().strftime("%Y%m%d-%H%M%S-%f-") + commit[:12])
    # Export the actual ref, independent of staged, untracked or dirty files.
    with tempfile.TemporaryDirectory(prefix="push-", dir=results) as tmp:
        root = Path(tmp)
        archive = root / "source.zip"
        git("archive", "--format=zip", "-0", "-o", str(archive), commit)
        with zipfile.ZipFile(archive) as source:
            source.extractall(root)
        archive.unlink()
        runner = find_runner(root)
        command = [sys.executable, "-I", runner,
                   "--scratch", root, "--game", game, "--godot", godot]
        # Linked worktrees can still push commits predating the two modes.
        # Their runner supports --quick only outside --pre-push.
        modern = '"--release"' in runner.read_text(encoding="utf-8")
        if modern or release:
            if modern:
                if runner.parent.name == "tools":
                    reuse_parent(commit, cache, runner.parent)
                command.append("--" + suite)
            command.extend(["--pre-push", run, "--checkpoint", cache / (commit + ".json")])
            process = subprocess.run(command, cwd=root, stdin=subprocess.DEVNULL)
        else:
            process = subprocess.run([*command, "--quick"], cwd=root, stdin=subprocess.DEVNULL,
                                     stdout=subprocess.PIPE)
            summaries = list((root / "Spieltest/results").glob("*/summary.json"))
            if len(summaries) != 1:
                print("Missing quick test summary", file=sys.stderr)
                return 1
            shutil.copytree(summaries[0].parent, run)
            if process.returncode:
                print(process.stdout.decode(errors="replace"), file=sys.stderr)
    if process.returncode:
        return process.returncode
    # Never accept a silent exit or a partial report from another revision.
    try:
        report = json.loads((run / "summary.json").read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        print(f"Missing or invalid test summary: {error}", file=sys.stderr)
        return 1
    roles = {}
    for key, row in report.items():
        if not modern and not release and row.get("status") == "SKIP" and row.get("reason") == "--quick":
            continue
        if row.get("status") != "PASS" or row.get("exit_code", 0) != 0:
            return 1
        if "exit_code" in row:
            name, _, role = key.partition(".")
            roles.setdefault(name, set()).add(role)
    if runner.parent.name == "tools":
        minimum = 40 if release else 20
    else:
        minimum = (45 if modern else 44) if release else 19
    if len(roles) < minimum or any(
        seen != ({"host", "client"} if name.endswith("_mp_test") else {""})
        for name, seen in roles.items()
    ):
        print(f"Incomplete test summary in {run}", file=sys.stderr)
        return 1
    if not modern and not release:
        print(f"{len(roles)}/{len(roles)} tests passed")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--install", action="store_true")
    parser.add_argument("--game", type=Path, required=True)
    parser.add_argument("--godot", type=Path, required=True)
    args = parser.parse_args()
    if args.install:
        install(args.game, args.godot)
        return 0
    cache = Path(git("rev-parse", "--git-common-dir")).resolve() / "bw-pre-push"
    cache.mkdir(exist_ok=True)
    with (cache / "run.lock").open("a+b") as lock:
        # Linked worktrees share the checkpoint and the same loopback ports.
        if sys.platform == "win32":
            import msvcrt
            lock.seek(0)
            try:
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
            except OSError:
                raise SystemExit("Another Defilade pre-push check is running.")
        for commit, release in commits(sys.stdin).items():
            if check(commit, args.game, args.godot, cache, release):
                print("Push blocked. Review the failed checks.", file=sys.stderr)
                return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
