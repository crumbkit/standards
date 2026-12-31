# Adopting repo-standards

`repo-standards` is the standard this repository holds in
[profiles/](profiles/). REPO-1, in the group `size`, holds each file named
AGENTS.md to at most 200 words. trew 0.4.0 or newer judges it in a
repository's pull requests.

REPO-2 to REPO-5, in the group `dependencies`, set how Dependabot keeps the
repository's dependencies current. trew 0.6.0 or newer judges REPO-2,
REPO-3 and the file part of REPO-4 from `.github/dependabot.yml` and the
files git tracks. The settings part of REPO-4 and REPO-5 are review rules.

REPO-10 and REPO-11, in the group `security`, require a record of every
secret and a script that replaces it. trew 0.7.0 or newer judges both, as
section 8 says.

REPO-12, in the group `size`, fails a pull request that adds a source file
over 400 lines, takes one past 400, or makes one already over 400 longer.
This repository's file-size.yml judges it, as section 9 says.

This repository has no tags. An adopter pins a commit of it: the commit of
`main` that the adopter reviewed.

## 1. Commit the index

Run `scripts/write-index` from a clone of crumbkit/trew at tag v0.7.0 or
a newer tag, naming the same commit of this repository twice:

```sh
scripts/write-index standards=<commit> repo-standards=<commit> \
  source=crumbkit/standards >standards/repo-standards.toml
```

Commit `standards/repo-standards.toml` in the adopting repository. It
holds the rules and their groups, REPO-1's limit of 200 words, and the
Dependabot checks with the list of ecosystems from
[profiles/dependabot.toml](profiles/dependabot.toml), and the secrets
checks from [profiles/secrets.toml](profiles/secrets.toml). To take a later
commit of this repository, run the script again with that commit.

The repository's other indexes, such as that of rust-standards, name the
commit of this repository they read the groups from. Write them again with
the same `standards=<commit>`, keeping each standard's own commit. Until
every index names one commit, `trew validate` warns that the report names
no commit of the set.

## 2. Commit the adoption map

Commit `repo-standards.toml` at the repository's root:

```toml
schema = "repo-standards/adoption/v1"

[[binding]]
rule = "REPO-1"
owners = ["AGENTS.md"]
checks = ["`trew report --gate` in the `standards` job of .github/workflows/ci.yml, on every pull request"]

[[binding]]
rule = "REPO-2"
owners = [".github/dependabot.yml"]
checks = ["`trew report --gate` in the `standards` job of .github/workflows/ci.yml, on every pull request"]

[[binding]]
rule = "REPO-3"
owners = [".github/dependabot.yml"]
checks = ["`trew report --gate` in the `standards` job of .github/workflows/ci.yml, on every pull request"]

[[binding]]
rule = "REPO-4"
owners = [".github/dependabot.yml", "the repository's Advanced Security settings"]
checks = ["`trew report --gate` checks the security groups; a review checks the settings"]

[[binding]]
rule = "REPO-5"
owners = ["whoever merges a Dependabot security-update pull request"]
checks = ["review"]

[[binding]]
rule = "REPO-6"
owners = ["DOCS.md", "AGENTS.md"]
checks = ["crumbkit/standards' docs-tree.yml in the `docs-tree` job of .github/workflows/ci.yml, whose results `trew report --gate` reads in the `standards` job on every pull request; the review of a pull request that changes DOCS.md checks that each line says what its doc covers"]

[[binding]]
rule = "REPO-7"
owners = ["DOCS.md"]
checks = ["`trew report` in the `compliance` job of .github/workflows/ci.yml"]

[[binding]]
rule = "REPO-8"
owners = ["DOCS.md", "docs/"]
checks = ["crumbkit/standards' docs-tree.yml in the `docs-tree` job of .github/workflows/ci.yml, whose results `trew report --gate` reads in the `standards` job on every pull request"]

[[binding]]
rule = "REPO-9"
owners = ["DOCS.md", "docs/"]
checks = ["crumbkit/standards' docs-tree.yml in the `docs-tree` job of .github/workflows/ci.yml, whose results `trew report --gate` reads in the `standards` job on every pull request"]

[[binding]]
rule = "REPO-10"
owners = ["secrets.toml", ".github/workflows/", ".github/dependabot.yml"]
checks = ["`trew report --gate` in the `standards` job of .github/workflows/ci.yml, on every pull request; a review checks that each record is true"]

[[binding]]
rule = "REPO-11"
owners = ["secrets.toml", "each script or workflow that a record's `rotate` names"]
checks = ["`trew report --gate` in the `standards` job of .github/workflows/ci.yml, on every pull request; a review checks that each script replaces its secret"]

[[binding]]
rule = "REPO-12"
owners = ["every source file"]
checks = ["crumbkit/standards' file-size.yml in the `file-size` job of .github/workflows/ci.yml, on every pull request, in the merge queue and on `main`, whose result trew reads through the `[[job]]` entry `file-size` of standards.toml"]
```

