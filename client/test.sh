#!/bin/bash
set -uo pipefail
cd "$(dirname "$0")" || exit 1
{
  sw_vers
  xcodebuild -version
  swift --version
  swift test --disable-automatic-resolution
} 2>&1 | tee swift-test.log
result=${PIPESTATUS[0]}
python3 - "$result" <<'PY'
import re
import sys
from pathlib import Path
text = Path('swift-test.log').read_text(errors='replace')
def escape(s):
    return s.replace('%', '%25').replace('\r', '%0D').replace('\n', '%0A')
failed = re.findall(r"Test Case '([^']+)' failed", text)
for name in failed:
    print('::error::Failed test: ' + escape(name))
summaries = re.findall(r'Executed (\d+) tests?, with (\d+) failures?', text)
if summaries:
    run, failures = summaries[-1]
    print(f'::notice::Tests run={run}; failed={failures}; swift exit={sys.argv[1]}')
else:
    print('::notice::Tests run/failed unavailable; no XCTest summary; swift exit=' + sys.argv[1])
if sys.argv[1] != '0' and not failed:
    print('::error::Build/test command failed before named XCTest failures; inspect swift-test.log')
if sys.argv[1] == '0' and (not summaries or int(summaries[-1][0]) == 0):
    print('::error::Missing nonzero XCTest execution count')
    sys.exit(1)
PY
summary_result=$?
if [ "$result" -ne 0 ]; then exit "$result"; fi
exit "$summary_result"
