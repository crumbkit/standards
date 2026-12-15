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