A repository that adopts REPO-1 alone binds only REPO-1, and lists the
other rules under standards.toml's `[[not_applicable]]` or `[[opt_out]]`
with a reason.

The limit covers every file named AGENTS.md that git tracks in the map's
folder and every folder under it, so a map at the root covers the whole
repository.

## 3. Name it in standards.toml

```toml
[[adopt]]
file = "repo-standards.toml"
index = "standards/repo-standards.toml"
```

## 4. Fail pull requests that break it

Call trew's compliance.yml with `gate: true` from a job on pull requests,
and add that job to the checks that branch protection of `main` requires:

```yaml
standards:
  if: github.event_name == 'pull_request'
  permissions:
    contents: read
  uses: crumbkit/trew/.github/workflows/compliance.yml@<commit>
  with:
    gate: true
```

`<commit>` is the commit of trew's tag v0.7.0 or of a newer tag. The
script in step 1 writes every index as `trew/index/v5`, and trew 0.6.2
and older refuse that version. A repository that already calls
compliance.yml at an older commit therefore moves it to trew 0.7.0 or
newer in the same pull request that commits the rewritten indexes.

## 5. Write .github/dependabot.yml

Copy [templates/dependabot.yml](templates/dependabot.yml). Keep one entry
for each ecosystem that the repository's files imply, and set each
entry's `directory` to the folder they imply it in. `trew report` names
each ecosystem and folder that has no entry. An ecosystem that GitHub
offers security updates for keeps its `<ecosystem>-security` group; one
that GitHub does not, such as `docker`, has none.

Check the file against the Dependabot configuration schema before you
push it:

```sh
check-jsonschema --builtin-schema vendor.dependabot .github/dependabot.yml
```

## 6. Turn on Dependabot alerts and security updates

The file cannot turn these on. The owner turns on Dependabot alerts and
Dependabot security updates in the repository's Advanced Security
settings. Both are on when these print `204` and `enabled`:

```sh
gh api -i repos/<owner>/<repo>/vulnerability-alerts | head -n 1
gh api repos/<owner>/<repo> --jq .security_and_analysis.dependabot_security_updates.status
```

GitHub's `cooldown` and schedule apply only to version updates, so a
security update opens as soon as an alert is raised. REPO-5 holds its
merge until the release it moves to is 24 hours old.

## 7. Judge the docs tree

Write DOCS.md at the repository's root, with one line for each doc it
links that says what the doc covers, and link to it from AGENTS.md. A
repository without `docs/` still has a DOCS.md, because trew finds no file
for REPO-7 otherwise.

Bind all of REPO-6, REPO-8 and REPO-9 to the checker before you call
docs-tree.yml. Its results file names all three, and trew refuses a
results file that names a rule the adoption map does not bind, or one it
opts out of.

Call this repository's docs-tree.yml without `gate` from a job that runs
on every pull request and every push to `main`. It then uploads its
results file in every run. Pass that file to both calls of trew's
compliance.yml: the `standards` job of step 4, whose `trew report --gate`
fails the pull request when REPO-6, REPO-8 or REPO-9 fails, and the job
that publishes trew's report from `main`:

