#!/bin/sh
# check calls each test function by name, which shellcheck cannot follow.
# shellcheck disable=SC2329
# Tests bin/docs-tree, which judges REPO-6, REPO-8 and REPO-9 of the
# standard repo-standards. Each test builds a repository in a temporary
# folder, runs the script on it, and prints "ok" or "FAIL" with its name.
# The script exits 1 when any test fails.
set -u
cd "$(dirname "$0")/.." || exit 2
script=$(pwd)/bin/docs-tree
out=$(mktemp)
err=$(mktemp)
repo=$(mktemp -d)
trap 'rm -rf "$out" "$err" "$repo"' EXIT
failed=0
status=0

exits() { [ "$status" -eq "$1" ]; }
says() { grep -q -- "$1" "$err"; }
prints() { grep -q -- "$1" "$out"; }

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

# fresh empties the repository and starts it again as a git repository.
fresh() {
  rm -rf "$repo"
  mkdir -p "$repo"
  git -C "$repo" init -q
}

# doc <path> <words> [<link>...] writes <path> in the repository with one
# line per link, `[x](<link>)`, then filler up to <words> words. Each link
# line holds one word.
doc() {
  path=$1
  words=$2
  shift 2
  mkdir -p "$repo/$(dirname "$path")"
  : >"$repo/$path"
  for link in "$@"; do
    echo "[x]($link)" >>"$repo/$path"
  done
  awk -v n=$((words - $#)) 'BEGIN { for (i = 0; i < n; i++) printf "word%s", (i % 10 == 9 ? "\n" : " "); print "" }' >>"$repo/$path"
}

# good writes a tree that meets the three rules: every doc is linked from
# its parent and within its depth's budget, a folder uses README.md as its
# parent, and the generated docs are unlinked and over every budget.
good() {
  fresh
  doc AGENTS.md 20 DOCS.md
  doc DOCS.md 30 docs/a.md docs/b/
  doc docs/a.md 800 a/c.md
  doc docs/a/c.md 1600 ./c/d.md#part
  doc docs/a/c/d.md 3200
  # The link with a title holds two words, so the file holds 800.
  doc docs/b/README.md 799 "e.md \"title\"" "</docs/b/f/>"
  doc docs/b/e.md 1600
  doc docs/b/f/README.md 1600 g/
  doc docs/b/f/g/README.md 3200
  doc docs/reference/api.md 9000
  doc docs/commands.md 9000
}

run() {
  (cd "$repo" && sh "$script" "$@") >"$out" 2>"$err"
  status=$?
}

good_tree_passes() {
  good
  run --gate
  exits 0 &&
    prints '"id": "repo-standards/REPO-6", "result": "pass"' &&
    prints '"id": "repo-standards/REPO-8", "result": "pass"' &&
    prints '"id": "repo-standards/REPO-9", "result": "pass"'
}
check "a tree that meets the rules passes all three" good_tree_passes

directory_argument_is_read() {
  good
  sh "$script" "$repo" >"$out" 2>"$err"
  status=$?
  exits 0 && prints '"result": "pass"'
}
check "the script reads the repository its argument names" \
  directory_argument_is_read

no_docs_folder_passes() {
  fresh
  doc AGENTS.md 20 DOCS.md
  doc DOCS.md 10 README.md
  run --gate
  exits 0
}
check "a repository with DOCS.md and no docs/ passes" no_docs_folder_passes

missing_docs_md_fails() {
  fresh
  doc AGENTS.md 20 DOCS.md
  run --gate
  exits 1 && says "REPO-6: DOCS.md does not exist" &&
    prints '"id": "repo-standards/REPO-6", "result": "fail"'
}
check "a repository without DOCS.md fails REPO-6" missing_docs_md_fails

unlinked_docs_md_fails() {
  good
  doc AGENTS.md 20 README.md
  run --gate
  exits 1 && says "REPO-6: AGENTS.md does not link to DOCS.md"
}
check "an AGENTS.md that does not link DOCS.md fails REPO-6" \
  unlinked_docs_md_fails

over_budget_fails() {
  good
  doc docs/a.md 801 a/c.md
  doc docs/b/f/g/README.md 3201
  run --gate
  exits 1 && says "REPO-8: docs/a.md holds 801 words; its depth allows 800" &&
    says "REPO-8: docs/b/f/g/README.md holds 3201 words; its depth allows 3200"
}
check "a doc over its depth's budget fails REPO-8 naming it" over_budget_fails

too_deep_fails() {
  good
  doc docs/a/c/d/e.md 5
  run --gate
  exits 1 && says "REPO-8: docs/a/c/d/e.md sits deeper than docs/<a>/<b>/<c>.md"
}
check "a doc three folders below docs/ fails REPO-8" too_deep_fails

without_gate_exits_zero() {
  good
  doc docs/a.md 801 a/c.md
  run
  exits 0 && prints '"id": "repo-standards/REPO-8", "result": "fail"'
}
check "without --gate a failing rule still exits 0" without_gate_exits_zero

unlinked_child_fails() {
  good
  doc docs/a.md 800
  run --gate
  exits 1 && says "REPO-9: docs/a.md does not link to docs/a/c.md"
}
check "a doc its parent does not link fails REPO-9" unlinked_child_fails

link_from_grandparent_fails() {
  good
  doc docs/a.md 800
  doc DOCS.md 30 docs/a.md docs/b/ docs/a/c.md
  run --gate
  exits 1 && says "REPO-9: docs/a.md does not link to docs/a/c.md"
}
check "a link from DOCS.md does not stand for the parent's" \
  link_from_grandparent_fails

orphan_folder_fails() {
  good
  doc docs/x/y.md 5
  run --gate
  exits 1 && says "REPO-9: docs/x/y.md has no parent: neither docs/x/README.md nor docs/x.md exists"
}
check "a doc in a folder with no parent doc fails REPO-9" orphan_folder_fails

reference_link_passes() {
  good
  printf '[c]: a/c.md\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a reference-style link counts" reference_link_passes

crlf_reference_link_passes() {
  good
  printf '[c]: a/c.md\r\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a reference-style link in a file with CRLF line endings counts" \
  crlf_reference_link_passes

fenced_link_fails() {
  good
  printf '~~~\n[c](a/c.md)\n~~~\n' >"$repo/docs/a.md"
  run --gate
  exits 1 && says "REPO-9: docs/a.md does not link to docs/a/c.md"
}
check "a link inside a fenced code block does not count" fenced_link_fails

ignored_readme_is_no_parent() {
  good
  printf 'docs/a/README.md\n' >"$repo/.gitignore"
  doc docs/a/README.md 5 c.md
  doc docs/a.md 800
  run --gate
  exits 1 && says "REPO-9: docs/a.md does not link to docs/a/c.md"
}
check "a README.md that git ignores is not a folder's parent" \
  ignored_readme_is_no_parent

root_link_passes() {
  good
  printf 'See [c](/docs/a/c.md).\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a link from the repository's root counts" root_link_passes

ignored_file_is_left_out() {
  good
  printf 'docs/scratch.md\n' >"$repo/.gitignore"
  doc docs/scratch.md 2000
  run --gate
  exits 0
}
check "a file git ignores is left out" ignored_file_is_left_out

untracked_file_counts() {
  good
  doc docs/new.md 5
  run --gate
  exits 1 && says "REPO-9: DOCS.md does not link to docs/new.md"
}
check "a file git would add counts before git add" untracked_file_counts

quote_is_escaped() {
  good
  doc 'docs/q"x.md' 5
  run
  exits 0 && prints 'docs/q\\"x.md'
}
check "a path with a quote is escaped in the JSON" quote_is_escaped

not_a_repository_refused() {
  rm -rf "$repo"
  mkdir -p "$repo"
  run --gate
  exits 2 && says "docs-tree: .* is not a git work tree"
}
check "a folder outside git is refused with 2" not_a_repository_refused

unknown_flag_refused() {
  good
  run --strict
  exits 2 && says "usage: docs-tree"
}
check "an unknown flag is refused with 2" unknown_flag_refused

exit "$failed"
