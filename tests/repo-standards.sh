#!/bin/sh
# check calls each test function by name, which shellcheck cannot follow.
# shellcheck disable=SC2329
# Tests the standard repo-standards that this repository holds in
# profiles/: its rules and their groups, and its one word limit. Each test
# prints "ok" or "FAIL" with its name, and the script exits 1 when any test
# fails.
set -u
cd "$(dirname "$0")/.." || exit 2
fixtures=tests/fixtures
out=$(mktemp)
err=$(mktemp)
trap 'rm -f "$out" "$err"' EXIT
failed=0
status=0

exits() { [ "$status" -eq "$1" ]; }
says() { grep -q -- "$1" "$err"; }
prints() { [ "$(cat "$out")" = "$1" ]; }

# check <name> <test function> runs the function and reports the test.
check() {
  if "$2"; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    echo "  exit $status; stdout:"
    sed 's/^/    /' "$out"
    echo "  stderr:"
    sed 's/^/    /' "$err"
    failed=1
  fi
}

# limit <standard-dir> checks that <standard-dir>/profiles/limits.toml holds
# exactly one [[limit]], that its rule is an ID of the standard's profiles,
# and that it holds each file named AGENTS.md to 200 words. It keeps its exit
# status in $status, the rule IDs in $out and its message in $err. The
# reader takes the subset of TOML that limits.toml uses: comments, blank
# lines, [[limit]] headers and single-line rule, files and max_words keys.
limit() {
  sh bin/rule-groups "$1" >"$out" 2>"$err" || { status=2; return; }
  awk '
    FILENAME != limits { ids[$1] = 1; next }
    /^[ \t]*(#.*)?$/ { next }
    /^\[\[limit\]\][ \t]*$/ { count++; next }
    count && /^rule = "[^"]*"[ \t]*$/ { rule = $0; sub(/^rule = "/, "", rule); sub(/".*$/, "", rule); next }
    count && /^files = "[^"]*"[ \t]*$/ { files = $0; sub(/^files = "/, "", files); sub(/".*$/, "", files); next }
    count && /^max_words = [0-9]+[ \t]*$/ { words = $3; next }
    { printf "%s:%d: cannot read this line\n", FILENAME, FNR; bad = 1 }
    END {
      if (bad) exit 1
      if (count != 1) { printf "%s holds %d [[limit]] entries, not 1\n", limits, count; exit 1 }
      if (!(rule in ids)) { printf "%s names the rule \"%s\", which the profiles lack\n", limits, rule; exit 1 }
      if (files != "AGENTS.md" || words != 200) { printf "%s holds %s to %s words, not AGENTS.md to 200\n", limits, files, words; exit 1 }
    }
  ' limits="$1/profiles/limits.toml" "$out" "$1/profiles/limits.toml" >"$err"
  status=$?
}

profile_names_repo_1_in_size() {
  sh bin/rule-groups . >"$out" 2>"$err"
  status=$?
  exits 0 && prints "REPO-1 size"
}
check "the profile's one rule is REPO-1 in the group size" \
  profile_names_repo_1_in_size

limit_holds_agents_md_to_200_words() {
  limit .
  exits 0
}
check "limits.toml holds AGENTS.md to 200 words under REPO-1" \
  limit_holds_agents_md_to_200_words

# The twin of the next two tests: one limit of REPO-1, which the profile lists.
known_rule_passes() {
  limit "$fixtures/limit-known"
  exits 0
}
check "a limit whose rule the profile lists passes" known_rule_passes

unknown_rule_fails() {
  limit "$fixtures/limit-unknown-rule"
  exits 1 && says "REPO-2"
}
check "a limit whose rule the profile lacks fails naming the rule" \
  unknown_rule_fails

other_size_fails() {
  limit "$fixtures/limit-other-size"
  exits 1 && says "300"
}
check "a limit other than 200 words fails naming its size" other_size_fails

rule_groups_tests_pass() {
  sh tests/rule-groups.sh >"$out" 2>"$err"
  status=$?
  exits 0
}
check "the tests of bin/rule-groups pass" rule_groups_tests_pass

exit "$failed"
