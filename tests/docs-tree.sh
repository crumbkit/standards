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
quiet() { [ ! -s "$err" ]; }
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

# good writes a tree that meets the three rules: DOCS.md reaches every doc
# through a chain of links, at full budget at each level, through a
# folder's README.md, a link with a title, a link from the root, a link to
# a folder and a link to a file outside the tree. The exempt docs are
# unreached and over every budget.
good() {
  fresh
  doc AGENTS.md 20 DOCS.md
  doc DOCS.md 400 docs/a.md docs/b/ README.md
  doc README.md 5
  doc docs/a.md 800 a/c.md
  doc docs/a/c.md 1600 ./c/d.md#part
  doc docs/a/c/d.md 3200
  # The link with a title holds two words, so the file holds 800.
  doc docs/b/README.md 799 "e.md \"title\"" "</docs/b/f/>"
  # docs/b/e.md is reached only through docs/b/f/README.md's sibling link.
  doc docs/b/e.md 1600 f/README.md
  doc docs/b/f/README.md 1600 g/
  doc docs/b/f/g/README.md 3200 ../../../../src/main.rs
  mkdir -p "$repo/src"
  echo 'fn main() {}' >"$repo/src/main.rs"
  doc docs/reference/api.md 9000 missing.md
  doc docs/commands.md 9000 missing.md
  doc docs/decisions/0001-one.md 9000 missing.md
}

run() {
  (cd "$repo" && sh "$script" "$@") >"$out" 2>"$err"
  status=$?
}

good_tree_passes() {
  good
  run --gate
  exits 0 && quiet &&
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
  doc README.md 5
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
  exits 1 && says "REPO-8: docs/a.md holds 801 words; level 2 allows 800" &&
    says "REPO-8: docs/b/f/g/README.md holds 3201 words; level 4 allows 3200"
}
check "a doc over its level's budget fails REPO-8 naming it" over_budget_fails

docs_md_over_budget_fails() {
  good
  doc DOCS.md 401 docs/a.md docs/b/
  run --gate
  exits 1 && says "REPO-8: DOCS.md holds 401 words; level 1 allows 400"
}
check "a DOCS.md over 400 words fails REPO-8" docs_md_over_budget_fails

too_deep_fails() {
  good
  doc docs/a/c/d.md 3200 d/e.md
  doc docs/a/c/d/e.md 5
  run --gate
  exits 1 && says "REPO-8: docs/a/c/d/e.md sits at level 5; the tree stops at level 4"
}
check "a doc at level 5 fails REPO-8" too_deep_fails

without_gate_exits_zero() {
  good
  doc docs/a.md 801 a/c.md
  run
  exits 0 && prints '"id": "repo-standards/REPO-8", "result": "fail"'
}
check "without --gate a failing rule still exits 0" without_gate_exits_zero

unreached_doc_fails() {
  good
  doc docs/a.md 800
  run --gate
  exits 1 && says "REPO-9: docs/a/c.md is not reached from DOCS.md" &&
    says "REPO-9: docs/a/c/d.md is not reached from DOCS.md"
}
check "a doc no chain of links reaches fails REPO-9 naming it" \
  unreached_doc_fails

link_from_any_reached_doc_passes() {
  good
  doc docs/a.md 800
  doc DOCS.md 30 docs/a.md docs/b/ docs/a/c.md
  run --gate
  exits 0
}
check "a link from any reached doc reaches a doc, not only its parent's" \
  link_from_any_reached_doc_passes

unreached_chain_does_not_count() {
  good
  doc docs/a.md 800
  doc docs/x.md 5 a/c.md
  run --gate
  exits 1 && says "REPO-9: docs/x.md is not reached from DOCS.md" &&
    says "REPO-9: docs/a/c.md is not reached from DOCS.md"
}
check "a link from an unreached doc reaches nothing" unreached_chain_does_not_count

broken_link_fails() {
  good
  doc docs/a.md 800 a/c.md a/gone.md "../src/none.rs#L1"
  run --gate
  exits 1 &&
    says "REPO-9: docs/a.md links to docs/a/gone.md, which does not exist" &&
    says "REPO-9: docs/a.md links to src/none.rs, which does not exist"
}
check "a relative link to a missing file fails REPO-9 naming both" \
  broken_link_fails

broken_link_in_unreached_doc_fails() {
  good
  doc docs/x.md 5 gone.md
  run --gate
  exits 1 && says "REPO-9: docs/x.md links to docs/gone.md, which does not exist"
}
check "a broken link in an unreached doc of the tree still fails" \
  broken_link_in_unreached_doc_fails

link_leaving_repository_fails() {
  good
  doc docs/a.md 800 a/c.md ../../other/README.md
  run --gate
  exits 1 && says "REPO-9: docs/a.md links to ../../other/README.md, which leaves the repository"
}
check "a relative link that leaves the repository fails REPO-9" \
  link_leaving_repository_fails

external_and_anchor_links_pass() {
  good
  doc docs/a.md 800 a/c.md https://example.com/x.md "mailto:a@b.c" "#part" "//example.com/x"
  run --gate
  exits 0
}
check "links with a scheme, a bare anchor or a host are not read" \
  external_and_anchor_links_pass

percent_escape_resolves() {
  good
  mkdir -p "$repo/docs/a"
  echo x >"$repo/docs/a/my file (1).txt"
  doc docs/a.md 800 a/c.md "a/my%20file%20%281%29.txt"
  run --gate
  exits 0
}
check "a percent-escaped link resolves to the file it names" \
  percent_escape_resolves

