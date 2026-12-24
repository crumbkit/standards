#!/bin/sh
# check calls each test function by name, which shellcheck cannot follow.
# shellcheck disable=SC2329
# Tests bin/rule-groups against the fixtures in tests/fixtures/ and checks
# the repository's own groups.toml. Each test prints "ok" or "FAIL" with its
# name, and the script exits 1 when any test fails.
set -u
cd "$(dirname "$0")/.." || exit 2
root=$PWD
script=$root/bin/rule-groups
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

# The twin of this test is full-row, the same table with BASE-2 in its ID cell.
empty_id_fails() {
  run "$fixtures/empty-id" "$groups"
  exits 1 && says "base.md:6" && says "empty ID cell" && prints "BASE-1 build"
}
check "a row with an empty id cell exits 1 naming its line" empty_id_fails

# The twin of this test is known, whose BASE-2 group sits in backticks.
blank_group_fails() {
  run "$fixtures/blank-group" "$groups"
  exits 1 && says "base.md:6" && says "BASE-2 has an empty Group cell"
}
check "a group cell of backticks around a space exits 1 as empty" \
  blank_group_fails

# The twin of this test is ticked-id, whose BASE-2 id sits in backticks.
blank_id_fails() {
  run "$fixtures/blank-id" "$groups"
  exits 1 && says "base.md:6" && says "empty ID cell" && prints "BASE-1 build"
}
check "an id cell of backticks around a space exits 1 as empty" blank_id_fails

ticked_id_prints_the_bare_id() {
  run "$fixtures/ticked-id" "$groups"
  exits 0 && prints "BASE-1 build
BASE-2 testing"
}
check "an id cell in backticks prints the id without them" \
  ticked_id_prints_the_bare_id

# The withdrawn row names a group the list lacks, so the row is left out
# before its group is checked. BASE-3 sits in a table with no Rule column,
# so its Check cell starting with Withdrawn. does not leave it out.
withdrawn_row_is_left_out() {
  run "$fixtures/withdrawn-row" "$groups"
  exits 0 && prints "BASE-1 build
BASE-3 testing"
}
check "a row whose rule cell starts with Withdrawn. prints nothing" \
  withdrawn_row_is_left_out

# awk reads an operand such as k=v/groups.toml as a variable assignment, so
# these tests run from a folder whose relative paths hold an equals sign.
eq=$(mktemp -d)
mkdir -p "$eq/k=v" "$eq/std=1" "$eq/d/a=b"
cp "$groups" "$eq/k=v/groups.toml"
cp "$groups" "$eq/d/a=b/groups.toml"
mkdir -p "$eq/d/s=1" "$eq/ê=b"
cp "$groups" "$eq/ê=b/groups.toml"
cp -R "$fixtures/known/profiles" "$eq/d/s=1/profiles"
cp -R "$fixtures/known/profiles" "$eq/std=1/profiles"
equals_list_path_reads_the_list() {
  cd "$eq" || return 1
  run "$root/$fixtures/known" k=v/groups.toml
  cd "$root" || return 1
  exits 0 && prints "BASE-1 build
BASE-2 testing"
}
check "a relative list path holding an equals sign is read as the list" \
  equals_list_path_reads_the_list

equals_standard_path_reads_the_profiles() {
  cd "$eq" || return 1
  run std=1 "$root/$groups"
  cd "$root" || return 1
  exits 0 && prints "BASE-1 build
BASE-2 testing"
}
check "a relative standard path holding an equals sign is read" \
  equals_standard_path_reads_the_profiles

# A relative path such as d/a=b holds an equals sign, but awk reads it as a
# file because d/a is not a variable name, so the script leaves it as given
# and its messages name it as the caller did.
# The twin of the next test: the same shape of path, readable, is read.
plain_equals_list_path_reads_the_list() {
  cd "$eq" || return 1
  run "$root/$fixtures/known" d/a=b/groups.toml
  cd "$root" || return 1
  exits 0 && prints "BASE-1 build
BASE-2 testing"
}
check "a list path whose equals sign follows a slash is read as the list" \
  plain_equals_list_path_reads_the_list

plain_equals_list_path_is_named_as_given() {
  cd "$eq" || return 1
  run "$root/$fixtures/known" k/a=b/groups.toml
  cd "$root" || return 1
  exits 2 && says "cannot read the group list k/a=b/groups.toml\$"
}
check "a list path whose equals sign follows a slash is named as given" \
  plain_equals_list_path_is_named_as_given

