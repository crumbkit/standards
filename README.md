# standards

This repository holds what crumbkit's language standards share:
[rust-standards](https://github.com/crumbkit/rust-standards),
[typescript-standards](https://github.com/crumbkit/typescript-standards) and
[swift-standards](https://github.com/crumbkit/swift-standards).

It also holds the standard `repo-standards`, whose rules apply to every
crumbkit repository whatever its language. REPO-1 holds each file named
AGENTS.md to at most 200 words. REPO-2 to REPO-5 set how Dependabot keeps
the repository's dependencies current, and
[templates/dependabot.yml](templates/dependabot.yml) is the file they
describe. REPO-6 to REPO-9 shape the docs tree: DOCS.md at the root
indexes it in at most 400 words, each doc has a word budget that doubles at
each level of the tree down to a fourth level, and every doc is reached
from DOCS.md by relative links. REPO-10 and REPO-11, in the group
`security`, require a record of every secret the repository uses or stores
in `secrets.toml`, with its reason, scope and lifecycle, and a script or
workflow that replaces each secret that gives access on the schedule its
record states. REPO-12 fails a pull request that adds a source file over
400 lines, takes one past 400, or makes one already over 400 longer.
[adoption.md](adoption.md) says how a repository adopts it.

Each rule in a language standard belongs to one concern group, such as the
language version a project pins. Tools that report on rules can then show a
concern across every language.

The repository is a draft. Nothing here is versioned or tagged yet.

## Concern groups

[groups.toml](groups.toml) lists the shared concern groups. Each
`[[group]]` entry has an `id` and a `title`, each on one line. The list
holds at most 20 groups.

A standard names a rule's group in a `Group` column of each profile table
that has an `ID` column. The cell holds one id from the list, with or
without backticks.

## Checking a standard

`bin/rule-groups` reads every table in a standard's `profiles/*.md` whose
header has an `ID` column, and prints one `<id> <group>` line per row. It
leaves out a row whose `Rule` cell starts with `Withdrawn.`. The match is
exact: a row is left out only when its `Rule` cell starts with exactly
`Withdrawn.`. An ID cell may sit in backticks, which the printed id leaves
out:

```sh
bin/rule-groups ../rust-standards
bin/rule-groups ../rust-standards path/to/groups.toml
```

The group list defaults to this repository's `groups.toml`. The script needs
only POSIX `sh` and `awk`.

It exits 1 when a row's ID cell or Group cell is empty, when a row names a
group the list lacks, or when a table has an `ID` column and no `Group`
column. A row message names the file, the line and the rule ID, or only the
file and the line when the ID cell is empty. A missing-column message names
the file and the table's header line. It exits 2 when it cannot
read its arguments, the standard's profiles or a line of the group list.

A standard's CI runs the script at a pinned commit of this repository. To
use a new group, add it here first, then move the standard's pin.

## The standard repo-standards

[profiles/repo.md](profiles/repo.md) lists its rules, each with its
concern group from groups.toml.
[profiles/limits.toml](profiles/limits.toml) declares the word limits of
REPO-1 and REPO-7.
[profiles/dependabot.toml](profiles/dependabot.toml) names the rules trew
checks against `.github/dependabot.yml`, and lists every Dependabot
`package-ecosystem` value with the files that imply it and whether GitHub
offers security updates for it.
[profiles/secrets.toml](profiles/secrets.toml) names the rules trew
checks against a repository's `secrets.toml`, its workflows and its
Dependabot file, and the names that need no record. trew's
`scripts/write-index` reads all four into an adopter's index.

REPO-4's settings part and REPO-5 are review rules: trew reads no
network, so it cannot see a repository's settings or a pull request's
merge. trew 0.7.0 or newer checks that each secret name a workflow or the
Dependabot file uses has a full record and that each secret that gives
access names a rotation script git tracks. Whether a record is true,
whether the script works, and secrets read outside those files are for
review.

`bin/docs-tree` judges REPO-6, REPO-8 and REPO-9 in one repository and
prints a trew/results/v1 document, which `trew report` reads with
`--results`. Its header says what it counts as a doc, a word and a link.
It needs only POSIX `sh`, `awk` and `git`. Whether each line of DOCS.md
says what its doc covers is for review. The reusable workflow
[.github/workflows/docs-tree.yml](.github/workflows/docs-tree.yml) runs
the script from the commit of this repository that an adopter's index
names:

```sh
bin/docs-tree [--gate] [<repository>]
```

`--gate` makes it exit 1 when a rule fails.

`bin/file-size` judges REPO-12 for the commit checked out, against the
merge base of HEAD and a base commit, and exits 1 when a source file
breaks it. Its header lists the source files and the files it leaves out.
It needs `bash`, `awk`, `head`, `tr` and `git` 2.40 or newer. The
reusable workflow
[.github/workflows/file-size.yml](.github/workflows/file-size.yml) runs
it from the commit an adopter's index names, with the pull request's base,
the merge queue's `merge_group.base_sha`, or `HEAD^1` in a run on `main`:

```sh
bin/file-size <base-commit>
```

## Auditing secrets

`bin/secret-audit` compares the secrets that GitHub lists as set in an
organisation with their records in each repository's `secrets.toml` and in
any record file given. It reports a set secret that no record lists, a
recorded secret that is not set, a record in the wrong repository, two full
records of one place, a secret visible to more repositories than its record
says, a repository copy that hides the organisation's, a secret last set
longer ago than its record allows, a record that expires within 21 days,
and a pointer record whose target holds no full record. A repository's
`secrets.toml` records the places of that repository, and the organisation
secrets it can see. It prints names, places and dates, never a value. Its
header lists what it reads and its exit codes, and
[lib/secret-audit.awk](lib/secret-audit.awk) holds its record reader and
report.

```sh
bin/secret-audit <organisation> [<record file>...]
```

It sends only GET requests through `gh api`. The sign-in needs the
`admin:org` scope to list the organisation's secrets and the `repo` scope
to see its private repositories; when GitHub shows the scopes and `repo`
is missing, the script stops with exit 2. It runs on the owner's Mac and
not in CI, where it would need that credential stored.

## Tests

```sh
sh tests/rule-groups.sh
sh tests/docs-tree.sh
bash tests/file-size.sh
sh tests/repo-standards.sh
sh tests/compliance.sh
sh tests/secret-audit.sh
shellcheck bin/* tests/*.sh
check-jsonschema --builtin-schema vendor.dependabot templates/dependabot.yml
```

The last line checks the template against the Dependabot configuration
schema that check-jsonschema ships, which is SchemaStore's
`dependabot-2.0.json`.

## Licence

Licensed under either of [Apache License, Version 2.0](LICENSE-APACHE) or
[MIT license](LICENSE-MIT), at your option.
