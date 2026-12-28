#!/usr/bin/env bash
# Tests bin/file-size, which judges REPO-12. Each case builds a throwaway
# git repository, most with a branch main and a branch feature, runs the
# script on the checked-out commit against a base commit, such as main or
# HEAD^1, and checks its exit status: 0
# when every source file keeps to the limit, 1 when one breaks it, 2 when
# the script cannot find the merge base. Each refusal has a twin that
# passes. It prints one line per case and exits 1 when any case fails.
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/bin/file-size"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

export GIT_AUTHOR_NAME=file-size GIT_AUTHOR_EMAIL=file-size@example.invalid
export GIT_COMMITTER_NAME=file-size GIT_COMMITTER_EMAIL=file-size@example.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

failures=0
case_number=0

# lines <count> prints <count> numbered lines.
lines() {
  if [ "$1" -gt 0 ]; then
    seq 1 "$1" | sed 's/^/# line /'
  fi
}

# indent prints its standard input with each line indented.
indent() {
  sed "s/^/    /"
}

# write <path> <count> writes a file of <count> lines in the current repository.
write() {
  mkdir -p "$(dirname "$1")"
  lines "$2" >"$1"
}

# new_repo makes a repository with one empty commit on main and enters it.
new_repo() {
  case_number=$((case_number + 1))
  repo="$scratch/case-$case_number"
  git init -q -b main "$repo"
  cd "$repo"
  git commit -q --allow-empty -m base
}

commit() {
  git add -A
  git commit -q --allow-empty -m "$1"
}

# head_branch starts the feature branch from main.
head_branch() {
  git switch -q -c feature
}

# fail <name> <reason> records a failed case with the script's output.
fail() {
  echo "FAIL $1: $2"
  indent <<<"$output"
  failures=$((failures + 1))
}

# expect <name> <status> [<text>] runs the script against $base, which is
# main unless a case sets it, and checks its exit status and, when given,
# that its output contains <text>. It runs the script from the directory
# that run_from names, relative to the repository, or from its top level.
run_from=""
base=main
expect() {
  local name="$1" want="$2" text="${3:-}" got=0
  if [ -n "$run_from" ]; then
    cd "$run_from"
    run_from=""
  fi
  output="$("$script" "$base" 2>&1)" || got=$?
  base=main
  if [ "$got" -ne "$want" ]; then
    fail "$name" "exit $got, expected $want"
  elif [ -n "$text" ] && ! grep -qF -- "$text" <<<"$output"; then
    fail "$name" "output lacks '$text'"
  else
    echo "ok   $name"
  fi
  cd "$scratch"
}

# new_file <path> <count> <name> <status> [<text>] checks a branch that adds
# one file of <count> lines.
new_file() {
  new_repo
  head_branch
  write "$1" "$2"
  commit add
  expect "$3" "$4" "${5:-}"
}

# change_file <path> <before> <after> <name> <status> [<text>] checks a
# branch that takes a file from <before> to <after> lines.
change_file() {
  new_repo
  write "$1" "$2"
  commit base-file
  head_branch
  write "$1" "$3"
  commit change
  expect "$4" "$5" "${6:-}"
}

change_file crates/a/src/big.rs 400 401 "a file growing from 400 to 401 lines fails" 1 '"crates/a/src/big.rs": 400 -> 401 lines'
change_file crates/a/src/big.rs 380 401 "a file growing from 380 to 401 lines fails" 1 '"crates/a/src/big.rs": 380 -> 401 lines'
change_file crates/a/src/big.rs 380 400 "a file growing from 380 to 400 lines passes" 0
change_file crates/a/src/over.rs 1200 1201 "a file of 1200 lines growing to 1201 fails" 1 '"crates/a/src/over.rs": 1200 -> 1201 lines'
change_file crates/a/src/over.rs 1200 1100 "a file of 1200 lines shrinking to 1100 passes" 0

# A file that keeps its length while one of its lines changes passes.
for count in 400 1200; do
  new_repo
  write crates/a/src/big.rs "$count"
  commit base-file
  head_branch
  sed -i.bak 's/line 5$/line five/' crates/a/src/big.rs && rm crates/a/src/big.rs.bak
  commit edit
  expect "a file of $count lines that changes and stays at $count passes" 0
done

new_file crates/a/src/new.rs 401 "a new file of 401 lines fails" 1 '"crates/a/src/new.rs": 0 -> 401 lines'
new_file crates/a/src/new.rs 400 "a new file of 400 lines passes" 0

