#!/bin/sh
# Checks, tests and, on Linux, trains and asks natively. Usage: ./test.sh [path/to/tokencraft]
set -u
T=${1:-tokencraft}
LIB="src/*.tc task/support.tc"
fail=0
say() { printf '%s\n' "$*"; }

# 1. every module checks: types, effects and names across all of them
if out=$("$T" check bin/fit.tc bin/ask.tc $LIB model/weights.tc tests/*.tc); then say "ok   check"; else say "FAIL check"; say "$out"; fail=1; fi

# 2. the examples: the maths against known values, the products by hand, the gradient of every
#    parameter against a difference quotient, the tokens, the text written
for f in tests/*.tc; do
  if out=$("$T" test "$f" $LIB); then say "ok   test $f"; else say "FAIL test $f"; say "$out" | grep -v '^(pass'; fail=1; fi
done

# 3. ask, in the interpreter, on each line of tests/ask.txt
ask_all() { while IFS= read -r line || [ -n "$line" ]; do printf '%s' "$line" | "$@"; done < tests/ask.txt; }
got=$(ask_all "$T" run bin/ask.tc $LIB model/weights.tc)
if [ "$got" = "$(cat tests/ask.expect)" ]; then say "ok   ask in the interpreter"; else say "FAIL ask in the interpreter"; say "$got"; fail=1; fi

# 4. on Linux: build both programs for this machine, train, and ask again
if [ "$(uname -s)" = Linux ]; then
  arch=$(uname -m | sed 's/x86_64/amd64/; s/aarch64/arm64/')
  mkdir -p out
  "$T" build --target "$arch" -o out/fit bin/fit.tc $LIB > /dev/null || { say "FAIL build fit"; fail=1; }
  "$T" build --target "$arch" -o out/ask bin/ask.tc $LIB model/weights.tc > /dev/null || { say "FAIL build ask"; fail=1; }
  # training gives the very bytes that are checked in, on amd64 and on arm64 alike
  if out/fit > out/weights.tc 2> out/fit.txt && cmp -s out/weights.tc model/weights.tc; then say "ok   fit on $arch gives model/weights.tc: $(cat out/fit.txt)"; else say "FAIL fit on $arch does not give model/weights.tc"; fail=1; fi
  got=$(ask_all out/ask)
  if [ "$got" = "$(cat tests/ask.expect)" ]; then say "ok   ask as a binary on $arch"; else say "FAIL ask as a binary on $arch"; say "$got"; fail=1; fi
fi
exit $fail
