#!/bin/sh
# check calls each test function by name, which shellcheck cannot follow.
# shellcheck disable=SC2329
# Tests the standard repo-standards that this repository holds in
# profiles/: its rules and their groups, its word limits, its Dependabot
# checks and template, and its secrets checks. Each test
# prints "ok" or "FAIL" with its name, and the script exits 1 when any test
# fails.
set -u
cd "$(dirname "$0")/.." || exit 2
fixtures=tests/fixtures
out=$(mktemp)
err=$(mktemp)
trap 'rm -f "$out" "$err"' EXIT
failed=0
status=0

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

# limit <standard-dir> <expected> checks that every [[limit]] of
# <standard-dir>/profiles/limits.toml names a rule ID of the standard's
# profiles, and that the limits, one "<rule> <files> <max_words>" line each
# in file order, are <expected>. It keeps its exit status in $status, the
# rule IDs in $out and its message in $err. The reader takes the subset of
# TOML that limits.toml uses: comments, blank lines, [[limit]] headers and
# single-line rule, files and max_words keys.
limit() {
  sh bin/rule-groups "$1" >"$out" 2>"$err" || { status=2; return; }
  # The expected limits reach awk through the environment, because an awk
  # assignment cannot hold a line break.
  EXPECTED_LIMITS=$2 awk '
    function close_limit() {
      if (!count) return
      if (!(rule in ids)) { printf "%s names the rule \"%s\", which the profiles lack\n", limits, rule; bad = 1 }
      found = found (found == "" ? "" : "\n") rule " " files " " words
      rule = ""; files = ""; words = ""
    }
    FILENAME != limits { ids[$1] = 1; next }
    /^[ \t]*(#.*)?$/ { next }
    /^\[\[limit\]\][ \t]*$/ { close_limit(); count++; next }
    count && /^rule = "[^"]*"[ \t]*$/ { rule = $0; sub(/^rule = "/, "", rule); sub(/".*$/, "", rule); next }
    count && /^files = "[^"]*"[ \t]*$/ { files = $0; sub(/^files = "/, "", files); sub(/".*$/, "", files); next }
    count && /^max_words = [0-9]+[ \t]*$/ { words = $3; next }
    { printf "%s:%d: cannot read this line\n", FILENAME, FNR; bad = 1 }
    END {
      close_limit()
      if (bad) exit 1
      if (found != ENVIRON["EXPECTED_LIMITS"]) { printf "%s holds the limits:\n%s\nnot:\n%s\n", limits, found, ENVIRON["EXPECTED_LIMITS"]; exit 1 }
    }
  ' limits="$1/profiles/limits.toml" "$out" "$1/profiles/limits.toml" >"$err"
  status=$?
}

