# Adopting repo-standards

`repo-standards` is the standard this repository holds in
[profiles/](profiles/). REPO-1, in the group `size`, holds each file named
AGENTS.md to at most 200 words. trew 0.4.0 or newer judges it in a
repository's pull requests.

REPO-2 to REPO-5, in the group `dependencies`, set how Dependabot keeps the
repository's dependencies current. trew 0.6.0 or newer judges REPO-2,
REPO-3 and the file part of REPO-4 from `.github/dependabot.yml` and the
files git tracks. The settings part of REPO-4 and REPO-5 are review rules.

REPO-10, in the group `security`, requires a record in `secrets.toml` for
each secret a repository stores or reads. trew 0.7.0 or newer judges it, as
section 7 says.

REPO-6 to REPO-9 (the four-level `DOCS.md` tree), REPO-11 (mandatory
automated rotation scripts), and REPO-12 (the 400-line per-file ratchet)
are withdrawn.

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
holds the rules and their groups, REPO-1's limit of 200 words, the
Dependabot checks with the list of ecosystems from
[profiles/dependabot.toml](profiles/dependabot.toml), and the secrets
check from [profiles/secrets.toml](profiles/secrets.toml). To take a later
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
rule = "REPO-10"
owners = ["secrets.toml", ".github/workflows/", ".github/dependabot.yml"]
checks = ["`trew report --gate` in the `standards` job of .github/workflows/ci.yml, on every pull request; a review checks that each record is true"]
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

`<commit>` is the commit of trew's tag v0.7.0 or of a newer tag.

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

## 7. Record the secrets

trew 0.7.0 or newer judges REPO-10. A repository that uses no secret needs
no `secrets.toml`, and REPO-10 passes without it. Any other commits
`secrets.toml` at its root, in the format `trew/secrets/v1`, whose JSON
Schema trew publishes as `schemas/trew-secrets-v1.schema.json`. The file
never holds a value:

```toml
schema = "trew/secrets/v1"

[[secret]]
name = "EXAMPLE_TOKEN"
reason = "The release job publishes with it. Without it no release is published."

[secret.scope]
access = "Publish packages of acme/widgets."
stores = ["github/acme/widgets/actions"]
visible_to = ["widgets"]
read_by = [".github/workflows/release.yml"]

[secret.lifecycle]
owner = "organisation owner"
source = "The package registry's token page"
expires = "2027-06-30"
revoke = "Delete the token on the registry's token page."
remove_when = "No job publishes packages."
```

- `owner` names a role, never a person.
- When repositories share a secret, one of them holds the full record.
  Each other one gives only `name`, `read_by` and `record`, the
  repository that holds it, such as `record = "acme/tools"`.
- A public repository's record names no private system.

REPO-10 exempts `GITHUB_TOKEN`, which GitHub issues for one job and which
expires by itself, and a secret that the users of the repository's
software supply.

`trew report --gate` fails a pull request when a name that a workflow or
`.github/dependabot.yml` uses has no record, when a record's `read_by`
leaves out a file that uses it, when a record lacks a key, or when a
workflow uses `secrets: inherit`, `toJSON(secrets)`, or a computed secret
name.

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

## When AGENTS.md is too long

`trew report --gate` names the file and its word count. Shorten the file.
When a file must stay longer, ask the owner for an exception:

```toml
[[exception]]
rule = "REPO-1"
paths = ["AGENTS.md"]
max_words = 400
reason = "It covers two tools until they are split."
```
