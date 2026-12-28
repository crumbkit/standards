#!/bin/sh
# check calls each test function by name, which shellcheck cannot follow.
# shellcheck disable=SC2329
# Tests how CI's `compliance` job gives each case of standards.toml's suite
# `gates` its job's result: standards.toml's `[[job]]` entries name the
# cases, and the job passes GitHub's `needs` to trew's compliance.yml,
# whose `trew results from-jobs` reads them. Each test prints "ok" or
# "FAIL" with its name, and the script exits 1 when any test fails.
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

each_gate_job_judges_its_case() {
  jobs
  [ "$(cat "$out")" = "shellcheck gates/shellcheck
tests gates/tests
template gates/template" ]
}

# The job passes GitHub's expression `${{ toJSON(needs) }}`, which the test
# reads as plain text.
# shellcheck disable=SC2016
compliance_reads_the_gate_jobs_from_every_run_on_main() {
  compliance
  has '    needs: [shellcheck, tests, template]' &&
    [ "$(sed -n '/^    if: >-$/,/^    [^ ]/p' "$out" | sed '$d')" = "    if: >-
      !cancelled()
      && github.event_name != 'pull_request'
      && github.event_name != 'merge_group'
      && github.ref == 'refs/heads/main'" ] &&
    has '      needs: ${{ toJSON(needs) }}' &&
    lacks 'results-artifact'
}

the_results_job_its_artifact_and_the_script_are_gone() {
  grep -nE -e 'compliance-results' -e '^  results:$' "$ci" >"$out"
  ls scripts/compliance-results.sh >>"$out" 2>/dev/null
  [ ! -s "$out" ]
}

check "standards.toml is trew/standards/v3" standards_toml_is_v3
check "each gate job judges its case" each_gate_job_judges_its_case
check "compliance reads the gate jobs from every run on main" compliance_reads_the_gate_jobs_from_every_run_on_main
check "the results job, its artifact and the script are gone" the_results_job_its_artifact_and_the_script_are_gone

exit "$failed"
