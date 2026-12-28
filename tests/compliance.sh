#!/bin/sh
# check calls each test function by name, which shellcheck cannot follow.
# shellcheck disable=SC2329
# Tests how CI's `standards` and `compliance` jobs give each case of
# standards.toml's suite `gates`, and REPO-12, its job's result:
# standards.toml's `[[job]]` entries name the cases and the rule, and each
# job passes GitHub's `needs` to trew's compliance.yml, whose `trew results
# from-jobs` reads them. Each
# test prints "ok" or "FAIL" with its name, and the script exits 1 when any
# test fails.
set -u
cd "$(dirname "$0")/.." || exit 2
ci=.github/workflows/ci.yml
out=$(mktemp)
trap 'rm -f "$out"' EXIT
failed=0

# check <name> <test function> runs the function and reports the test.
check() {
  if "$2"; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    echo "  read:"
    sed 's/^/    /' "$out"
    failed=1
  fi
}

# jobs writes one "<name> <id>..." line for each `[[job]]` of
# standards.toml to $out, in file order. It reads the subset of TOML that
# the entries use: a `[[job]]` header, then single-line name and judges keys.
jobs() {
  awk '
    /^\[\[/ { job = ($0 == "[[job]]") }
    job && /^name = / { name = $3; gsub(/"/, "", name) }
    job && /^judges = / {
      line = $0
      sub(/^judges = \[/, "", line)
      sub(/\]$/, "", line)
      gsub(/[",]/, "", line)
      print name " " line
    }
  ' standards.toml >"$out"
}

# compliance writes the lines of ci.yml's job `compliance` to $out, from its
# key up to the next job or the comment above it.
compliance() {
  awk '
    $0 == "  compliance:" { inside = 1; print; next }
    inside && /^  [^ ]/ { exit }
    inside { print }
  ' "$ci" >"$out"
}

has() { grep -qxF -- "$1" "$out"; }
lacks() { ! grep -qF -- "$1" "$out"; }

standards_toml_is_v3() {
  grep -x 'schema = .*' standards.toml >"$out"
  has 'schema = "trew/standards/v3"'
}

each_job_judges_its_case_or_rule() {
  jobs
  [ "$(cat "$out")" = "shellcheck gates/shellcheck
tests gates/tests
template gates/template
file-size repo-standards/REPO-12" ]
}

# The job passes GitHub's expression `${{ toJSON(needs) }}`, which the test
# reads as plain text.
# shellcheck disable=SC2016
compliance_reads_its_jobs_from_every_run_on_main() {
  compliance
  has '    needs: [shellcheck, tests, template, file-size]' &&
    [ "$(sed -n '/^    if: >-$/,/^    [^ ]/p' "$out" | sed '$d')" = "    if: >-
      !cancelled()
      && github.event_name != 'pull_request'
      && github.event_name != 'merge_group'
      && github.ref == 'refs/heads/main'" ] &&
    has '      needs: ${{ toJSON(needs) }}' &&
    lacks 'results-artifact'
}

# standards writes the lines of ci.yml's job `standards` to $out, as
# compliance does for its job.
standards() {
  awk '
    $0 == "  standards:" { inside = 1; print; next }
    inside && /^  [^ ]/ { exit }
    inside { print }
  ' "$ci" >"$out"
}

# The required check `standards / compliance` waits for the jobs that
# `compliance` waits for, file-size included, and runs on each pull request
# unless the run is cancelled, so a failed, cancelled or skipped file-size
# job gives REPO-12 a fail or not_run and `trew report --gate` fails.
# shellcheck disable=SC2016
standards_gates_each_pull_request_on_its_jobs() {
  standards
  has '    needs: [shellcheck, tests, template, file-size]' &&
    [ "$(sed -n '/^    if: >-$/,/^    [^ ]/p' "$out" | sed '$d')" = "    if: >-
      !cancelled()
      && github.event_name == 'pull_request'" ] &&
    has '      needs: ${{ toJSON(needs) }}' &&
    has '      gate: true'
}

# file_size writes the lines of ci.yml's job `file-size` to $out, as
# compliance does for its job.
file_size() {
  awk '
    $0 == "  file-size:" { inside = 1; print; next }
    inside && /^  [^ ]/ { exit }
    inside { print }
  ' "$ci" >"$out"
}

# The job runs on pull requests, in the merge queue and in every run on
# main, and calls file-size.yml at the commit that the index names, so the
# two move together.
file_size_runs_on_main_at_the_index_commit() {
  file_size
  index=$(sed -n 's/^commit = "\([0-9a-f]\{40\}\)"$/\1/p' standards/repo-standards.toml)
  [ -n "$index" ] &&
    has "    if: github.event_name == 'pull_request' || github.event_name == 'merge_group' || github.ref == 'refs/heads/main'" &&
    has "    uses: crumbkit/standards/.github/workflows/file-size.yml@$index"
}

the_results_job_its_artifact_and_the_script_are_gone() {
  grep -nE -e 'compliance-results' -e '^  results:$' "$ci" >"$out"
  ls scripts/compliance-results.sh >>"$out" 2>/dev/null
  [ ! -s "$out" ]
}

check "standards.toml is trew/standards/v3" standards_toml_is_v3
check "each job judges its case or rule" each_job_judges_its_case_or_rule
check "compliance reads its jobs from every run on main" compliance_reads_its_jobs_from_every_run_on_main
check "standards gates each pull request on its jobs" standards_gates_each_pull_request_on_its_jobs
check "file-size runs on main at the index's commit" file_size_runs_on_main_at_the_index_commit
check "the results job, its artifact and the script are gone" the_results_job_its_artifact_and_the_script_are_gone

exit "$failed"