# ecosystems <standard-dir> checks <standard-dir>/profiles/dependabot.toml:
# every [[dependabot]] names a rule of the standard's profiles and one of the
# checks ecosystems, version-updates and security-updates, each check once,
# and version-updates sets interval and cooldown_days; every [[ecosystem]]
# has a name no other entry has, a non-empty `files` and a `security` of
# true or false, and no key outside name, files, roots, unless and security.
# It prints "<name> <security>" for each ecosystem in $out, and keeps its
# exit status in $status and its message in $err. The reader takes the
# subset of TOML that dependabot.toml uses: comments, blank lines, the two
# table headers, and single-line strings, integers, booleans and arrays of
# strings.
ecosystems() {
  sh bin/rule-groups "$1" >"$out" 2>"$err" || { status=2; return; }
  cp "$out" "$out.ids"
  awk '
    function fail(message) { printf "%s\n", message; bad = 1 }
    function value(line) { sub(/^[a-z_-]+ = /, "", line); return line }
    function close_table() {
      if (table == "dependabot") {
        if (!(rule in ids)) fail(file ": the dependabot check at line " start " names the rule \"" rule "\", which the profiles lack")
        if (check != "ecosystems" && check != "version-updates" && check != "security-updates") fail(file ": the dependabot check at line " start " has check \"" check "\", not ecosystems, version-updates or security-updates")
        if (check in checks) fail(file ": the check " check " is named twice")
        checks[check] = 1
        if (check == "version-updates" && (interval == "" || cooldown == "")) fail(file ": the version-updates check at line " start " lacks interval or cooldown_days")
      }
      if (table == "ecosystem") {
        if (name == "") fail(file ": the ecosystem at line " start " has no name")
        else if (name in names) fail(file ": the ecosystem " name " is listed twice")
        if (files == "" || files == "[]") fail(file ": the ecosystem " name " at line " start " has no files")
        if (security != "true" && security != "false") fail(file ": the ecosystem " name " at line " start " has no security of true or false")
        names[name] = 1
        listed[++count] = name " " security
      }
      table = ""; rule = ""; check = ""; interval = ""; cooldown = ""
      name = ""; files = ""; security = ""
    }
    FILENAME != file { ids[$1] = 1; next }
    /^[ \t]*(#.*)?$/ { next }
    /^\[\[dependabot\]\][ \t]*$/ { close_table(); table = "dependabot"; start = FNR; next }
    /^\[\[ecosystem\]\][ \t]*$/ { close_table(); table = "ecosystem"; start = FNR; next }
    table == "dependabot" && /^rule = "[^"]*"$/ { rule = value($0); gsub(/"/, "", rule); next }
    table == "dependabot" && /^check = "[^"]*"$/ { check = value($0); gsub(/"/, "", check); next }
    table == "dependabot" && /^interval = "[a-z]+"$/ { interval = value($0); next }
    table == "dependabot" && /^cooldown_days = [0-9]+$/ { cooldown = value($0); next }
    table == "ecosystem" && /^name = "[a-z0-9-]+"$/ { name = value($0); gsub(/"/, "", name); next }
    table == "ecosystem" && /^files = \[("[^"]+"(, "[^"]+")*)?\]$/ { files = value($0); next }
    table == "ecosystem" && /^(roots|unless) = \["[^"]+"(, "[^"]+")*\]$/ { next }
    table == "ecosystem" && /^security = (true|false)$/ { security = value($0); next }
    { fail(FILENAME ":" FNR ": cannot read this line") }
    END {
      close_table()
      for (i = 1; i <= count; i++) print listed[i] > "/dev/stderr"
      exit bad
    }
  ' file="$1/profiles/dependabot.toml" "$out.ids" "$1/profiles/dependabot.toml" >"$err" 2>"$out"
  status=$?
  rm -f "$out.ids"
}