# Every extension REPO-12 lists is a source file anywhere in the repository.
for ext in rs star ts tsx js jsx mjs swift py sh rb go kt; do
  new_file "tools/x/new.$ext" 401 "a new .$ext file of 401 lines outside crates/ fails" 1 "\"tools/x/new.$ext\": 0 -> 401 lines"
done
for name in README.md data.json notes.txt Makefile; do
  new_file "tools/x/$name" 2000 "a new $name of 2000 lines passes" 0
done

# script <path> <first-line> <count> writes a file of <count> lines whose
# first line is <first-line>.
script() {
  mkdir -p "$(dirname "$1")"
  { printf '%s\n' "$2"; lines $(($3 - 1)); } >"$1"
}

# new_script <path> <first-line> <count> <name> <status> [<text>] checks a
# branch that adds one file of <count> lines whose first line is
# <first-line>.
new_script() {
  new_repo
  head_branch
  script "$1" "$2" "$3"
  commit add
  expect "$4" "$5" "${6:-}"
}

# A file without an extension counts when its #! line names sh, bash, zsh,
# python, python3, ruby or node, directly or through env.
for line in '#!/bin/sh' '#!/bin/bash' '#!/bin/zsh' '#! /bin/sh' '#!/usr/bin/env bash' '#!/usr/bin/python3' '#!/usr/bin/env python3' '#!/usr/bin/env python' '#!/usr/bin/env -S python3 -u' '#!/usr/bin/env ruby' '#!/usr/bin/env node' '#!/bin/bash -eu' '#!/usr/bin/env -Sbash -e' '#!/usr/bin/env LC_ALL=C python3'; do
  new_script scripts/runbook "$line" 401 "a new extensionless file of 401 lines with $line fails" 1 '"scripts/runbook": 0 -> 401 lines'
done
new_script scripts/runbook '#!/usr/bin/env bash' 400 "a new extensionless file of 400 lines with a bash #! line passes" 0
new_script scripts/runbook $'#!/bin/sh\r' 401 "a new extensionless file of 401 lines whose #!/bin/sh line ends in CR LF fails" 1 '"scripts/runbook": 0 -> 401 lines'
for line in '#!/usr/bin/env fish' '#!/usr/bin/perl' '#!/usr/bin/awk -f' '# not a #! line' '#!'; do
  new_script scripts/runbook "$line" 2000 "a new extensionless file of 2000 lines with $line passes" 0
done
new_script tools/x/notes.txt '#!/bin/sh' 2000 "a new notes.txt of 2000 lines with a #! line passes" 0
new_script tests/run '#!/bin/sh' 2000 "a new extensionless file under tests/ with a #! line passes" 0

# A binary file without an extension passes and prints no error.
new_repo
head_branch
mkdir -p bin
{ printf '\177ELF\0\0\0\1'; lines 2000; } >bin/tool
printf '#!\0\0\0/bin/sh\n' >bin/nul-shebang
lines 2000 >>bin/nul-shebang
commit add
expect "a new binary file of 2000 lines passes" 0 "file-size: no source file crossed"
[ "$output" = "file-size: no source file crossed 400 lines or grew while over it" ] || fail "a new binary file prints nothing else" "unexpected output"

# The base reads the first line of the file at the merge base.
new_repo
script scripts/runbook '#!/usr/bin/env bash' 450
commit base-file
head_branch
script scripts/runbook '#!/usr/bin/env bash' 451
commit grow
expect "an extensionless bash file of 450 lines that grows to 451 fails" 1 '"scripts/runbook": 450 -> 451 lines'

new_repo
script scripts/runbook '# no #! yet' 450
commit base-file
head_branch
script scripts/runbook '#!/bin/sh' 450
commit gain
expect "an extensionless file of 450 lines that gains a #! line fails as new to the check" 1 '"scripts/runbook": 0 -> 450 lines; the merge base did not count this file'

new_repo
script scripts/runbook '# no #! yet' 300
commit base-file
head_branch
script scripts/runbook '#!/bin/sh' 301
commit gain
expect "an extensionless file of 300 lines that gains a #! line and grows to 301 passes" 0

new_repo
script scripts/runbook '#!/bin/sh' 450
commit base-file
head_branch
script scripts/runbook '# no #! now' 900
commit lose
expect "an extensionless file of 450 lines that loses its #! line and grows to 900 passes" 0

