"""Forward masking commands directly to Actions; persist only allowlisted results."""
import re
import sys

allowed = re.compile(
    r"(device code: [A-Z0-9-]{4,16} at https://microsoft\.com/link|"
    r"entitlement (yes|no)|profile ok: [a-fA-F0-9]{8}|"
    r"login failed(?:: (missing configuration|XSTS [0-9]+|HTTP [0-9]+|expired|denied|invalid response or transport))?)"
)
with open("login-sanitized.log", "w", encoding="utf-8") as log:
    for line in sys.stdin:
        line = line.rstrip("\n")
        if line.startswith("::add-mask::"):
            print(line, flush=True)
        elif allowed.fullmatch(line):
            print(line, flush=True)
            log.write(line + "\n")
            log.flush()
        else:
            print("login output rejected", flush=True)
            sys.exit(1)
