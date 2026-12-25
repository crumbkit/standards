# Working on standards

[README.md](README.md) explains the group list and the script.

- `profiles/` holds the standard `repo-standards`, and `templates/` its
  Dependabot template; `tests/repo-standards.sh` tests both.
- A group is added here before any standard names it.
- The list holds at most 20 groups. Merge groups before adding a 21st.
- `bin/rule-groups` and `bin/docs-tree` stay POSIX `sh` and `awk`, with
  `git` for docs-tree, so CI needs no other tool.
- `bin/file-size` and its tests use `bash`, which reads git's
  NUL-separated paths, and keep to bash 3.2.
- `bin/secret-audit` and `lib/secret-audit.awk` are POSIX `sh` and `awk`
  too, but also need `gh`, and their tests need `jq`. The script runs only
  on the owner's Mac, with a `gh` sign-in holding `admin:org` and `repo`,
  never in CI.
- Write tests first in `tests/`. Each refusal test has a twin that passes.
- Commit messages and pull request bodies describe the behaviour that
  changed and carry no attribution lines.

## Before every push

```sh
sh tests/rule-groups.sh
sh tests/docs-tree.sh
bash tests/file-size.sh
sh tests/repo-standards.sh
sh tests/compliance-results.sh
sh tests/secret-audit.sh
shellcheck bin/* scripts/*.sh tests/*.sh
check-jsonschema --builtin-schema vendor.dependabot templates/dependabot.yml
```
