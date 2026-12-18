#!/usr/bin/env python3
"""Local task dispatcher; no provider usage API and no automatic merges."""
import argparse
import datetime as dt
import os
if os.name == "nt":
    import msvcrt
else:
    import fcntl
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
TEAM = ROOT / ".team"
STATE = TEAM / "state"
WORK = TEAM / "worktrees"

def load(path):
    return json.loads(path.read_text(encoding="utf-8"))

def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    tmp.replace(path)

def now():
    return dt.datetime.now(dt.timezone.utc)

def config():
    return load(TEAM / "agents.json"), load(TEAM / "budget.json")

def state():
    path = STATE / "usage.json"
    return load(path) if path.exists() else {}

def usage_problem(provider, usage, budget, when=None):
    if provider not in usage:
        return f"{provider}: record actual dashboard usage first."
    u = usage[provider]
    when = when or now()
    age = (when - dt.datetime.fromisoformat(u["recorded"])).total_seconds() / 60
    if age < 0 or age > budget["manual_usage_max_age_minutes"]:
        return f"{provider}: stale usage snapshot; refresh it."
    cap = min(budget["weekly_cumulative_caps"][u["day"]-1], budget["session"]["hard_stop"])
    if u["weekly"] >= cap:
        return f"{provider}: weekly/day cap reached ({cap}%)."
    if u["session"] >= budget["session"]["new_work_stop_at"]:
        return f"{provider}: session too high for a new worker."
    return None

def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args], text=True).strip()

def checked_id(value):
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]{0,63}", value):
        raise SystemExit("Invalid task identifier.")
    return value

def approval_ok():
    return (STATE / "p0-approved.json").exists()

def guard_role(role, agents):
    if role not in agents["workers"]:
        raise SystemExit(f"Unknown worker: {role}")
    if agents["workers"][role]["phase"] != 0 and not approval_ok():
        raise SystemExit("P0 gate closed: owner approval required.")

def cli_prefix(provider):
    # Avoid passing agent task strings through cmd.exe/npm .cmd wrappers.
    if os.name == "nt":
        executable = shutil.which(provider + ".exe")
        if executable:
            return [executable]
        if provider == "codex":
            shim = shutil.which("codex.cmd")
            node = shutil.which("node.exe")
            if shim and node:
                script = Path(shim).parent / "node_modules" / "@openai" / "codex" / "bin" / "codex.js"
                if script.is_file():
                    return [node, str(script)]
        raise SystemExit(f"Install the native {provider} executable (or official npm Codex).")
    return [provider]

def lock_worker(lock):
    if os.name == "nt":
        lock.seek(0, os.SEEK_END)
        if lock.tell() == 0:
            lock.write(b"0"); lock.flush()
        lock.seek(0)
        msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
    else:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)

def command(provider, model, prompt, readonly=False):
    if provider == "codex":
        return cli_prefix("codex") + ["exec", "--sandbox", "read-only" if readonly else "workspace-write",
                "--model", model, prompt]
    return cli_prefix("claude") + ["-p", "--model", model, "--permission-mode",
            "plan" if readonly else "acceptEdits", prompt]

