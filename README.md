# standards

This repository holds what crumbkit's language standards share:
[rust-standards](https://github.com/crumbkit/rust-standards),
[typescript-standards](https://github.com/crumbkit/typescript-standards) and
[swift-standards](https://github.com/crumbkit/swift-standards).

It also holds the standard `repo-standards`, whose rules apply to every
crumbkit repository whatever its language. Its one rule, REPO-1, holds each
file named AGENTS.md to at most 200 words.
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
header has an `ID` column, and prints one `<id> <group>` line per row. An
ID cell may sit in backticks, which the printed id leaves out:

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
concern group from groups.toml, and
[profiles/limits.toml](profiles/limits.toml) declares REPO-1's word limit.
trew's `scripts/write-index` reads both into an adopter's index.

## Tests

```sh
sh tests/rule-groups.sh
sh tests/repo-standards.sh
shellcheck bin/rule-groups tests/rule-groups.sh tests/repo-standards.sh
```

## Licence

Licensed under either of [Apache License, Version 2.0](LICENSE-APACHE) or
[MIT license](LICENSE-MIT), at your option.
