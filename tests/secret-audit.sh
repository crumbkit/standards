#!/bin/sh
# check calls each test function by name, which shellcheck cannot follow.
# shellcheck disable=SC2329
# Tests bin/secret-audit against a stand-in gh, an executable first on PATH
# that serves GitHub API answers from files under $api and logs each call's
# arguments. No test reaches GitHub. Every value below is invented. Each test
# prints "ok" or "FAIL" with its name, and the script exits 1 when any test
# fails. The stand-in applies each --jq filter with jq, so jq must be
# installed.
set -u
cd "$(dirname "$0")/.." || exit 2
root=$PWD
script=$root/bin/secret-audit
if ! command -v jq >/dev/null 2>&1; then
  echo "FAIL the tests need jq, which the stand-in gh uses for --jq"
  exit 1
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
api=$work/api
out=$work/out
err=$work/err
log=$work/log
snap=$work/snap
mkdir "$work/bin" "$work/ghconfig"
failed=0
status=0
canary=CANARY-VALUE-7f3a9e

# The stand-in gh. It refuses every flag that makes `gh api` send anything
# but GET, logging WRITE, and copies the script's temporary folder to $snap
# on each call, so a test can read every file the script wrote.
cat >"$work/bin/gh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"$STUB_LOG"
mkdir -p "$STUB_SNAP" && cp -R "$TMPDIR/." "$STUB_SNAP/" 2>/dev/null
[ "${1:-}" = api ] || { echo "stub: not an api call" >&2; exit 97; }
shift
paginate=0 raw=0 jq=. path=
while [ $# -gt 0 ]; do
  case $1 in
    --paginate) paginate=1 ;;
    --jq) jq=$2; shift ;;
    -H) [ "$2" = "Accept: application/vnd.github.raw+json" ] && raw=1; shift ;;
    -X | --method | -f | -F | --field | --raw-field | --input)
      echo WRITE >>"$STUB_LOG"; exit 98 ;;
    -*) echo "stub: unknown flag $1" >&2; exit 97 ;;
    *) path=$1 ;;
  esac
  shift
done
file=$STUB_API/${path%%\?*}
if [ -f "$file.status" ]; then
  echo "gh: Refused $STUB_CANARY (HTTP $(cat "$file.status"))" >&2
  exit 1
fi
if [ "$raw" = 1 ]; then
  [ -f "$file" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
  cat "$file"
  exit 0
fi
[ -f "$file.json" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
jq -r "$jq" "$file.json" || exit 1
if [ "$paginate" = 1 ] && [ -f "$file.2.json" ]; then
  jq -r "$jq" "$file.2.json" || exit 1
fi
EOF
chmod +x "$work/bin/gh"

# put <path> <text> writes a file of the stand-in's API.
put() {
  mkdir -p "$(dirname "$api/$1")"
  printf '%s\n' "$2" >"$api/$1"
}
none='{"total_count":0,"secrets":[]}'

# setup writes the passing organisation: acme, whose unarchived repositories
# are widgets, tools and docs. widgets holds the full record of the
# organisation secret DEPLOY_TOKEN, which only widgets can see, and tools
# points to it. tools holds the full record of ENV_KEY, set in its
# environment "prod one". docs has no secrets.toml and no secret. Each test
# changes one thing, so this organisation is the twin of every finding.
setup() {
  rm -rf "$api" "$snap" "$work/tmp" "$log"
  mkdir -p "$api" "$work/tmp"
  : >"$log"
  today=2026-12-25
  put orgs/acme/repos.json '[
 {"name":"widgets","archived":false,"visibility":"public"},
 {"name":"tools","archived":false,"visibility":"private"},
 {"name":"docs","archived":false,"visibility":"public"},
 {"name":"old","archived":true,"visibility":"public"}]'
  put orgs/acme/actions/secrets.json '{"total_count":1,"secrets":[
 {"name":"DEPLOY_TOKEN","created_at":"1999-09-09T00:00:00Z",
  "updated_at":"2026-06-01T10:00:00Z","visibility":"selected",
  "value":"'"$canary"'"}]}'
  put orgs/acme/actions/secrets/DEPLOY_TOKEN/repositories.json \
    '{"total_count":1,"repositories":[{"name":"widgets","full_name":"acme/widgets"}]}'
  put orgs/acme/dependabot/secrets.json "$none"
  for r in widgets tools docs; do
    put "repos/acme/$r/actions/secrets.json" "$none"
    put "repos/acme/$r/dependabot/secrets.json" "$none"
    put "repos/acme/$r/environments.json" '{"total_count":0,"environments":[]}'
  done
  put repos/acme/tools/environments.json \
    '{"total_count":1,"environments":[{"name":"prod one","id":7}]}'
  put "repos/acme/tools/environments/prod%20one/secrets.json" '{"total_count":1,"secrets":[
 {"name":"ENV_KEY","created_at":"1999-09-09T00:00:00Z",
  "updated_at":"2026-10-01T08:00:00Z","value":"'"$canary"'"}]}'
  put repos/acme/widgets/contents/secrets.toml '# Secrets of widgets.
