#!/bin/sh
# check calls each test function by name, which shellcheck cannot follow.
# shellcheck disable=SC2329
# Tests scripts/compliance-results.sh, which turns the results of CI's jobs
# into the results file of standards.toml's suite `gates`. Each test prints
# "ok" or "FAIL" with its name, and the script exits 1 when any test fails.
set -u
cd "$(dirname "$0")/.." || exit 2
out=$(mktemp)
err=$(mktemp)
trap 'rm -f "$out" "$err"' EXIT
failed=0
status=0

exits() { [ "$status" -eq "$1" ]; }
says() { grep -q -- "$1" "$err"; }
prints() { [ "$(cat "$out")" = "$1" ]; }
quiet() { [ ! -s "$out" ]; }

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

# results <argument>... runs the script, keeping its exit status in $status,
# its standard output in $out and its standard error in $err.
results() {
  sh scripts/compliance-results.sh "$@" >"$out" 2>"$err"
  status=$?
}

every_job_passes() {
  results shellcheck=success tests=success template=success
  exits 0 && prints '{
  "schema": "trew/results/v1",
  "rules": [
    {"id": "gates/shellcheck", "result": "pass"},
    {"id": "gates/tests", "result": "pass"},
    {"id": "gates/template", "result": "pass"}
  ]
}'
}

a_failed_job_fails_its_case() {
  results template=success tests=failure shellcheck=success
  exits 0 && prints '{
  "schema": "trew/results/v1",
  "rules": [
    {"id": "gates/shellcheck", "result": "pass"},
    {"id": "gates/tests", "result": "fail", "output": "the tests job failed; its log in this workflow run says why"},
    {"id": "gates/template", "result": "pass"}
  ]
}'
}

a_job_that_did_not_run_is_not_run() {
  results shellcheck=cancelled tests=skipped template=success
  exits 0 && prints '{
  "schema": "trew/results/v1",
  "rules": [
    {"id": "gates/shellcheck", "result": "not_run", "code": "standards::gates::cancelled", "message": "The shellcheck job was cancelled, so this run did not judge it."},
    {"id": "gates/tests", "result": "not_run", "code": "standards::gates::skipped", "message": "The tests job was skipped, so this run did not judge it."},
    {"id": "gates/template", "result": "pass"}
  ]
}'
}

an_unknown_job_is_refused() {
  results shellcheck=success tests=success template=success standards=success
  exits 2 && quiet && says "the job 'standards' is not a case of the suite gates; the cases are: shellcheck tests template"
}

two_jobs_in_one_argument_are_refused() {
  results "shellcheck tests=success" template=success
  exits 2 && quiet && says "the job 'shellcheck tests' is not a case of the suite gates"
}

an_unknown_result_is_refused() {
  results shellcheck=success tests=neutral template=success
  exits 2 && quiet && says "the job 'tests' has the result 'neutral'"
}

a_missing_job_is_refused() {
  results shellcheck=success tests=success
  exits 2 && quiet && says "the job 'template' has no result; give template=<result>"
}

a_job_given_twice_is_refused() {
  results shellcheck=success tests=success template=success tests=failure
  exits 2 && quiet && says "the job 'tests' is given twice"
}

an_argument_without_a_result_is_refused() {
  results shellcheck=success tests template=success
  exits 2 && quiet && says "the argument 'tests' is not <job>=<result>"
}

check "every job passes" every_job_passes
check "a failed job fails its case" a_failed_job_fails_its_case
check "a job that did not run is not_run" a_job_that_did_not_run_is_not_run
check "an unknown job is refused" an_unknown_job_is_refused
check "two jobs in one argument are refused" two_jobs_in_one_argument_are_refused
check "an unknown result is refused" an_unknown_result_is_refused
check "a missing job is refused" a_missing_job_is_refused
check "a job given twice is refused" a_job_given_twice_is_refused
check "an argument without a result is refused" an_argument_without_a_result_is_refused

exit "$failed"