# template <standard-dir> checks <standard-dir>/templates/dependabot.yml
# against the ecosystem list that `ecosystems` printed to $out: every entry
# names a listed ecosystem, checks weekly, waits 7 days, has one group whose
# patterns are ["*"] and no applies-to, and has a group with applies-to:
# security-updates exactly when its ecosystem's security is true. It keeps
# its exit status in $status and its message in $err. The reader takes the
# shape of the template: two-space indents, one key per line, and a
# version group's patterns on one line.
template() {
  ecosystems "$1"
  [ "$status" -eq 0 ] || return
  awk '
    function fail(message) { printf "%s\n", message; bad = 1 }
    function close_group() {
      if (group == "") return
      if (star && security_group) secure++
      else if (star) plain++
      group = ""; star = 0; security_group = 0
    }
    function close_entry() {
      close_group()
      if (entry == "") return
      if (!(entry in security)) fail(file ": the entry " entry " names an ecosystem that dependabot.toml does not list")
      if (!weekly) fail(file ": the entry " entry " does not check weekly")
      if (!cooled) fail(file ": the entry " entry " has no cooldown of default-days: 7")
      if (plain != 1) fail(file ": the entry " entry " has " plain + 0 " version groups whose patterns are [\"*\"], not 1")
      if (security[entry] == "true" && secure != 1) fail(file ": the entry " entry " has " secure + 0 " security-updates groups, not 1")
      if (security[entry] == "false" && secure != 0) fail(file ": the entry " entry " has a security-updates group, and GitHub offers no security updates for " entry)
      entry = ""; weekly = 0; cooled = 0; plain = 0; secure = 0; entries++
    }
    FILENAME != file { security[$1] = $2; next }
    { sub(/[ \t]+#.*$/, "") }
    /^  - package-ecosystem: / { close_entry(); entry = $3; next }
    /^      interval: weekly$/ { weekly = 1; next }
    /^      default-days: 7$/ { cooled = 1; next }
    /^      [a-z][a-z-]*:$/ { close_group(); group = $1; next }
    /^        applies-to: security-updates$/ { security_group = 1; next }
    /^        applies-to: version-updates$/ { next }
    /^        patterns: \["\*"\]$/ { star = 1; next }
    END {
      close_entry()
      if (!entries) fail(file ": no entry names a package-ecosystem")
      exit bad
    }
  ' file="$1/templates/dependabot.yml" "$out" "$1/templates/dependabot.yml" >"$err"
  status=$?
}

# secrets <standard-dir> checks <standard-dir>/profiles/secrets.toml: every
# [[secrets]] names a rule of the standard's profiles and one of the checks
# records and rotation, each check once, and only a records check gives
# `exempt`. It prints "<rule> <check>" for each check in file order in $out,
# and keeps its exit status in $status and its message in $err. The reader
# takes the subset of TOML that secrets.toml uses: comments, blank lines,
# [[secrets]] headers, single-line rule and check strings, and a
# single-line exempt array of strings.
secrets() {
  sh bin/rule-groups "$1" >"$out" 2>"$err" || { status=2; return; }
  cp "$out" "$out.ids"
  awk '
    function fail(message) { printf "%s\n", message; bad = 1 }
    function close_table() {
      if (!open) return
      if (!(rule in ids)) fail(file ": the secrets check at line " start " names the rule \"" rule "\", which the profiles lack")
      if (check != "records" && check != "rotation") fail(file ": the secrets check at line " start " has check \"" check "\", not records or rotation")
      if (check in checks) fail(file ": the check " check " is named twice")
      if (exempt && check != "records") fail(file ": the " check " check at line " start " gives exempt, which only a records check takes")
      checks[check] = 1
      listed[++count] = rule " " check
      open = 0; rule = ""; check = ""; exempt = 0
    }
    FILENAME != file { ids[$1] = 1; next }
    /^[ \t]*(#.*)?$/ { next }
    /^\[\[secrets\]\][ \t]*$/ { close_table(); open = 1; start = FNR; next }
    open && /^rule = "[^"]*"$/ { rule = $0; sub(/^rule = "/, "", rule); sub(/"$/, "", rule); next }
    open && /^check = "[^"]*"$/ { check = $0; sub(/^check = "/, "", check); sub(/"$/, "", check); next }
    open && /^exempt = \[("[A-Za-z0-9_]+"(, "[A-Za-z0-9_]+")*)?\]$/ { exempt = 1; next }
    { fail(FILENAME ":" FNR ": cannot read this line") }
    END {
      close_table()
      if (!count && !bad) fail(file ": no [[secrets]] table")
      for (i = 1; i <= count; i++) print listed[i] > "/dev/stderr"
      exit bad
    }
  ' file="$1/profiles/secrets.toml" "$out.ids" "$1/profiles/secrets.toml" >"$err" 2>"$out"
  status=$?
  rm -f "$out.ids"
}

profile_names_repo_1_in_size() {
  sh bin/rule-groups . >"$out" 2>"$err"
  status=$?
  exits 0 && prints "REPO-1 size
REPO-2 dependencies
REPO-3 dependencies
REPO-4 dependencies
REPO-5 dependencies
REPO-6 design
REPO-7 size
REPO-8 size
REPO-9 design
REPO-10 security
REPO-11 security
REPO-12 size"
}
check "the profile holds REPO-1 to REPO-12 in their groups" \
  profile_names_repo_1_in_size

limit_holds_agents_md_and_docs_md() {
  limit . "REPO-1 AGENTS.md 200
REPO-7 DOCS.md 400"
  exits 0
}
check "limits.toml holds AGENTS.md to 200 words and DOCS.md to 400" \
  limit_holds_agents_md_and_docs_md

# The twin of the next two tests: one limit of REPO-1, which the profile lists.
known_rule_passes() {
  limit "$fixtures/limit-known" "REPO-1 AGENTS.md 200"
  exits 0
}
check "a limit whose rule the profile lists passes" known_rule_passes

unknown_rule_fails() {
  limit "$fixtures/limit-unknown-rule" "REPO-2 AGENTS.md 200"
  exits 1 && says "REPO-2"
}
check "a limit whose rule the profile lacks fails naming the rule" \
  unknown_rule_fails

other_size_fails() {
  limit "$fixtures/limit-other-size" "REPO-1 AGENTS.md 200"
  exits 1 && says "300"
}
check "a limit other than 200 words fails naming its size" other_size_fails

ecosystems_list_every_value() {
  ecosystems .
  exits 0 && [ "$(wc -l <"$out")" -eq 34 ] &&
    grep -qx "cargo true" "$out" && grep -qx "docker false" "$out" &&
    grep -qx "github-actions true" "$out" && grep -qx "uv true" "$out"
}
check "dependabot.toml lists the 34 package-ecosystem values with their security" \
  ecosystems_list_every_value

checks_name_repo_2_to_4() {
  ecosystems .
  exits 0 &&
    grep -q '^rule = "REPO-2"' profiles/dependabot.toml &&
    grep -q '^rule = "REPO-3"' profiles/dependabot.toml &&
    grep -q '^rule = "REPO-4"' profiles/dependabot.toml &&
    grep -q '^interval = "weekly"' profiles/dependabot.toml &&
    grep -q '^cooldown_days = 7' profiles/dependabot.toml
}
check "dependabot.toml checks REPO-2 to REPO-4, weekly with a 7-day cooldown" \
  checks_name_repo_2_to_4

template_meets_repo_3_and_4() {
  template .
  exits 0
}
check "the template meets REPO-3 and the file part of REPO-4" \
  template_meets_repo_3_and_4

# The twin of the dependabot.toml and template refusals below: a list of two
# ecosystems, three checks of REPO-2 to REPO-4, and a template that meets
# them.
dependabot_known_passes() {
  template "$fixtures/dependabot-known"
  exits 0
}
check "a list and template that meet the checks pass" dependabot_known_passes

dependabot_unknown_rule_fails() {
  ecosystems "$fixtures/dependabot-unknown-rule"
  exits 1 && says "REPO-9"
}
check "a dependabot check of a rule the profile lacks fails naming the rule" \
  dependabot_unknown_rule_fails

dependabot_twice_listed_fails() {
  ecosystems "$fixtures/dependabot-twice-listed"
  exits 1 && says "cargo is listed twice"
}
check "an ecosystem listed twice fails naming it" dependabot_twice_listed_fails

dependabot_no_files_fails() {
  ecosystems "$fixtures/dependabot-no-files"
  exits 1 && says "cargo at line" && says "no files"
}
check "an ecosystem without files fails naming it" dependabot_no_files_fails

dependabot_unknown_key_fails() {
  ecosystems "$fixtures/dependabot-unknown-key"
  exits 1 && says "dependabot.toml:.*cannot read this line"
}
check "an ecosystem key the list does not take fails naming its line" \
  dependabot_unknown_key_fails

template_no_cooldown_fails() {
  template "$fixtures/template-no-cooldown"
  exits 1 && says "the entry cargo has no cooldown"
}
check "a template entry without the 7-day cooldown fails naming it" \
  template_no_cooldown_fails

template_no_security_group_fails() {
  template "$fixtures/template-no-security-group"
  exits 1 && says "the entry cargo has 0 security-updates groups"
}
check "a template entry of a security ecosystem without its group fails" \
  template_no_security_group_fails

template_unlisted_ecosystem_fails() {
  template "$fixtures/template-unlisted-ecosystem"
  exits 1 && says "the entry gomod names an ecosystem"
}
check "a template entry of an unlisted ecosystem fails naming it" \
  template_unlisted_ecosystem_fails

secrets_check_repo_10_and_11() {
  secrets .
  exits 0 && prints "REPO-10 records
REPO-11 rotation" &&
    grep -qx 'exempt = \["GITHUB_TOKEN"\]' profiles/secrets.toml
}
check "secrets.toml checks REPO-10 records, exempting GITHUB_TOKEN, and REPO-11 rotation" \
  secrets_check_repo_10_and_11

# The twin of the secrets.toml refusals below: a records check and a rotation
# check of two rules that the profile lists.
secrets_known_passes() {
  secrets "$fixtures/secrets-known"
  exits 0 && prints "REPO-10 records
REPO-11 rotation"
}
check "a secrets check whose rule the profile lists passes" secrets_known_passes

secrets_unknown_rule_fails() {
  secrets "$fixtures/secrets-unknown-rule"
  exits 1 && says "REPO-12"
}
check "a secrets check of a rule the profile lacks fails naming the rule" \
  secrets_unknown_rule_fails

secrets_exempt_on_rotation_fails() {
  secrets "$fixtures/secrets-exempt-on-rotation"
  exits 1 && says "rotation check at line .* gives exempt"
}
check "a rotation check that gives exempt fails naming it" \
  secrets_exempt_on_rotation_fails

rule_groups_tests_pass() {
  sh tests/rule-groups.sh >"$out" 2>"$err"
  status=$?
  exits 0
}
check "the tests of bin/rule-groups pass" rule_groups_tests_pass

exit "$failed"