```yaml
docs-tree:
  permissions:
    contents: read
  uses: crumbkit/standards/.github/workflows/docs-tree.yml@<commit>

standards:
  needs: [docs-tree]
  if: ${{ !cancelled() && github.event_name == 'pull_request' }}
  permissions:
    contents: read
  uses: crumbkit/trew/.github/workflows/compliance.yml@<trew commit>
  with:
    results-artifact: docs-tree
    gate: true

compliance:
  needs: [docs-tree]
  if: ${{ !cancelled() && github.event_name != 'pull_request' && github.ref == 'refs/heads/main' }}
  permissions:
    contents: read
  uses: crumbkit/trew/.github/workflows/compliance.yml@<trew commit>
  with:
    results-artifact: docs-tree
```

`<commit>` is the commit of this repository that the index of step 1
names. The workflow runs `bin/docs-tree` from the commit the index names,
so moving the index moves the check, and the job fails when that commit
predates `bin/docs-tree`. A pull request that moves the `uses:` commit,
such as one from Dependabot, moves the index to the same commit. Without
`gate`, the job fails only when the index names no commit or the script
cannot run, and a docs tree that breaks a rule fails the `standards` job
instead, which branch protection of `main` already requires.

Do not run docs-tree.yml with `gate: true`. The job then uploads no
results file in any run, so the `standards` job above fails at its
download on every pull request, including one whose docs pass. A
repository that runs docs-tree with `gate: true` and passes its `standards`
job no results file gates nothing either: the `docs-tree` job fails when a
rule fails, but `trew report --gate` fails only when a rule is failing or
cannot be read. A bound rule with no result is stale, or current when it
has an in-date review, and neither fails the gate. A broken link then reaches `main` unless the `docs-tree` job is
itself a required check. With the design above the `docs-tree` job need
not be a required check, and a repository that made it one can remove it.

Keep `!cancelled()` in the `if` of `standards` and `compliance`. Without
it, GitHub skips both jobs when `docs-tree` fails, and branch protection
counts a skipped required check as passed. With it, the `standards` job
runs, finds no results file and fails.

A repository that passes GitHub's `needs` document to compliance.yml,
with `needs: ${{ toJSON(needs) }}`, gives the `docs-tree` job a `[[job]]`
entry in standards.toml that judges nothing, because compliance.yml fails
when a job of `needs` has no entry, and the three rules take their
results from the file:

```toml
[[job]]
name = "docs-tree"
judges = []
```

trew's compliance.yml reads one results artifact. A repository that
already passes one lists `docs-tree` in the `needs` of the job that
uploads it, downloads the `docs-tree` artifact into the same folder, and
uploads both files as its one artifact, which it passes to both
`standards` and `compliance`.

The script reads two folder names only. It counts a folder's README.md as
the folder's doc, and leaves out decision records only under
`docs/decisions/`. A repository that keeps them elsewhere, such as in
`docs/adr/`, or names a folder's doc `index.md`, renames them when it
adopts the rules.

trew's report shows REPO-6 as current when the script passes it. A
`[[review]]` of REPO-6 does not change that, because a result wins over a
review, so the review of each pull request that changes DOCS.md checks its
lines.

Run the script on a clone before you push:

```sh
sh <clone of crumbkit/standards>/bin/docs-tree --gate
```

## 8. Record the secrets

trew 0.7.0 or newer judges REPO-10 and REPO-11. Write the index again with
trew's `scripts/write-index` at tag v0.7.0 or a newer tag, as step 1
says, and move the commit that the repository calls compliance.yml at to
the same tag in that pull request, as step 4 says. Bind both rules as
section 2 shows.

The rewritten index also brings in the docs-tree rules REPO-6 to REPO-9.
A repository that already meets them binds them as section 7 says. Any
other lists each one it does not meet under standards.toml's
`[[opt_out]]`, with a reason that names the work that adopts it.

A repository that uses no secret needs no `secrets.toml`, and both rules
pass without it. Any other commits `secrets.toml` at its root, in the
format `trew/secrets/v1`, whose JSON Schema trew publishes as
`schemas/trew-secrets-v1.schema.json`. The file never holds a value:

```toml
schema = "trew/secrets/v1"

[[secret]]
name = "EXAMPLE_TOKEN"
reason = "The release job publishes with it. Without it no release is published."

[secret.scope]
access = "Publish packages of acme/widgets."
stores = ["github/acme/widgets/actions"]  # github/<owner>[/<repo>]/<actions|dependabot|env/NAME>
visible_to = ["widgets"]
read_by = [".github/workflows/release.yml"]

[secret.lifecycle]
owner = "organisation owner"              # a role
source = "The package registry's token page"
expires = "2027-06-30"                    # or "never"
rotate_days = 180
rotate = "scripts/rotate-example-token"   # also creates it
person_step = "Create the token: the registry has no API for it."
revoke = "Delete the token on the registry's token page."
remove_when = "No job publishes packages."
```

- `owner` names a role, never a person.
- Without `person_step`, rotation needs no person. With it, the script
  does every other step and waits for the person.
- `access = "none"` marks a confidential value that gives no access, such
  as a pattern that a job keeps private. It needs no `rotate_days` or
  `rotate`.
- When repositories share a secret, one of them holds the full record.
  Each other one gives only `name`, `read_by` and `record`, the
  repository that holds it, such as `record = "acme/tools"`.
- A public repository's record names no private system.

REPO-10 exempts `GITHUB_TOKEN`, which GitHub issues for one job and which
expires by itself, and a secret that the users of the repository's
software supply. A secret that nothing uses any more keeps its record
until it is removed, and a new secret gets its record before it is
created.

`trew report --gate` fails a pull request when a name that a workflow or
`.github/dependabot.yml` uses has no record, when a record's `read_by`
leaves out a file that uses it, when a record lacks a key, or when
`rotate` names a file that git does not track. It also fails
`secrets: inherit`, `toJSON(secrets)` and a computed name, because they
hide which names a file reads, so pass each secret by name. A reusable
workflow's secrets count in the workflow that calls it. trew names each
missing key.

trew reads no network. It cannot see which secrets are set on GitHub or
elsewhere, whether a record is true, whether a rotation script works, or
a secret that a script reads outside these files. Those parts of both
rules are for review.

## 9. Fail pull requests that grow a source file

Bind REPO-12 as section 2 shows. A repository whose index predates REPO-12
binds it, or lists it under standards.toml's `[[opt_out]]` with a reason,
in the pull request that writes the index again at a commit that holds it.

Call this repository's file-size.yml from a job that runs on every pull
request, in the merge queue when the repository has one, and in the
workflow's runs on `main`, and add the job to the checks that branch
protection of `main` requires. With the job named `file-size` as below,
the check reports as `file-size / file-size`:

```yaml
file-size:
  if: github.event_name == 'pull_request' || github.event_name == 'merge_group' || github.ref == 'refs/heads/main'
  permissions:
    contents: read
  uses: crumbkit/standards/.github/workflows/file-size.yml@<commit>
```

`<commit>` is the commit of this repository that the index of step 1
names, as for docs-tree.yml in section 7. The workflow runs
`bin/file-size` from that commit, and the job fails when the commit
predates it. A workflow that runs on `merge_group` needs the
`merge_group` event in its `on:` list.

The job compares each source file with itself at the merge base of the
pull request and its base, so growth on `main` after the branch point
is not counted against this pull request. It prints each file that
breaks the rule with both line counts and the lines to remove. It uploads
no results.

In a push, schedule or workflow_dispatch run of `main`, the job compares
the checked-out commit with its first parent, `HEAD^1`. A squash or merge
commit is judged as one change; a push of several commits is judged by
its last commit alone. Any other event or ref fails the job, so a caller
whose workflow also runs on other events of `main`, such as
`pull_request_target` or `workflow_run`, leaves those out of the job's
`if:`. A failed run on `main` marks only that run's `file-size` job
failed, and blocks no pull request.

trew 0.8.0 or newer gives REPO-12 the job's result when standards.toml
names the job and the rule:

```toml
[[job]]
name = "file-size"
judges = ["repo-standards/REPO-12"]
```

