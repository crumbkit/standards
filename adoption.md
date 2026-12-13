# Adopting repo-standards

`repo-standards` is the standard this repository holds in
[profiles/](profiles/). Its one rule, REPO-1 in the group `size`, holds
each file named AGENTS.md to at most 200 words. trew 0.4.0 or newer judges
it in a repository's pull requests.

This repository has no tags. An adopter pins a commit of it: the commit of
`main` that the adopter reviewed.

## 1. Commit the index

Run trew's `scripts/write-index` from a clone of crumbkit/trew, naming the
same commit of this repository twice:

```sh
scripts/write-index standards=<commit> repo-standards=<commit> \
  source=crumbkit/standards >standards/repo-standards.toml
```

Commit `standards/repo-standards.toml` in the adopting repository. It
holds REPO-1, its group and its limit of 200 words. To take a later commit
of this repository, run the script again with that commit.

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
```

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

`<commit>` is the commit of trew's tag v0.4.0 or of a newer tag. trew
0.3.0 and older refuse an index that holds a limit, so a repository that
already calls compliance.yml at an older commit moves it in the same pull
request.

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
