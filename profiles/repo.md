# repo

The rules of the standard `repo-standards`, which every crumbkit repository
can adopt whatever its language. [adoption.md](../adoption.md) says how.

| ID | Group | Rule |
| --- | --- | --- |
| REPO-1 | size | Each file named AGENTS.md holds at most 200 words. |
| REPO-2 | dependencies | `.github/dependabot.yml` has an `updates` entry for every package ecosystem that the repository's tracked files imply, in every directory where they imply it. `profiles/dependabot.toml` lists the files that imply each ecosystem. |
| REPO-3 | dependencies | Every `updates` entry looks for version updates weekly, proposes a release only once it is 7 days old (`cooldown: default-days: 7`), and puts all of its version updates in one group whose `patterns` is `["*"]`. Each ecosystem then opens at most one version-update pull request a week. |
| REPO-4 | dependencies | Dependabot alerts and Dependabot security updates are turned on in the repository's settings. Every entry whose ecosystem GitHub offers security updates for has one group with `applies-to: security-updates` and `patterns: ["*"]`, so an ecosystem's security fixes arrive together in one pull request as soon as an alert is raised. |
| REPO-5 | dependencies | A security-update pull request is merged only once the release it moves to has been published for at least 24 hours. |
| REPO-6 | design | Withdrawn. A mandatory four-level DOCS.md tree added documentation ceremony without catching defects; keep a plain README.md and `docs/` where a repository needs them. |
| REPO-7 | size | Withdrawn. DOCS.md is no longer required (REPO-6). |
| REPO-8 | size | Withdrawn. Per-level documentation word budgets are no longer required (REPO-6). |
| REPO-9 | design | Withdrawn. DOCS.md link-tree verification is no longer required (REPO-6). |
| REPO-10 | security | Every secret that the repository uses or stores has a record in `secrets.toml`, even when nothing uses it any more. Two kinds need no record: a credential that a platform issues for one job and that expires by itself, such as `GITHUB_TOKEN`, and a secret that the users of the repository's software supply. A secret is any confidential value, such as a token, a password, an API key or a private key, even when it gives no access. A new secret gets its record before it is created. The record gives the secret's reason (what needs it, and what stops working without it), its scope (what it can do, where it is stored and what reads it) and its lifecycle (who owns it, where it comes from, when it expires, and how it is created, replaced, revoked and removed). The record never holds the value. When repositories share a secret, one of them holds the full record and the others point to it. |
| REPO-11 | security | Withdrawn. Requiring a tracked rotation script for every stored secret added boilerplate for small repositories; REPO-10 keeps the secret inventory and lifecycle record. |
| REPO-12 | size | Withdrawn. A 400-line per-file ratchet fragmented codebases into hundreds of tiny modules; language standards such as rust-standards BASE-21 set a higher, exceptionable file-size ceiling instead. |