and the `compliance` job lists `file-size` in its `needs`, runs when a
job it needs fails, and passes `needs` to trew:

```yaml
compliance:
  needs: [file-size]
  if: >-
    !cancelled()
    && github.event_name != 'pull_request'
    && github.event_name != 'merge_group'
    && github.ref == 'refs/heads/main'
  permissions:
    contents: read
  uses: crumbkit/trew/.github/workflows/compliance.yml@<trew commit>
  with:
    needs: ${{ toJSON(needs) }}
```

`<trew commit>` is the commit of crumbkit/trew's tag v0.8.0 or of a newer
tag, because compliance.yml takes the `needs` input from v0.8.0 on.
Without `!cancelled()`, GitHub skips the `compliance` job when
`file-size` fails, and the report never shows the failure.

Run the script on a clone before you push:

```sh
bash <clone of crumbkit/standards>/bin/file-size origin/main
```

## When a source file is over the limit

Split the file so each part has at most 400 lines, or trim it. A file
already over 400 lines may stay at its length or shrink, so a fix that
must add lines to it removes as many elsewhere in it, or moves part of it
out first.

git follows a rename only when the new file is similar enough to the old
one. A move that also changes much of the file shows as a new file, which
fails when it is over 400 lines. The job compares the whole pull request
with its merge base, so a move-only commit in the same pull request does
not help: move the file in a pull request of its own, then change it in
the next.

The script leaves out test files, fixtures and vendored files by their
paths, as its header lists. Mark generated code `linguist-generated` in
`.gitattributes`, and the script leaves it out too. REPO-12 takes no
other exception.

## Adopting the docs tree in steps

A repository whose docs break REPO-8 or REPO-9 can adopt the rules before
its docs meet them. trew reads an exception only to change a word limit or
a Dependabot check, so REPO-8 and REPO-9 take none. They are adopted in
these steps instead:

1. Write DOCS.md, bind REPO-6, REPO-8 and REPO-9 as section 2 shows, and
   call docs-tree.yml without `gate` on every run, as section 7 shows,
   but pass its artifact only to the `compliance` job on `main`, not to
   `standards`. Pull requests pass. The compliance report from `main`
   shows each failing rule, and the log of the `docs-tree` job names each
   doc that breaks it.
2. Bring the docs within the rules in as many pull requests as the work
   needs. Run `bin/docs-tree --gate` on each before you push it.
3. When the script passes, add `docs-tree` to the `needs` of `standards`,
   add `!cancelled()` to its `if`, and pass it `results-artifact:
   docs-tree`, as section 7 shows, so that a pull request that breaks a
   rule fails. A `standards` job that passes GitHub's `needs` document
   also needs the `[[job]]` entry for `docs-tree` that section 7 shows.

## When a doc is over its budget

Move the detail of a doc over its level's budget into child docs in a
folder of the same name, and link each child from the doc. A doc at level
4 can have no children, so cut it or move part of it to a sibling. Delete a
doc that describes something that no longer exists. REPO-8 holds DOCS.md
to 400 words as REPO-7 does, so an exception to REPO-7 does not lift
DOCS.md's budget.

## When a file implies an ecosystem that needs no updates

A test fixture or a template can hold a file such as `Cargo.toml` that
no build uses. Ask the owner for an exception, and put it in the adoption
map:

```toml
[[exception]]
rule = "REPO-2"
paths = ["tests/fixtures"]
reason = "The fixtures are inputs to the tests, and nothing builds them."
```

Each entry of `paths` is a file or a folder, from the map's folder. trew
leaves out the files it names and every file under the folders it names.

## When AGENTS.md is too long

`trew report --gate` names the file and its word count. Shorten the file.
When a file must stay longer, ask the owner for an exception. Each
exception needs the owner's acceptance, and goes in the adoption map:

```toml
[[exception]]
rule = "REPO-1"
paths = ["AGENTS.md"]
max_words = 400
reason = "It covers two tools until they are split."
```

`max_words` replaces 200 for the files in `paths` only, and `reason` says
why. trew prints the reason under REPO-1's row.
