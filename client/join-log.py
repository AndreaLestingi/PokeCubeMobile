"""Sanitized-log guard for pokecube-join.

Filter mode (default): read harness output on stdin, forward ::add-mask:: commands to
the Actions console only, and persist to join-sanitized.log only allowlisted lines that
also pass the sensitive-pattern denylist. Any other line fails the job immediately.
Scan mode (--scan FILE): re-check a persisted log with the denylist; missing file is ok.

The server host/port are read from the environment for literal matching and are never
printed. Exit 1 on any violation.
"""
import os
import re
import sys

ID = r"[a-z0-9_.-]+:[a-z0-9_./-]+|<invalid-id>"
PHASE = r"(login|config|play)"
ALLOWED = re.compile("|".join([
    r"profile ok: [a-f0-9]{8}",
    r"join: (connected|handshake sent|disconnected cleanly)",
    r"login: (success|encryption enabled session=(joined|skipped)|compression threshold=-?[0-9]{1,7})",
    r"login: plugin request declined (" + ID + ")",
    PHASE + r": (cookie request answered empty|keep-alive answered|ping answered)",
    PHASE + r": plugin message (" + ID + ")",
    r"config: (finished|known packs server=[0-9]{1,3} client=[0-9]{1,3})",
    r"config: registry (" + ID + r") entries=[0-9]{1,5} data=[0-9]{1,5}",
    r"config: feature flags=[0-9]{1,3}",
    r"config: tags registries=[0-9]{1,4} tags=[0-9]{1,6}",
    r"config: resource pack declined forced=(true|false)",
    r"play: login dimension=(" + ID + r") sections=([0-9]{1,3}|unknown)",
    r"play: (teleport confirmed|chunk batch start|reconfiguration acknowledged)",
    r"play: chunk batch acknowledged size=[0-9]{1,6}",
    r"play: light update x=-?[0-9]{1,8} z=-?[0-9]{1,8} sky=[0-9]{1,4} block=[0-9]{1,4}",
    r"play: chunk data x=-?[0-9]{1,8} z=-?[0-9]{1,8}",
    r"play: ignored packets=[0-9]{1,9}",
    r"chunk: x=-?[0-9]{1,8} z=-?[0-9]{1,8} sections=[0-9]{1,3} heightmaps=(none|[A-Z_]{1,32}:[0-9]{1,4}(,[A-Z_]{1,32}:[0-9]{1,4}){0,15}) blockEntities=[0-9]{1,5}",
    r"section [0-9]{1,3}: nonAir=[0-9]{1,4} nonZero=[0-9]{1,4} blocks=(single|indirect/[0-9]{1,2}/[0-9]{1,3}|direct/[0-9]{1,2}) biomes=(single|indirect/[0-9]{1,2}/[0-9]{1,3}|direct/[0-9]{1,2})",
    r"chunk: total nonAir=[0-9]{1,7}",
    r"light: sky=[0-9]{1,4} block=[0-9]{1,4} emptySky=[0-9]{1,4} emptyBlock=[0-9]{1,4}",
    r"join failed: [A-Za-z0-9 ._:,!'()<>/-]{1,220}",
]))

DENY = [
    ("ipv4", re.compile(r"(?<![0-9])[0-9]{1,3}(\.[0-9]{1,3}){3}(?![0-9])")),
    ("ipv6", re.compile(r"(?i)\b[0-9a-f]{1,4}(:[0-9a-f]{0,4}){2,7}\b")),
    ("uuid", re.compile(r"(?i)[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")),
    ("hex-id", re.compile(r"(?i)[0-9a-f]{32}")),
    ("jwt", re.compile(r"eyJ[A-Za-z0-9_-]{8,}")),
    ("token", re.compile(r"[A-Za-z0-9+/_=.~-]{40,}")),
    ("url", re.compile(r"(?i)\b[a-z][a-z0-9+.-]*://")),
]


def literals():
    values = []
    host = os.environ.get("POKECUBE_SERVER_HOST", "").strip()
    if host:
        values.append(host.lower())
    port = os.environ.get("POKECUBE_SERVER_PORT", "").strip()
    if port:
        values.append(":" + port)
        values.append("port " + port)
        values.append("port=" + port)
    return values


def violation(line, extra):
    for name, pattern in DENY:
        if pattern.search(line):
            return name
    lowered = line.lower()
    for value in extra:
        if value and value in lowered:
            return "server-literal"
    return None


def scan(path):
    if not os.path.exists(path):
        print("sanitized log absent; nothing to scan")
        return 0
    extra = literals()
    with open(path, encoding="utf-8", errors="replace") as log:
        for number, line in enumerate(log, 1):
            kind = violation(line.rstrip("\n"), extra)
            if kind:
                print(f"::error::sanitized log rejected at line {number}: {kind}")
                return 1
    print("sanitized log scan ok")
    return 0


def filter_stdin():
    extra = literals()
    with open("join-sanitized.log", "w", encoding="utf-8") as log:
        for raw in sys.stdin:
            line = raw.rstrip("\r\n")
            if line.startswith("::add-mask::"):
                print(line, flush=True)
                continue
            kind = violation(line, extra)
            if kind:
                print(f"::error::join output rejected: sensitive pattern ({kind})", flush=True)
                return 1
            if not ALLOWED.fullmatch(line):
                print("::error::join output rejected: unexpected line", flush=True)
                return 1
            print(line, flush=True)
            log.write(line + "\n")
            log.flush()
    return 0


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--scan":
        sys.exit(scan(sys.argv[2]))
    if len(sys.argv) == 1:
        sys.exit(filter_stdin())
    print("usage: join-log.py [--scan FILE]")
    sys.exit(2)
