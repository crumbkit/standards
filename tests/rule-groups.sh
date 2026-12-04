#!/bin/sh
# check calls each test function by name, which shellcheck cannot follow.
# shellcheck disable=SC2329
# Tests bin/rule-groups against the fixtures in tests/fixtures/ and checks
# the repository's own groups.toml. Each test prints "ok" or "FAIL" with its
# name, and the script exits 1 when any test fails.
set -u
cd "$(dirname "$0")/.." || exit 2
script=bin/rule-groups
fixtures=tests/fixtures
groups=$fixtures/groups.toml
out=$(mktemp)
err=$(mktemp)
trap 'rm -f "$out" "$err"' EXIT
failed=0
status=0

# run <standard-dir> [<groups.toml>] runs the script and keeps its exit
# status in $status, its stdout in $out and its stderr in $err.
run() {
  sh "$script" "$@" >"$out" 2>"$err"
  status=$?
}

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

known_group_prints_the_row() {
  run "$fixtures/known" "$groups"
  exits 0 && prints "BASE-1 build
BASE-2 testing"
}
check "a row with a known group prints its id and group and exits 0" \
  known_group_prints_the_row

empty_group_fails() {
  run "$fixtures/empty-group" "$groups"
  exits 1 && says "base.md:6" && says "BASE-2"
}
check "a row with an empty group cell exits 1 naming its id" empty_group_fails

unknown_group_fails() {
  run "$fixtures/unknown-group" "$groups"
  exits 1 && says "flakiness" && says "BASE-2"
}
check "a row naming an unknown group exits 1 naming the group" \
  unknown_group_fails

no_group_column_fails() {
  run "$fixtures/no-group-column" "$groups"
  exits 1 && says "base.md:3" && says "Group"
}
check "an id table with no group column exits 1" no_group_column_fails

unreadable_list_line_fails() {
  run "$fixtures/known" "$fixtures/bad-groups.toml"
  exits 2 && says "bad-groups.toml:4"
}
check "a groups.toml line the reader cannot read exits 2 naming the line" \
  unreadable_list_line_fails

missing_profiles_fail() {
  run "$fixtures/missing" "$groups"
  exits 2 && says "profiles"
}
check "a standard with no profiles exits 2" missing_profiles_fail

default_list_is_the_repository_list() {
  run "$fixtures/known"
  exits 0
}
check "the repository's groups.toml is the default list" \
  default_list_is_the_repository_list

# The repository's own list.
entries=$(grep -c '^\[\[group\]\]$' groups.toml)
ids=$(sed -n 's/^id = "\(.*\)"$/\1/p' groups.toml)
titles=$(sed -n 's/^title = "\(.*\)"$/\1/p' groups.toml)

list_parses() {
  run "$fixtures/known" groups.toml
  exits 0
}
check "the repository's groups.toml parses" list_parses

ids_are_unique() {
  [ "$(printf '%s\n' "$ids" | grep -c .)" -eq "$entries" ] &&
    [ -z "$(printf '%s\n' "$ids" | sort | uniq -d)" ]
}
check "every group has one unique id" ids_are_unique

titles_are_present() {
  [ "$(printf '%s\n' "$titles" | grep -c .)" -eq "$entries" ]
}
check "every group has a title" titles_are_present

list_is_short() {
  [ "$entries" -le 20 ]
}
check "the list holds at most 20 groups" list_is_short

exit "$failed"