# A renamed file is compared with its old path.
for ext in rs ts; do
  new_repo
  write "src/over.$ext" 900
  commit base-file
  head_branch
  mkdir -p src/moved
  git mv "src/over.$ext" "src/moved/over.$ext"
  commit rename
  expect "a renamed .$ext file of 900 lines passes" 0
done
new_repo
write src/over.ts 900
commit base-file
head_branch
mkdir -p src/moved
git mv src/over.ts src/moved/over.ts
echo '// one more' >>src/moved/over.ts
commit rename-and-grow
expect "a renamed file of 900 lines that grows to 901 fails" 1 '"src/moved/over.ts": 900 -> 901 lines'

# Test files, fixtures and vendored files of 1,000 lines pass.
for path in crates/a/src/module/tests.rs crates/a/src/module_tests.rs \
  crates/a/tests/suite.rs crates/a/src/module/tests/case.rs \
  crates/a/benches/bench.rs crates/a/fixtures/sample.rs \
  web/test/app.js web/src/__tests__/app.tsx Sources/Tests/AppTests.swift \
  spec/models/user.rb lib/user_spec.rb web/src/app.test.ts web/src/app.spec.js \
  pkg/user_test.go tools/test_user.py vendor/lib/big.go web/vendor/big.js; do
  new_file "$path" 1000 "a 1000-line $path passes" 0
done

# A name that only holds test or spec, or a test pattern of another
# language, is a source file.
for path in src/contest.ts src/specimen/a.rs src/latest.rs tools/test_user.rb lib/spec.rb; do
  new_file "$path" 401 "a 401-line $path fails" 1 "\"$path\": 0 -> 401 lines"
done

# Files that .gitattributes marks linguist-generated or linguist-vendored
# pass, and one it marks linguist-generated=false is a source file.
for attribute in linguist-generated linguist-generated=true linguist-vendored; do
  new_repo
  echo "gen/** $attribute" >.gitattributes
  commit attributes
  head_branch
  write gen/api.ts 1000
  commit add
  expect "a 1000-line file marked $attribute passes" 0
done
new_repo
echo "gen/** linguist-generated=false" >.gitattributes
commit attributes
head_branch
write gen/api.ts 1000
commit add
expect "a 1000-line file marked linguist-generated=false fails" 1 '"gen/api.ts": 0 -> 1000 lines'

# The attributes come from each commit's own .gitattributes: a file the base
# marks linguist-generated, whose mark the branch removes, counts from 0.
new_repo
echo "gen/** linguist-generated" >.gitattributes
write gen/api.ts 1000
commit generated
head_branch
git rm -q .gitattributes
sed -i.bak 's/line 5$/line five/' gen/api.ts && rm gen/api.ts.bak
commit unmark
expect "a 1000-line file whose linguist-generated mark the branch removes fails" 1 '"gen/api.ts": 0 -> 1000 lines'

# A production file beside a test file fails, and only it is named.
new_repo
head_branch
write crates/a/src/module/tests.rs 2000
write crates/a/src/testsuite.rs 2000
commit tests-and-production
expect "a production file of 2000 lines beside a tests.rs fails" 1 '"crates/a/src/testsuite.rs": 0 -> 2000 lines'
if ! grep -qF '"crates/a/src/testsuite.rs"' <<<"$output" || grep -qF 'tests.rs"' <<<"$output"; then
  fail "the failure names only the production file" "it lacks testsuite.rs or names tests.rs"
else
  echo "ok   the failure names only the production file"
fi

# A file with a space in its path is read.
new_file "crates/a/src/odd name.rs" 401 "a new file of 401 lines with a space in its path fails" 1 '"crates/a/src/odd name.rs": 0 -> 401 lines'
new_file "crates/a/src/odd name.rs" 400 "a new file of 400 lines with a space in its path passes" 0

# A path with a line feed prints quoted on one line, so no printed line
# starts with the path's second line.
new_file $'src/odd\n::notice::name.rs' 401 "a path with a line feed prints quoted" 1 '"src/odd\n::notice::name.rs": 0 -> 401 lines'
if ! grep -qF '::notice::name.rs": 0 -> 401' <<<"$output" || grep -qE '^[[:space:]]*::' <<<"$output"; then
  fail "no printed line starts with the path's second line" "it lacks the quoted path or a line starts with ::"
else
  echo "ok   no printed line starts with the path's second line"
