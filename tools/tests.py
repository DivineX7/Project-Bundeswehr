"""Run the current checkout, never the installed Bundeswehr mod."""
import argparse
from datetime import datetime
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
MOD = ROOT / "project_bundeswehr"
COMPONENTS = MOD / "components"
RESULTS = ROOT / "test-results"
LOGS = RESULTS / datetime.now().strftime("%Y%m%d-%H%M%S-%f")
quiet = False
# A process exit of zero alone is not proof: several probes return early.
LOCAL = {
    "marder_model_test": ("GODOT_CHECK=true", "project_bundeswehr/components/marder/Marder.glb"),
    "marder_test": ("MARDER_MOD_TEST_OK", "project_bundeswehr/components/marder"),
    "marder_lod_test": ("MARDER_LOD_WRECK_OK", "."),
    "gepard_test": ("GEPARD OK", "project_bundeswehr/components/marder"),
    "coax_test": ("MARDER_COAX_TEST_OK", "project_bundeswehr/components/marder"),
    "marder_hud_test": ("MARDER_UI_BALANCE_OK", "project_bundeswehr/components/marder"),
    "transport_test": ("TRANSPORT_OK", "project_bundeswehr/components"),
    "fuchs_test": ("FUCHS_OK", "project_bundeswehr/components/fuchs"),
    "tiger_test": ("TIGER TEST OK", "project_bundeswehr"),
    "infantry_test": ("INFANTRY_OK", ""),
    "reserve_test": ("RESERVES_OK", ""),
    "nh90_test": ("NH90_OK", ""),
    "patria_test": ("PATRIA_MOD_OK", ""),
    "pzh2000_test": ("PZH_OK", ""),
    "rts_cards_test": ("FLEET_CARDS_OK", ""),
    "tornado_test": ("TORNADO SHOP OK", ""),
    "registry_test": ("REGISTRY_OK", ""),
    "wiesel_network_test": ("WIESEL_NETWORK_OK", ""),
    "wiesel_hud_test": ("WIESEL_HUD_OK", ""),
    "icon_test": ("ICON_TEST_DONE failures=0", ""),
}

# All custom IFVs share registry, HUD and network checks.
WIESEL_CHECKS = ("registry_test", "wiesel_hud_test", "wiesel_network_test")
VEHICLES = {
    "bw_wiesel_mk20": WIESEL_CHECKS,
    "bw_wiesel_tow": WIESEL_CHECKS,
    "bw_puma_s1": WIESEL_CHECKS + ("icon_test",),
}
results = {}


def coverage():
    manifest = json.loads((MOD / "mod.json").read_text(encoding="utf8"))
    if manifest.get("id") != MOD.name:
        report("mod.json", "FAIL", "mod ID must match the installation folder")
    if manifest.get("entry") != "main.gd" or not (MOD / "main.gd").is_file():
        report("main.gd", "FAIL", "missing or unexpected mod entry point")
    infantry = COMPONENTS / "infantry"
    registry = (infantry / "squads.gd").read_text(encoding="utf8")
    for path in infantry.glob("*.gd"):
        source = path.read_text(encoding="utf8")
        if re.search(r"^const ROSTER\s*=", source, re.M) and f'"{path.name}"' not in registry:
            report(path.name, "FAIL", "unregistered infantry squad")
    found = set()
    for path in (COMPONENTS / "wiesel").rglob("*.gd"):
        source = path.read_text(encoding="utf8")
        if not re.search(r"^func definition\(", source, re.M):
            continue
        match = re.search(r'"id"\s*:\s*"([^"]+)"', source)
        if not match or match[1] in found:
            report(path.name, "FAIL", "missing or duplicate vehicle id")
            continue
        found.add(match[1])
    for key in sorted(found | VEHICLES.keys()):
        cases = VEHICLES.get(key, ())
        missing = [case for case in cases if case not in LOCAL]
        if key not in found:
            report(key, "FAIL", "missing definition")
        elif not cases or missing:
            report(key, "FAIL", "missing test mapping " + ", ".join(missing))
        else:
            report(key, "PASS", "test mapping")


def report(name, status, reason=""):
    results[name] = dict(status=status, reason=reason)
    if not quiet or status != "PASS":
        print(status, name, reason, flush=True)


