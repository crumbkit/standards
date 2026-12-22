# Adopting repo-standards

`repo-standards` is the standard this repository holds in
[profiles/](profiles/). REPO-1, in the group `size`, holds each file named
AGENTS.md to at most 200 words. trew 0.4.0 or newer judges it in a
repository's pull requests.

REPO-2 to REPO-5, in the group `dependencies`, set how Dependabot keeps the
repository's dependencies current. trew 0.6.0 or newer judges REPO-2,
REPO-3 and the file part of REPO-4 from `.github/dependabot.yml` and the
files git tracks. The settings part of REPO-4 and REPO-5 are review rules.

This repository has no tags. An adopter pins a commit of it: the commit of
`main` that the adopter reviewed.

## 1. Commit the index

Run `scripts/write-index` from a clone of crumbkit/trew at tag v0.6.0 or
a newer tag, naming the same commit of this repository twice:

```sh
scripts/write-index standards=<commit> repo-standards=<commit> \
  source=crumbkit/standards >standards/repo-standards.toml
```

Commit `standards/repo-standards.toml` in the adopting repository. It
holds the rules and their groups, REPO-1's limit of 200 words, and the
Dependabot checks with the list of ecosystems from
[profiles/dependabot.toml](profiles/dependabot.toml). To take a later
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
checks = ["crumbkit/standards' docs-tree.yml in the `docs-tree` job of .github/workflows/ci.yml, on every pull request and push to `main`; the review of a pull request that changes DOCS.md checks that each line says what its doc covers"]

[[binding]]
rule = "REPO-7"
owners = ["DOCS.md"]
checks = ["`trew report` in the `compliance` job of .github/workflows/ci.yml"]

[[binding]]
rule = "REPO-8"
owners = ["DOCS.md", "docs/"]
checks = ["crumbkit/standards' docs-tree.yml in the `docs-tree` job of .github/workflows/ci.yml, on every pull request and push to `main`"]

[[binding]]
rule = "REPO-9"
owners = ["DOCS.md", "docs/"]
checks = ["crumbkit/standards' docs-tree.yml in the `docs-tree` job of .github/workflows/ci.yml, on every pull request and push to `main`"]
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

`<commit>` is the commit of trew's tag v0.6.0 or of a newer tag. The
script in step 1 writes every index as `trew/index/v4`, and trew 0.5.0
and older refuse that version. A repository that already calls
compliance.yml at an older commit therefore moves it to trew 0.6.0 or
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

Call this repository's docs-tree.yml from a job that runs on every pull
request and every push to `main`, and pass its artifact to the job that
publishes trew's report:

```yaml
docs-tree:
  permissions:
    contents: read
  uses: crumbkit/standards/.github/workflows/docs-tree.yml@<commit>
  with:
    gate: ${{ github.event_name == 'pull_request' }}

compliance:
  needs: [docs-tree]
  if: github.event_name != 'pull_request' && github.ref == 'refs/heads/main'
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
such as one from Dependabot, moves the index to the same commit. With
`gate: true` the job fails when REPO-6, REPO-8 or REPO-9 fails, and
uploads nothing. Without it, the job uploads the results file, which trew
reports. Add the `docs-tree` job to the checks that branch protection of
`main` requires.

trew's compliance.yml reads one results artifact. A repository that
already passes one lists `docs-tree` in the `needs` of the job that
uploads it, downloads the `docs-tree` artifact into the same folder, and
uploads both files as its one artifact.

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

## Adopting the docs tree in steps

A repository whose docs break REPO-8 or REPO-9 can adopt the rules before
its docs meet them. trew reads an exception only to change a word limit or
a Dependabot check, so REPO-8 and REPO-9 take none. They are adopted in
these steps instead:

1. Write DOCS.md, bind REPO-6, REPO-8 and REPO-9 as section 2 shows, and
   call docs-tree.yml with `gate: false` on every run. Pull requests pass.
   The compliance report from `main` shows each failing rule, and the log
   of the `docs-tree` job names each doc that breaks it.
2. Bring the docs within the rules in as many pull requests as the work
   needs. Run `bin/docs-tree --gate` on each before you push it.
3. When the script passes, set `gate` as section 7 shows, so that a pull
   request that breaks a rule fails.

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
