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
| REPO-6 | design | DOCS.md exists at the repository's root and indexes its docs tree, with one line for each doc it links that says what the doc covers, and AGENTS.md at the root links to it. |
| REPO-7 | size | Each file named DOCS.md holds at most 400 words. |
| REPO-8 | size | Each doc of the docs tree holds at most the words of its level: DOCS.md is level 1 (400 words), `docs/<a>.md` level 2 (800), `docs/<a>/<b>.md` level 3 (1,600) and `docs/<a>/<b>/<c>.md` level 4 (3,200). A folder's `README.md` counts at the folder's level, so `docs/<a>/README.md` is level 2. A doc at level 5 or deeper fails. The tree's docs are DOCS.md and the Markdown files under `docs/`, leaving out `docs/reference/` and `docs/commands.md`, which hold docs generated from code, and `docs/decisions/`, which holds decision records. |
| REPO-9 | design | A chain of relative Markdown links from DOCS.md reaches each doc of the docs tree, and every relative link in those docs leads to a file that exists. |