# The twin of the next test: the same shape of path, readable, is read.
plain_equals_standard_path_reads_the_profiles() {
  cd "$eq" || return 1
  run d/s=1 "$root/$groups"
  cd "$root" || return 1
  exits 0 && prints "BASE-1 build
BASE-2 testing"
}
check "a standard path whose equals sign follows a slash is read" \
  plain_equals_standard_path_reads_the_profiles

# macOS awk in a UTF-8 locale reads an operand such as ê=b/groups.toml as
# an assignment, so a path whose equals sign follows no slash gets a ./
# prefix whatever its first character. The locale is set on the sh command
# alone, because some shells keep a variable set before a function call.
accented_list_path_reads_the_list() {
  cd "$eq" || return 1
  LC_ALL=en_US.UTF-8 sh "$script" "$root/$fixtures/known" ê=b/groups.toml \
    >"$out" 2>"$err"
  status=$?
  cd "$root" || return 1
  exits 0 && prints "BASE-1 build
BASE-2 testing"
}
check "a list path starting with a non-ASCII letter is read as the list" \
  accented_list_path_reads_the_list

plain_equals_standard_path_is_named_as_given() {
  cd "$eq" || return 1
  run s/t=1 "$root/$groups"
  cd "$root" || return 1
  exits 2 && says "rule-groups: s/t=1 has no profiles"
}
check "a standard path whose equals sign follows a slash is named as given" \
  plain_equals_standard_path_is_named_as_given

rm -rf "$eq"

# A # in a profile's name or a cell prints with a backslash before it, and a
# control character as its \u escape, so no printed line holds ##[. The
# profiles are written in a temporary folder.
odd=$(mktemp -d)
# odd_profile <name> <id cell> <group cell> writes one profile in $odd.
odd_profile() {
  rm -rf "$odd/profiles"
  mkdir -p "$odd/profiles"
  printf '| ID | Rule | Group |\n| --- | --- | --- |\n| %s | A rule. | %s |\n' "$2" "$3" >"$odd/profiles/$1"
}

profile_name_with_hashes_prints_escaped() {
  odd_profile 'p##[error]q.md' BASE-1 ''
  run "$odd" "$groups"
  exits 1 && says 'p\\#\\#\[error\]q.md:3: BASE-1 has an empty Group cell' && ! says '##\['
}
check "a profile whose name holds ##[ prints each # as \\#" \
  profile_name_with_hashes_prints_escaped

id_with_hashes_prints_escaped() {
  odd_profile base.md 'BASE##[error]1' build
  run "$odd" "$groups"
  exits 0 && prints 'BASE\#\#[error]1 build'
}
check "an ID that holds ##[ prints each # as \\#" id_with_hashes_prints_escaped

id_with_carriage_return_prints_escaped() {
  odd_profile base.md "$(printf 'BASE\r::error::1')" nope
  run "$odd" "$groups"
  exits 1 && says 'BASE\\u000d::error::1 names the group "nope"' && ! says "$(printf '\r')"
}
check "an ID that holds a carriage return prints it as \\u000d" \
  id_with_carriage_return_prints_escaped

id_starting_with_colon_prints_escaped() {
  odd_profile base.md '::error::x' build
  run "$odd" "$groups"
  exits 0 && prints '\::error::x build'
}
check "an ID that starts with a colon prints a backslash before it" \
  id_starting_with_colon_prints_escaped

# awk trims only spaces and tabs, so a no-break space stays before the colon.
id_starting_with_no_break_space_prints_escaped() {
  odd_profile base.md "$(printf '\302\240::error::x')" build
  run "$odd" "$groups"
  exits 0 && prints "$(printf '\\\302\240::error::x build')"
}
check "an ID that starts with a no-break space prints a backslash before it" \
  id_starting_with_no_break_space_prints_escaped

# The twin of the colon test: a colon after the first character prints as is.
id_with_inner_colons_prints_as_is() {
  odd_profile base.md 'BASE::1' build
  run "$odd" "$groups"
  exits 0 && prints 'BASE::1 build'
}
check "an ID whose colons follow its first character prints as written" \
  id_with_inner_colons_prints_as_is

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