fi
new_file 'src/say "hi"\.rs' 401 "a path with a quote and a backslash prints them escaped" 1 '"src/say \"hi\"\\.rs": 0 -> 401 lines'
new_file $'src/tab\there.rs' 401 "a path with a tab prints it as \\t" 1 '"src/tab\there.rs": 0 -> 401 lines'

# A # in a path prints as \#, so no printed line holds ##[ from a path.
new_file 'src/a##[error]b.rs' 401 "a path with ##[ prints each # as \\#" 1 '"src/a\#\#[error]b.rs": 0 -> 401 lines'
if grep -qF '##[' <<<"$output"; then
  fail "no printed line holds ##[ from a path" "a line holds ##["
else
  echo "ok   no printed line holds ##[ from a path"
fi
new_repo
head_branch
base='no##[such'
expect "a base that holds ##[ prints each # as \\#" 2 '"no\#\#[such" names no commit'
if grep -qF '##[' <<<"$output"; then
  fail "no printed line holds ##[ from the base" "a line holds ##["
else
  echo "ok   no printed line holds ##[ from the base"
fi

# A renamed file of 1,200 lines whose new path has a space passes.
new_repo
write crates/a/src/over.rs 1200
commit base-file
head_branch
git mv crates/a/src/over.rs "crates/a/src/odd over.rs"
commit rename
expect "a renamed file of 1200 lines whose new path has a space passes" 0

# A test file renamed to a production path counts as new.
new_repo
write crates/a/tests/suite.rs 3000
commit base-file
head_branch
mkdir -p crates/a/src
git mv crates/a/tests/suite.rs crates/a/src/prod.rs
commit rename
expect "a test file of 3000 lines renamed to a production path fails" 1 '"crates/a/src/prod.rs": 0 -> 3000 lines; the merge base did not count this file'
new_repo
write crates/a/tests/suite.rs 3000
commit base-file
head_branch
git mv crates/a/tests/suite.rs crates/a/tests/other.rs
commit rename
expect "a test file of 3000 lines renamed to another test path passes" 0

# A new file over the limit says how to keep a move a move.
new_file src/new.py 450 "a new file over the limit names the lines to remove and the move" 1 "remove 50 lines"
if grep -qF "move it in a pull request of its own" <<<"$output"; then
  echo "ok   a new file over the limit suggests a move-only pull request"
else
  fail "a new file over the limit suggests a move-only pull request" "output lacks 'move it in a pull request of its own'"
fi