def run(args):
    agents, budget = config()
    guard_role(args.role, agents)
    task_id = checked_id(args.task)
    task_path = TEAM / "tasks" / (task_id + ".md")
    if not task_path.is_file():
        raise SystemExit(f"Missing task: {task_path.relative_to(ROOT)}")
    task = task_path.read_text(encoding="utf-8")
    if f"Role: {args.role}" not in task.splitlines():
        raise SystemExit("Task role does not match worker.")
    provider = agents["workers"][args.role]["provider"]
    worker = agents["workers"][args.role]
    model = os.environ.get(worker.get("model_env", agents["model_env"][provider]), worker.get("model", agents["models"][provider]))
    print(f"{args.role} -> {provider} / {model}", flush=True)
    if args.dry_run:
        print("Dry run: no provider calls, files or worktrees created.")
        print("Budget:", usage_problem(provider, state(), budget) or "snapshot permits new worker")
        return
    if not shutil.which(provider) and not shutil.which(provider + ".exe"):
        raise SystemExit(f"{provider} CLI not installed.")
    cli_prefix(provider)
    STATE.mkdir(parents=True, exist_ok=True)
    with (STATE / "worker.lock").open("a+b") as lock:
        try:
            lock_worker(lock)
        except OSError:
            raise SystemExit("Another worker is active; wait for its result.")
        usage = state()
        for p in set([provider, "claude"]):
            if problem := usage_problem(p, usage, budget):
                raise SystemExit(problem)
        if git("status", "--porcelain"):
            raise SystemExit("Commit or stash root changes (including task file) before dispatch.")
        branch = "agent/" + task_id.lower()
        target = WORK / task_id
        if target.exists():
            raise SystemExit("Task worktree exists: inspect it. Use a new task ID to retry.")
        WORK.mkdir(parents=True, exist_ok=True)
        subprocess.run(["git", "-C", str(ROOT), "worktree", "add", "-b", branch, str(target), "HEAD"], check=True)
        role = (TEAM / "roles" / (args.role + ".md")).read_text(encoding="utf-8")
        prompt = (
            "Work only in this task worktree. Read AGENTS.md. Do not delegate, push, "
            "commit, change agent configuration, spend extra credits or install system packages. "
            "Ask the owner about restricted actions. Finish with tests, limitations and a handoff.\n\n"
            + role + "\n\n" + task
        )
        log = STATE / (task_id + ".log")
        print(f"Worktree: {target}\nBranch: {branch}\nLog: {log}", flush=True)
        readonly = args.role == "code-reviewer"
        try:
            with log.open("w", encoding="utf-8") as file:
                proc = subprocess.Popen(command(provider, model, prompt, readonly),
                    cwd=target, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                    text=True, encoding="utf-8", errors="replace", bufsize=1)
                try:
                    for line in proc.stdout:
                        print(line, end="", flush=True)
                        file.write(line); file.flush()
                    code = proc.wait()
                except KeyboardInterrupt:
                    proc.terminate(); proc.wait()
                    raise
        finally:
            # Snapshot is not a live meter. Require re-measurement between workers.
            current = state()
            if provider in current:
                current[provider]["recorded"] = "1970-01-01T00:00:00+00:00"
                save(STATE / "usage.json", current)
        print(f"Worker exit={code}; inspect branch before merge. Refresh {provider} usage.")
        if provider == "claude":
            print("If CLI reports nested session restrictions, dispatch from a separate terminal.")
        if code:
            raise SystemExit(code)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subs = parser.add_subparsers(dest="action", required=True)
    subs.add_parser("status")
    u = subs.add_parser("usage", help="Record actual usage percentages from dashboard")
    u.add_argument("provider", choices=["claude","codex"])
    u.add_argument("session", type=float)
    u.add_argument("weekly", type=float)
    u.add_argument("day", type=int, help="1-7, day since this provider weekly reset")
    r = subs.add_parser("run")
    r.add_argument("role"); r.add_argument("task"); r.add_argument("--dry-run", action="store_true")
    a = subs.add_parser("approve-p0")
    a.add_argument("--owner-confirm", action="store_true")
    args = parser.parse_args()
    agents, budget = config()
    if args.action == "usage":
        if not (0 <= args.session <= 100 and 0 <= args.weekly <= 100 and 1 <= args.day <= 7):
            raise SystemExit("Usage must be 0..100; day must be 1..7.")
        data = state()
        data[args.provider] = {"session":args.session,"weekly":args.weekly,"day":args.day,"recorded":now().isoformat()}
        save(STATE / "usage.json", data)
        print("Snapshot saved. This is a manual estimate, not a live provider limit.")
    elif args.action == "status":
        print("P0:", "APPROVED" if approval_ok() else "BLOCKED — platform research only")
        data = state()
        for p in ("claude","codex"):
            print(p, data.get(p, {}), "->", usage_problem(p, data, budget) or "new worker allowed")
        print("Models:", agents["models"], "(overrides: OPUS_MODEL, ASTRA_MODEL, SONNET_MODEL)")
    elif args.action == "approve-p0":
        if not args.owner_confirm or not sys.stdin.isatty():
            raise SystemExit("Owner must review evidence and approve interactively.")
        evidence = ROOT / "docs" / "P0-EVIDENCE.md"
        if not evidence.is_file() or not evidence.read_text().strip():
            raise SystemExit("Merge actual docs/P0-EVIDENCE.md first.")
        if input("I verified build, launch, logs and tests. Type APPROVE P0: ") != "APPROVE P0":
            raise SystemExit("Not approved.")
        save(STATE / "p0-approved.json", {"approved":now().isoformat(),"commit":git("rev-parse","HEAD")})
        print("P0 approved by local operator.")
    else:
        run(args)

if __name__ == "__main__":
    main()