schema = "trew/secrets/v1"

[[secret]]
name = "DEPLOY_TOKEN"
reason = "The deploy job pushes with it. Without it nothing deploys."

[secret.scope]
access = "Push to acme/widgets."
stores = ["github/acme/actions"]   # the organisation copy
visible_to = ["widgets"]
read_by = [".github/workflows/deploy.yml"]

[secret.lifecycle]
owner = "organisation owner"
source = "The deploy service settings page"
expires = "never"
rotate_days = 365
rotate = "scripts/rotate-deploy-token"
revoke = "Delete the token on the settings page."
remove_when = "Nothing deploys."'
  put repos/acme/tools/contents/secrets.toml 'schema = "trew/secrets/v1"

[[secret]]
name = "DEPLOY_TOKEN"
read_by = [".github/workflows/deploy.yml"]
record = "acme/widgets"

[[secret]]
name = "ENV_KEY"
reason = "The prod job signs with it."

[secret.scope]
access = "Sign builds of tools."
stores = ["github/acme/tools/env/prod one"]
visible_to = ["tools"]
read_by = [".github/workflows/prod.yml"]

[secret.lifecycle]
owner = "organisation owner"
source = "The signing service"
expires = "2027-02-01"
rotate_days = 90
rotate = "scripts/rotate-env-key"
person_step = "Approve the new key: the service has no API for it."
revoke = "Revoke the key at the signing service."
remove_when = "Nothing is signed."'
}

# edit <path> <sed script> changes a file of the stand-in's API in place.
edit() {
  sed "$2" "$api/$1" >"$work/edit" && mv "$work/edit" "$api/$1"
}

# run [<argument>...] runs the script against organisation acme, unless the
# arguments name another, with the stand-in first on PATH, no gh sign-in,
# and today's date from $today. It keeps the exit status in $status.
run() {
  [ $# -eq 0 ] && set -- acme
  (
    unset GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN GITHUB_ENTERPRISE_TOKEN
    PATH=$work/bin:$PATH GH_CONFIG_DIR=$work/ghconfig TMPDIR=$work/tmp \
      STUB_API=$api STUB_LOG=$log STUB_SNAP=$snap STUB_CANARY=$canary \
      SECRET_AUDIT_TODAY=$today \
      sh "$script" "$@" >"$out" 2>"$err"
  )
  status=$?
}

exits() { [ "$status" -eq "$1" ]; }
says() { grep -q -- "$1" "$err"; }
prints() { grep -q -- "$1" "$out"; }
logged() { grep -q -- "$1" "$log"; }

check() {
  setup
  if "$2"; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    echo "  exit $status; stdout:"
    sed 's/^/    /' "$out"
    echo "  stderr:"
    sed 's/^/    /' "$err"
    echo "  gh calls:"
    sed 's/^/    /' "$log"
    failed=1
  fi
}

passing_organisation_exits_0() {
  run
  exits 0 && [ ! -s "$out" ]
}
check "an organisation whose secrets all match their records exits 0 and prints no finding" \
  passing_organisation_exits_0

unrecorded_repository_secret_is_a_finding() {
  put repos/acme/widgets/actions/secrets.json '{"total_count":1,"secrets":[
 {"name":"STRAY_KEY","updated_at":"2026-11-02T00:00:00Z"}]}'
  run
  exits 1 && prints "^unrecorded: github/acme/widgets/actions STRAY_KEY, last set 2026-11-02"
}
check "a set secret that no record lists exits 1 naming its place, name and date" \
  unrecorded_repository_secret_is_a_finding