reference_link_passes() {
  good
  printf '[c]: a/c.md\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a reference definition counts as a link" reference_link_passes

crlf_reference_link_passes() {
  good
  printf '[c]: a/c.md\r\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a reference definition in a file with CRLF line endings counts" \
  crlf_reference_link_passes

footnote_is_no_link() {
  good
  printf '[c]: a/c.md\n[^1]: see the note\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a footnote definition is not read as a link" footnote_is_no_link

fenced_link_does_not_count() {
  good
  printf '~~~\n[c](a/c.md)\n[d](gone.md)\n~~~\n' >"$repo/docs/a.md"
  run --gate
  exits 1 && says "REPO-9: docs/a/c.md is not reached from DOCS.md" &&
    ! says "gone.md"
}
check "a link inside a fenced code block neither reaches nor breaks" \
  fenced_link_does_not_count

fence_closes_only_on_its_own_marker() {
  good
  # The backticks are Markdown, not shell.
  # shellcheck disable=SC2016
  printf '````md\n```\n[d](gone.md)\n```\n````\n[c](a/c.md)\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a fence closes only on a marker of its own kind and length" \
  fence_closes_only_on_its_own_marker

code_span_link_does_not_count() {
  good
  # The backticks are Markdown, not shell.
  # shellcheck disable=SC2016
  printf '[c](a/c.md) and `[d](gone.md)` and ``[e](gone.md)``\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a link inside a code span is not read" code_span_link_does_not_count

list_item_fence_counts() {
  good
  # The backticks are Markdown, not shell.
  # shellcheck disable=SC2016
  printf -- '- run:\n- ```sh\n  [d](gone.md)\n  ```\n- See [c](a/c.md).\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a fence opened in a list item hides its links and then closes" \
  list_item_fence_counts

quote_fence_counts() {
  good
  printf '> ~~~\n> [d](gone.md)\n> ~~~\n[c](a/c.md)\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a fence in a blockquote hides its links" quote_fence_counts

backtick_info_is_no_fence() {
  good
  # shellcheck disable=SC2016
  printf '```x``` and [c](a/c.md)\n[e](gone.md)\n' >"$repo/docs/a.md"
  run --gate
  exits 1 && says "REPO-9: docs/a.md links to docs/gone.md, which does not exist"
}
check "backticks with a backtick in the info string open no fence" \
  backtick_info_is_no_fence

comment_link_does_not_count() {
  good
  printf '<!-- [d](gone.md) --> [c](a/c.md) <!--\n[e](gone.md)\n-->\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a link inside an HTML comment is not read" comment_link_does_not_count

comment_opener_in_code_span_opens_no_comment() {
  good
  # docs/a.md reaches docs/a/c.md only through the link after the code
  # span, and the broken link on the next line must still be read.
  # The backticks are Markdown, not shell.
  # shellcheck disable=SC2016
  printf 'A comment opens with `<!--` and ``a ` <!--``.\n[c](a/c.md)\n[e](gone.md)\n' >"$repo/docs/a.md"
  run --gate
  exits 1 && says "REPO-9: docs/a.md links to docs/gone.md, which does not exist" &&
    ! says "docs/a/c.md is not reached"
}
check "a comment opener inside a code span opens no comment" \
  comment_opener_in_code_span_opens_no_comment

escaped_bracket_is_no_link() {
  good
  printf '[c](a/c.md) and \\[d\\](gone.md)\n' >"$repo/docs/a.md"
  run --gate
  exits 0
}
check "a backslash-escaped bracket makes no link" escaped_bracket_is_no_link

control_character_is_escaped() {
  good
  doc "$(printf 'docs/c\001x.md')" 5
  run
  exits 0 && prints 'docs/c\\u0001x.md'
}
check "a control character in a path is escaped in the JSON" \
  control_character_is_escaped

ignored_file_is_left_out() {
  good
  printf 'docs/scratch.md\n' >"$repo/.gitignore"
  doc docs/scratch.md 2000
  run --gate
  exits 0
}
check "a file git ignores is left out of the tree" ignored_file_is_left_out

ignored_target_is_missing() {
  good
  printf 'docs/a/built.html\n' >"$repo/.gitignore"
  echo x >"$repo/docs/a/built.html"
  doc docs/a.md 800 a/c.md a/built.html
  run --gate
  exits 1 && says "REPO-9: docs/a.md links to docs/a/built.html, which does not exist"
}
check "a link to a file git ignores is broken" ignored_target_is_missing

untracked_file_counts() {
  good
  doc docs/new.md 5
  run --gate
  exits 1 && says "REPO-9: docs/new.md is not reached from DOCS.md"
}
check "a file git would add counts before git add" untracked_file_counts

quote_is_escaped() {
  good
  doc 'docs/q"x.md' 5
  run
  exits 0 && prints 'docs/q\\"x.md'
}
check "a path with a quote is escaped in the JSON" quote_is_escaped

link_with_hashes_prints_escaped() {
  good
  doc docs/z.md 5 'x%23%23[error]y.md'
  run
  exits 0 && says 'links to docs/x\\#\\#\[error\]y.md, which does not exist' && ! says '##\['
}
check "a link whose target decodes to ##[ prints each # as \\#" link_with_hashes_prints_escaped

path_with_hashes_prints_escaped() {
  good
  doc 'docs/p##[error]q.md' 5
  run
  exits 0 && says 'docs/p\\#\\#\[error\]q.md is not reached' && ! says '##\['
}
check "a doc whose path holds ##[ prints each # as \\#" path_with_hashes_prints_escaped

link_with_carriage_return_prints_escaped() {
  good
  doc docs/z.md 5 "$(printf 'a\r::error::b.md')"
  run
  exits 0 && says 'links to docs/a\\u000d::error::b.md, which does not exist' && ! says "$(printf '\r')"
}
check "a link whose target holds a carriage return prints it as \\u000d" link_with_carriage_return_prints_escaped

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