# Growth on main after the branch point is not the branch's: the branch is
# compared with the merge base, not with main's tip.
main_grows_after_branch() {
  new_repo
  write crates/a/src/over.rs 1200
  commit base-file
  head_branch
  "$@"
  rm -f crates/a/src/*.bak
  commit feature-1
  git switch -q main
  write crates/a/src/over.rs 1300
  commit main-grows
  git switch -q feature
}
main_grows_after_branch write crates/a/src/other.rs 10
expect "a branch that leaves a file main grew after the branch point passes" 0
main_grows_after_branch sed -i.bak 's/line 5$/line five/' crates/a/src/over.rs
expect "a branch that edits a file main grew after the branch point passes" 0
main_grows_after_branch write crates/a/src/over.rs 1201
expect "a branch that grows a file main grew after the branch point fails" 1 '"crates/a/src/over.rs": 1200 -> 1201 lines'

# A file that main deletes or renames after the branch point, and that the
# branch leaves alone, is not the branch's either.
main_changes_after_branch() {
  new_repo
  write crates/a/src/over.rs 1200
  commit base-file
  head_branch
  write crates/a/src/other.rs 10
  commit feature-1
  git switch -q main
  "$@"
  commit main-changes
  git switch -q feature
}
main_changes_after_branch git rm -q crates/a/src/over.rs
expect "a branch that leaves a file main deleted after the branch point passes" 0
main_changes_after_branch git mv crates/a/src/over.rs crates/a/src/moved.rs
expect "a branch that leaves a file main renamed after the branch point passes" 0

# A branch that merges main after main grew a file compares with the
# merged main.
merged_main() {
  main_grows_after_branch write crates/a/src/other.rs 10
  git merge -q --no-edit main
  write crates/a/src/over.rs "$1"
  commit change
}
merged_main 1250
expect "a branch that merged main and shrinks a 1300-line file to 1250 passes" 0
merged_main 1301
expect "a branch that merged main and grows a 1300-line file to 1301 fails" 1 '"crates/a/src/over.rs": 1300 -> 1301 lines'

# A merge queue's commit merges the branch into main's tip, and the script
# takes main's commit as merge_group.base_sha gives it.
merge_group() {
  new_repo
  write crates/a/src/big.rs 400
  commit base-file
  head_branch
  write crates/a/src/big.rs "$1"
  commit change
  git switch -q main
  write crates/a/src/other.rs 10
  commit main-moves
  base="$(git rev-parse main)"
  git switch -q -c gh-readonly-queue/main/pr-1
  git merge -q --no-ff --no-edit feature
}
merge_group 401
expect "a merge queue commit that grows a file to 401 lines fails against its base commit" 1 '"crates/a/src/big.rs": 400 -> 401 lines'
merge_group 399
expect "a merge queue commit that keeps a file under the limit passes against its base commit" 0

# Run from a subdirectory, the script still checks the whole repository.
for count in 2000 400; do
  new_repo
  head_branch
  write crates/a/src/new.rs "$count"
  commit add
  run_from=crates/a
  if [ "$count" -gt 400 ]; then
    expect "a new file of $count lines fails when the script runs from crates/a" 1 '"crates/a/src/new.rs": 0 -> 2000 lines'
  else
    expect "a new file of $count lines passes when the script runs from crates/a" 0
  fi
done

# When git cannot read a tree of the head, the script exits 2 in place of
# reporting a pass; with the tree in place it passes.
new_repo
head_branch
write crates/a/src/new.rs 10
commit add
tree="$(git rev-parse HEAD:crates)"
rm -f ".git/objects/${tree:0:2}/${tree:2}"
expect "a head whose crates tree is missing exits 2" 2 "git diff failed"
new_file crates/a/src/new.rs 10 "a head whose crates tree is present passes" 0

# A shallow clone whose base and head share no fetched commit exits 2 and
# says to fetch full history; with full history it passes.
new_repo
origin="$repo"
write crates/a/src/one.rs 10
commit main-1
head_branch
write crates/a/src/two.rs 10
commit head-1
git switch -q main
write crates/a/src/three.rs 10
commit main-2
for depth in 1 full; do
  case_number=$((case_number + 1))
  repo="$scratch/case-$case_number"
  if [ "$depth" = full ]; then
    git clone -q --no-single-branch "file://$origin" "$repo"
  else
    git clone -q --depth 1 --no-single-branch "file://$origin" "$repo"
  fi
  cd "$repo"
  git switch -q feature
  git branch -q main origin/main 2>/dev/null || true
  if [ "$depth" = full ]; then
    expect "the same repository with full history passes" 0
  else
    expect "a shallow clone exits 2 and says the checkout is shallow" 2 "this checkout is shallow"
  fi
done

# On main, the workflow gives the script HEAD^1, so each merged commit is
# compared with its first parent, which is also the merge base.
new_repo
write crates/a/src/big.rs 399
commit base-file
write crates/a/src/big.rs 401
commit squash
base='HEAD^1'
expect "a squash commit on main that takes a file from 399 to 401 lines fails against HEAD^1" 1 '"crates/a/src/big.rs": 399 -> 401 lines'
new_repo
write crates/a/src/big.rs 399
commit base-file
write crates/a/src/big.rs 400
commit squash
base='HEAD^1'
expect "a squash commit on main that takes a file from 399 to 400 lines passes against HEAD^1" 0

new_repo
write crates/a/src/over.rs 900
commit base-file
write crates/a/src/over.rs 850
commit shrink
base='HEAD^1'
expect "a commit on main that shrinks a 900-line file passes against HEAD^1" 0
new_repo
write crates/a/src/over.rs 900
commit base-file
sed -i.bak 's/line 5$/line five/' crates/a/src/over.rs && rm crates/a/src/over.rs.bak
commit edit
base='HEAD^1'
expect "a commit on main that edits a 900-line file and keeps its length passes against HEAD^1" 0

# merge_commit <count> merges, with a merge commit, a branch that takes a
# 450-line file to <count> lines into a main that added a 500-line file
# meanwhile. That file is in the first parent, so a script that compared
# with the second parent or with the branch point would name it.
merge_commit() {
  new_repo
  write crates/a/src/over.rs 450
  commit base-file
  head_branch
  write crates/a/src/over.rs "$1"
  commit change
  git switch -q main
  write crates/a/src/other.rs 500
  commit main-moves
  git merge -q --no-ff --no-edit feature
  base='HEAD^1'
}
merge_commit 500
expect "a merge commit on main whose branch grows a 450-line file to 500 fails against its first parent" 1 '"crates/a/src/over.rs": 450 -> 500 lines'
if grep -qF 'other.rs' <<<"$output"; then
  fail "the merge commit's failure names only the branch's file" "it names other.rs"
else
  echo "ok   the merge commit's failure names only the branch's file"
fi
merge_commit 420
expect "a merge commit on main whose branch shrinks a 450-line file to 420 passes against its first parent" 0

new_repo
base='HEAD^1'
expect "a root commit has no HEAD^1 and exits 2" 2 '"HEAD^1" names no commit'

# A base that names no commit exits 2.
new_repo
head_branch
base=no-such-ref
expect "a base that names no commit exits 2" 2 "names no commit"

# No base exits 2 with the usage.
new_repo
got=0
output="$("$script" 2>&1)" || got=$?
if [ "$got" -eq 2 ] && grep -qF "usage:" <<<"$output"; then
  echo "ok   no base exits 2 with the usage"
else
  fail "no base exits 2 with the usage" "exit $got"
fi
cd "$scratch"

# The judge step of file-size.yml runs the script on pull_request and
# merge_group with their base commit, and on push, schedule and
# workflow_dispatch of refs/heads/main with HEAD^1. The step's shell runs
# here with a stand-in script that prints "judged" and its base.
workflow="$(dirname "$script")/../.github/workflows/file-size.yml"
judge_step="$scratch/judge.sh"
awk '
  /- name: judge$/ { found = 1; next }
  found && /^ *run: \|$/ { match($0, /^ */); indent = RLENGTH; inside = 1; next }
  inside && /^ *$/ { print ""; next }
  inside { match($0, /^ */); if (RLENGTH <= indent) exit; print substr($0, indent + 3) }
