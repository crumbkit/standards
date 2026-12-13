# Working on standards

[README.md](README.md) explains the group list and the script.

- `profiles/` holds the standard `repo-standards`;
  `tests/repo-standards.sh` tests it.
- A group is added here before any standard names it.
- The list holds at most 20 groups. Merge groups before adding a 21st.
- `bin/rule-groups` stays POSIX `sh` and `awk`, so a standard's CI needs no
  other tool.
- Write tests first in `tests/rule-groups.sh`. Each refusal test has a
  fixture twin that passes.
- Commit messages and pull request bodies describe the behaviour that
  changed and carry no attribution lines.

## Before every push

```sh
sh tests/rule-groups.sh
sh tests/repo-standards.sh
shellcheck bin/rule-groups tests/rule-groups.sh tests/repo-standards.sh
```

filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler filler
