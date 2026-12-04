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
  exits 0 && prints "BASE-1 build
BASE-2 testing"
}
check "the repository's groups.toml is the default list" \
  default_list_is_the_repository_list

short_row_fails() {
  run "$fixtures/short-row" "$groups"
  exits 1 && says "base.md:6" && says "BASE-2"
}
check "a row that stops before its group cell exits 1 naming its id" \
  short_row_fails

full_row_prints() {
  run "$fixtures/full-row" "$groups"
  exits 0 && prints "BASE-1 build
BASE-2 testing"
}
check "the same table with every group cell filled exits 0" full_row_prints

duplicate_id_fails() {
  run "$fixtures/known" "$fixtures/duplicate-id.toml"
  exits 2 && says "duplicate-id.toml:6" && says "build"
}
check "a group id listed twice exits 2 naming the line" duplicate_id_fails

missing_title_fails() {
  run "$fixtures/known" "$fixtures/missing-title.toml"
  exits 2 && says "missing-title.toml:5"
}
check "a group with no title exits 2 naming the group" missing_title_fails

# A list whose path holds a backslash is still read as the list.
odd=$(mktemp -d)
mkdir "$odd/a\\b"
cp "$groups" "$odd/a\\b/groups.toml"
backslash_path_reads_the_list() {
  run "$fixtures/known" "$odd/a\\b/groups.toml"
  exits 0 && prints "BASE-1 build
BASE-2 testing"
}
check "a list whose path holds a backslash is read as the list" \
  backslash_path_reads_the_list
rm -rf "$odd"

# The repository's own list. The reader refuses a duplicate id or a missing
# title, so these tests check only that it reads the list and its size.
list_parses() {
  run "$fixtures/known" groups.toml
  exits 0 && prints "BASE-1 build
BASE-2 testing"
}
check "the repository's groups.toml parses" list_parses

list_is_short() {
  [ "$(grep -c '^\[\[group\]\]$' groups.toml)" -le 20 ]
}
check "the list holds at most 20 groups" list_is_short

exit "$failed"