def execute(name, command, folder, marker, timeout, profile):
    log = LOGS / (name + ".log")
    log.write_text("", encoding="utf8")
    env = dict(os.environ, APPDATA=str(profile / "roaming"), LOCALAPPDATA=str(profile / "local"))
    for key in ("APPDATA", "LOCALAPPDATA"):
        Path(env[key]).mkdir(parents=True, exist_ok=True)
    if not quiet:
        print("RUN", name, flush=True)
    try:
        with (LOGS / (name + ".console.log")).open("wb") as out:
            run = subprocess.run([command[0], "--headless", "--log-file", log, *command[1:]],
                cwd=folder, env=env, stdout=out, stderr=subprocess.STDOUT, timeout=timeout,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    except subprocess.TimeoutExpired:
        evaluate(name, marker, log.read_text(encoding="utf8", errors="replace"), -1)
        results[name]["timeout_seconds"] = timeout
        if results[name]["reason"] == "exit -1":
            results[name]["reason"] = f"timeout after {timeout}s"
        return
    except OSError as exc:
        report(name, "FAIL", str(exc))
        return
    evaluate(name, marker, log.read_text(encoding="utf8", errors="replace"), run.returncode)


def passed(row):
    return row.get("status") == "PASS" and row.get("exit_code") == 0


class PushChecks:
    """Only the Git hook supplies a checkpoint for a specific outgoing commit."""

    def __init__(self, path):
        self.path = path
        self.rows = {}
        if path and path.exists():
            data = json.loads(path.read_text(encoding="utf-8"))
            if data["commit"] != path.stem or not isinstance(data["rows"], dict):
                raise ValueError(f"Invalid push checkpoint: {path}")
            if not data["rows"].keys() <= LOCAL.keys():
                raise ValueError(f"Unknown tests in push checkpoint: {path}")
            self.rows = data["rows"]
            results.update(self.rows)

    def save(self):
        tmp = self.path.with_suffix(".tmp")
        data = {"commit": self.path.stem, "rows": self.rows}
        tmp.write_text(json.dumps(data, indent=2), encoding="utf-8")
        tmp.replace(self.path)

    def pending(self, name):
        row = self.rows.get(name, {})
        if passed(row):
            return False
        if row.get("attempts", 0) >= 2:
            print("BLOCKED", name, "retry already used for this commit", flush=True)
            return False
        return True

    def run(self, name, stage, command, folder, marker, timeout):
        previous = self.rows.get(name, {}).get("attempts", 0)
        limit = 2 if self.path else 1
        for attempt in range(previous + 1, limit + 1):
            profile = stage
            if attempt == 2:
                print("RETRY", name, flush=True)
                profile = stage / "retry"
                for suffix in (".log", ".console.log"):
                    log = LOGS / (name + suffix)
                    if log.exists():
                        first = LOGS / "first-attempt"
                        first.mkdir(exist_ok=True)
                        log.rename(first / log.name)
            results.pop(name, None)
            if self.path:
                # Reserve the attempt before starting, even if Git is interrupted.
                self.rows[name] = dict(status="FAIL", reason="interrupted", attempts=attempt)
                self.save()
            execute(name, command, folder, marker, timeout, profile / name)
            row = results.setdefault(name, dict(status="FAIL", reason="missing result"))
            row.update(attempts=attempt, log_dir=str(LOGS))
            self.rows[name] = row
            if self.path:
                self.save()
            if passed(row):
                break


ERROR = re.compile(r"(?m)^(?:SCRIPT ERROR:|ERROR:|.*\[ERROR\]).*")


def evaluate(name, marker, text, exit_code):
    error = ERROR.search(text)
    reason = error[0] if error else (f"exit {exit_code}" if exit_code else "")
    if not reason and marker not in text:
        reason = "missing " + marker
    report(name, "FAIL" if reason else "PASS", reason)
    results[name]["exit_code"] = exit_code


def suite_status():
    for name in LOCAL:
        if name not in results:
            report(name, "FAIL", "missing result")
    total_passed = sum(passed(results[name]) for name in LOCAL)
    if len(LOCAL) < 20:
        report("suite", "FAIL", "expected at least 20 tests")
    # Include discovery and registry errors, without counting them as tests.
    failed = total_passed != len(LOCAL) or any(row["status"] != "PASS" for row in results.values())
    print(f"{total_passed}/{len(LOCAL)} tests passed" + (f" | FAILED | {LOGS}" if failed else ""))
    return int(failed)


def main():
    global LOGS, quiet
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    parser.add_argument("--scratch", type=Path, default=RESULTS)
    parser.add_argument("--quick", action="store_true", help="run the local Godot checks (default)")
    parser.add_argument("--pre-push", type=Path, metavar="RESULTS",
                        help="require every test in the quick suite and print failures and totals")
    parser.add_argument("--checkpoint", type=Path, help=argparse.SUPPRESS)
    parser.add_argument("--only", nargs="+", choices=list(LOCAL))
    args = parser.parse_args()
    if bool(args.checkpoint) != bool(args.pre_push):
        parser.error("--checkpoint and --pre-push must be used together")
    if args.pre_push:
        if args.only:
            parser.error("--pre-push requires all quick tests")
        quiet = True
        LOGS = args.pre_push.resolve()
    LOGS.mkdir(parents=True)
    if not quiet:
        print("Logs:", LOGS, flush=True)
    coverage()
    for path in TOOLS.glob("*test*.gd"):
        if path.stem not in LOCAL:
            report(path.stem, "FAIL", "unregistered test")
    if args.scratch == RESULTS:
        RESULTS.mkdir(exist_ok=True)
    if not args.scratch.is_dir():
        parser.error("--scratch must point to an existing directory")
    cases = args.only or LOCAL
    checks = PushChecks(args.checkpoint)
    pending = {name for name in cases if checks.pending(name)}
    if checks.rows:
        reused = sum(passed(checks.rows.get(name, {})) for name in cases)
        print(f"Reusing {reused} passed tests for this commit", flush=True)
    with tempfile.TemporaryDirectory(prefix="bw-test-", dir=args.scratch.resolve()) as tmp:
        stage = Path(tmp)
        for name, (marker, arg) in LOCAL.items():
            if name not in pending:
                continue
            command = [args.godot, "--path", TOOLS, "--script", name+".gd", "--", ROOT / arg]
            checks.run(name, stage, command, TOOLS, marker, 75)
    status = suite_status() if not args.only else None
    (LOGS / "summary.json").write_text(json.dumps(results, indent=2), encoding="utf8")
    if status is not None:
        return status
    print(" ".join(f"{key}={sum(v['status']==key for v in results.values())}" for key in ("PASS","FAIL")), LOGS)
    return int(any(v["status"] == "FAIL" for v in results.values()))

if __name__ == "__main__":
    raise SystemExit(main())
