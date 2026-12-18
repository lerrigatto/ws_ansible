#!/usr/bin/env bash
# Run every fix in order, then verify.
# Usage: sudo ~/scripts/run-all.sh [FROM]   e.g. `run-all.sh 04` resumes at step 04.
set -euo pipefail
cd "$(dirname "$0")"
readonly FROM=${1:-00}
for s in [0-9][0-9]-*.sh; do
  [[ $s == 99-verify.sh ]] && continue
  [[ ${s:0:2} < $FROM ]] && continue
  echo; echo "########## $s"
  "./$s"
done
echo; echo "########## 99-verify.sh"
./99-verify.sh