record_with_no_set_secret_is_a_finding() {
  put orgs/acme/actions/secrets.json "$none"
  run
  exits 1 && prints "^not set: acme/widgets records DEPLOY_TOKEN in github/acme/actions"
}
check "a full record whose secret is not set where it says exits 1" \
  record_with_no_set_secret_is_a_finding

wider_selected_visibility_is_a_finding() {
  put orgs/acme/actions/secrets/DEPLOY_TOKEN/repositories.json \
    '{"repositories":[{"name":"widgets"},{"name":"tools"}]}'
  run
  exits 1 && prints "^wider: github/acme/actions DEPLOY_TOKEN is visible to tools"
}
check "an organisation secret visible to a repository its record leaves out exits 1" \
  wider_selected_visibility_is_a_finding

visibility_all_counts_every_unarchived_repository() {
  edit orgs/acme/actions/secrets.json 's/"selected"/"all"/'
  run
  exits 1 && prints "is visible to tools, docs," && ! prints "old" &&
    ! logged "DEPLOY_TOKEN/repositories"
}
check "visibility all counts every unarchived repository and reads no repository list" \
  visibility_all_counts_every_unarchived_repository

visibility_private_counts_private_repositories() {
  edit orgs/acme/actions/secrets.json 's/"selected"/"private"/'
  run
  exits 1 && prints "is visible to tools," && ! prints "docs"
}
check "visibility private counts the private repositories" \
  visibility_private_counts_private_repositories

repository_copy_hiding_the_organisation_is_a_finding() {
  put repos/acme/widgets/actions/secrets.json '{"total_count":1,"secrets":[
 {"name":"DEPLOY_TOKEN","updated_at":"2026-11-02T00:00:00Z"}]}'
  run
  exits 1 && prints "^hides: github/acme/widgets/actions DEPLOY_TOKEN hides github/acme/actions DEPLOY_TOKEN"
}
check "a repository copy of an organisation secret the repository can see exits 1" \
  repository_copy_hiding_the_organisation_is_a_finding

copy_in_a_repository_that_cannot_see_it_hides_nothing() {
  put repos/acme/docs/actions/secrets.json '{"total_count":1,"secrets":[
 {"name":"DEPLOY_TOKEN","updated_at":"2026-11-02T00:00:00Z"}]}'
  run
  exits 1 && ! prints "^hides:" && prints "^unrecorded: github/acme/docs/actions DEPLOY_TOKEN"
}
check "a repository copy in a repository the organisation secret is not visible to hides nothing" \
  copy_in_a_repository_that_cannot_see_it_hides_nothing

rotation_overdue_is_a_finding() {
  today=2027-01-05
  run
  exits 1 &&
    prints "^rotation due: github/acme/tools/env/prod one ENV_KEY, last set 2026-10-01, 96 days ago; acme/tools sets rotate_days = 90" &&
    ! prints "DEPLOY_TOKEN"
}
check "a secret last set more than rotate_days ago exits 1 naming the days" \
  rotation_overdue_is_a_finding

expiry_within_21_days_is_a_finding() {
  edit repos/acme/tools/contents/secrets.toml 's/2027-02-01/2027-01-15/'
  run
  exits 1 && prints "^expires: acme/tools ENV_KEY expires 2027-01-15, in 21 days"
}
check "a record that expires within 21 days exits 1" expiry_within_21_days_is_a_finding

expiry_in_22_days_is_no_finding() {
  edit repos/acme/tools/contents/secrets.toml 's/2027-02-01/2027-01-16/'
  run
  exits 0
}
check "a record that expires in 22 days is no finding" expiry_in_22_days_is_no_finding

expired_record_is_a_finding() {
  edit repos/acme/tools/contents/secrets.toml 's/2027-02-01/2026-12-01/'
  run
  exits 1 && prints "^expired: acme/tools ENV_KEY expired 2026-12-01"
}
check "a record whose expiry date has passed exits 1" expired_record_is_a_finding

pointer_to_a_repository_without_the_record_is_a_finding() {
  edit repos/acme/tools/contents/secrets.toml 's#"acme/widgets"#"acme/docs"#'
  run
  exits 1 && prints "^pointer: acme/tools DEPLOY_TOKEN points to acme/docs, which holds no full record of it"
}
check "a pointer whose target holds no full record of the name exits 1" \
  pointer_to_a_repository_without_the_record_is_a_finding