' "$workflow" >"$judge_step"
mkdir -p "$scratch/runner"
# shellcheck disable=SC2016 # $1 expands when the stand-in runs.
printf '#!/bin/sh\necho "judged $1"\n' >"$scratch/runner/file-size"
pr_base=0123456789abcdef0123456789abcdef01234567
# judge <name> <event> <ref> <base> <status> <text> runs the step as GitHub
# would for <event> on <ref>, with <base> as the expression gives it.
judge() {
  local name="$1" event="$2" ref="$3" base="$4" want="$5" text="$6" got=0
  output="$(GITHUB_EVENT_NAME="$event" GITHUB_REF="$ref" BASE="$base" RUNNER_TEMP="$scratch/runner" bash "$judge_step" 2>&1)" || got=$?
  if [ "$got" -ne "$want" ]; then
    fail "$name" "exit $got, expected $want"
  elif ! grep -qxF -- "$text" <<<"$output"; then
    fail "$name" "output lacks the line '$text'"
  else
    echo "ok   $name"
  fi
}
judge "the workflow judges a pull_request against its base" pull_request refs/pull/1/merge "$pr_base" 0 "judged $pr_base"
judge "the workflow judges a merge_group against its base" merge_group refs/heads/gh-readonly-queue/main/pr-1 "$pr_base" 0 "judged $pr_base"
judge "the workflow refuses a pull_request with no base" pull_request refs/pull/1/merge "" 1 "file-size: the pull_request event gave no base commit"
for event in push schedule workflow_dispatch; do
  judge "the workflow judges a $event of main against HEAD^1" "$event" refs/heads/main "" 0 "judged HEAD^1"
  judge "the workflow refuses a $event of another branch" "$event" refs/heads/feature "" 1 "file-size: a $event run is judged on refs/heads/main only"
done
judge "the workflow refuses a push of a tag" push refs/tags/main "" 1 "file-size: a push run is judged on refs/heads/main only"
judge "the workflow refuses pull_request_target on main with a base" pull_request_target refs/heads/main "$pr_base" 1 "file-size: the event pull_request_target is not pull_request, merge_group, push, schedule or workflow_dispatch"
judge "the workflow refuses pull_request_target on main with no base" pull_request_target refs/heads/main "" 1 "file-size: the event pull_request_target is not pull_request, merge_group, push, schedule or workflow_dispatch"
judge "the workflow refuses a release event on main" release refs/heads/main "" 1 "file-size: the event release is not pull_request, merge_group, push, schedule or workflow_dispatch"

if [ "$failures" -ne 0 ]; then
  echo "$failures case(s) failed"
  exit 1
fi
echo "every case passed"