pointer_to_itself_is_a_finding() {
  edit repos/acme/tools/contents/secrets.toml 's#"acme/widgets"#"acme/tools"#'
  run
  exits 1 && prints "^pointer: acme/tools DEPLOY_TOKEN points to acme/tools"
}
check "a pointer to its own repository exits 1" pointer_to_itself_is_a_finding

pointer_outside_the_organisation_cannot_be_read() {
  edit repos/acme/tools/contents/secrets.toml 's#"acme/widgets"#"other/widgets"#'
  run
  exits 2 && says "other/widgets"
}
check "a pointer to a repository outside the organisation exits 2" \
  pointer_outside_the_organisation_cannot_be_read

refused_organisation_list_exits_2_naming_the_call() {
  echo 403 >"$api/orgs/acme/actions/secrets.status"
  run
  exits 2 && says "could not read orgs/acme/actions/secrets: HTTP 403"
}
check "a refused call on the organisation's secret list exits 2 naming the call" \
  refused_organisation_list_exits_2_naming_the_call

refusal_wins_over_findings() {
  echo 403 >"$api/repos/acme/docs/dependabot/secrets.status"
  put repos/acme/widgets/actions/secrets.json '{"total_count":1,"secrets":[
 {"name":"STRAY_KEY","updated_at":"2026-11-02T00:00:00Z"}]}'
  run
  exits 2 && prints "^unrecorded: github/acme/widgets/actions STRAY_KEY" &&
    says "repos/acme/docs/dependabot/secrets"
}
check "a refused call exits 2 even with findings, and the findings still print" \
  refusal_wins_over_findings

second_page_is_read() {
  put orgs/acme/actions/secrets.2.json '{"total_count":2,"secrets":[
 {"name":"PAGE_TWO_KEY","updated_at":"2026-11-03T00:00:00Z","visibility":"private"}]}'
  run
  exits 1 && prints "^unrecorded: github/acme/actions PAGE_TWO_KEY"
}
check "a secret on the second page of a list is read" second_page_is_read

missing_record_file_is_no_file() {
  run
  exits 0 && logged "repos/acme/docs/contents/secrets.toml"
}
check "a repository whose secrets.toml is not found has no records and is no failure" \
  missing_record_file_is_no_file

unreadable_record_file_exits_2() {
  mkdir -p "$api/repos/acme/docs/contents"
  echo 500 >"$api/repos/acme/docs/contents/secrets.toml.status"
  run
  exits 2 && says "could not read repos/acme/docs/contents/secrets.toml: HTTP 500"
}
check "a secrets.toml that answers with an error other than 404 exits 2" \
  unreadable_record_file_exits_2

unknown_record_line_exits_2() {
  edit repos/acme/tools/contents/secrets.toml '/^rotate_days = 90$/a\
value = "x"
'
  run
  exits 2 && says "acme/tools:23: cannot read this line"
}
check "a record line the reader does not know exits 2 naming the file and line" \
  unknown_record_line_exits_2

multi_line_array_exits_2() {
  edit repos/acme/tools/contents/secrets.toml 's/^visible_to = \["tools"\]$/visible_to = [\
  "tools",\
]/'
  run
  exits 2 && says "acme/tools:15: cannot read this line"
}
check "an array over several lines exits 2, never a pass" multi_line_array_exits_2

record_lacking_a_key_exits_2() {
  edit repos/acme/tools/contents/secrets.toml '/^revoke = /d'
  run
  exits 2 && says "acme/tools:8: the record of ENV_KEY lacks revoke"
}
check "a full record that lacks a key exits 2 naming the key" record_lacking_a_key_exits_2

bad_record_name_exits_2() {
  edit repos/acme/tools/contents/secrets.toml 's/^name = "ENV_KEY"$/name = "ENV KEY"/'
  run
  exits 2 && says "acme/tools:8"
}
check "a record whose name is not a secret name exits 2" bad_record_name_exits_2

record_file_argument_is_read() {
  put repos/acme/widgets/actions/secrets.json '{"total_count":1,"secrets":[
 {"name":"LOCAL_KEY","updated_at":"2026-11-02T00:00:00Z"}]}'
  cat >"$work/local.toml" <<'EOF'
schema = "trew/secrets/v1"

[[secret]]
name = "LOCAL_KEY"
reason = "A job reads it."

[secret.scope]
access = "none"
stores = ["github/acme/widgets/actions"]
visible_to = ["widgets"]
read_by = []

[secret.lifecycle]
owner = "organisation owner"
source = "Made up"
expires = "never"
revoke = "Delete it."
remove_when = "Nothing reads it."
EOF
  run acme "$work/local.toml"
  exits 0
}
check "a record file given as an argument counts as a record" record_file_argument_is_read

unreadable_record_file_argument_makes_no_call() {
  run acme "$work/missing.toml"
  exits 2 && says "missing.toml" && [ ! -s "$log" ]
}
check "a record file argument that cannot be read exits 2 before any call" \
  unreadable_record_file_argument_makes_no_call

bad_organisation_makes_no_call() {
  run "ac/me" && exits 2 && [ ! -s "$log" ] &&
    run "-acme" && exits 2 && [ ! -s "$log" ] &&
    run "acme?x=1" && exits 2 && [ ! -s "$log" ]
}
check "an organisation name outside [A-Za-z0-9-] makes no call and exits 2" \
  bad_organisation_makes_no_call

only_get_is_sent() {
  put repos/acme/widgets/actions/secrets.json '{"total_count":1,"secrets":[
 {"name":"STRAY_KEY","updated_at":"2026-11-02T00:00:00Z"}]}'
  run
  [ -s "$log" ] && ! logged WRITE && ! grep -v '^api ' "$log" | grep -q . &&
    ! grep -Eq -- '(^| )(-X|--method|-f|-F|--field|--raw-field|--input)( |$)' "$log"
}
check "every gh call is a GET: no writing flag reaches gh" only_get_is_sent

every_list_is_paginated() {
  run
  [ -s "$log" ] && ! grep -v -e '--paginate' -e 'contents/secrets.toml' "$log" | grep -q .
}
check "every list call passes --paginate" every_list_is_paginated

archived_repository_is_not_read() {
  run
  exits 0 && logged "orgs/acme/repos?type=all" && ! logged "repos/acme/old/"
}
check "the audit lists every type of repository and reads no archived one" \
  archived_repository_is_not_read

environment_name_is_percent_encoded() {
  run
  logged "repos/acme/tools/environments/prod%20one/secrets"
}
check "an environment's name is percent-encoded in its URL" \
  environment_name_is_percent_encoded

control_characters_print_as_escapes() {
  put repos/acme/widgets/actions/secrets.json '{"total_count":1,"secrets":[
 {"name":"BAD\u001bNAME","updated_at":"2026-11-02T00:00:00Z"}]}'
  run
  exits 1 && prints 'BAD\\u001bNAME' && ! grep -q "$(printf '\033')" "$out"
}
check "a control character from GitHub prints as an escape" \
  control_characters_print_as_escapes

no_value_reaches_any_output() {
  echo 403 >"$api/repos/acme/docs/dependabot/secrets.status"
  put repos/acme/widgets/actions/secrets.json '{"total_count":1,"secrets":[
 {"name":"STRAY_KEY","created_at":"1999-09-09T00:00:00Z","updated_at":"2026-11-02T00:00:00Z","value":"'"$canary"'"}]}'
  run
  exits 2 && [ -s "$out" ] && [ -d "$snap" ] &&
    ! grep -q "$canary" "$out" && ! grep -q "$canary" "$err" &&
    ! grep -rq "$canary" "$snap" &&
    [ -z "$(ls -A "$work/tmp")" ]
}
check "a value GitHub or gh gives never reaches stdout, stderr or a file the script writes" \
  no_value_reaches_any_output

output_holds_only_names_places_and_dates() {
  put repos/acme/widgets/actions/secrets.json '{"total_count":1,"secrets":[
 {"name":"STRAY_KEY","created_at":"1999-09-09T00:00:00Z","updated_at":"2026-11-02T00:00:00Z","value":"'"$canary"'"}]}'
  put orgs/acme/actions/secrets/DEPLOY_TOKEN/repositories.json \
    '{"repositories":[{"name":"widgets","full_name":"acme/widgets","html_url":"https://example.invalid/acme/widgets"}]}'
  today=2027-01-20
  run
  exits 1 && ! grep -q -e 1999-09-09 -e https -e '"' -e "$canary" "$out" &&
    ! grep -Ev '^(unrecorded|not set|wider|hides|rotation due|expires|expired|pointer): ' "$out" | grep -q .
}
check "a full run's findings hold no field but names, places and dates" \
  output_holds_only_names_places_and_dates

exit "$failed"
