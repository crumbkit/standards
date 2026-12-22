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
| REPO-6 | design | DOCS.md at the repository's root is the index of its docs tree, with one line for each doc whose parent it is under REPO-9 that says what the doc covers, and AGENTS.md at the root links to it. |
| REPO-7 | size | Each file named DOCS.md holds at most 400 words. |
| REPO-8 | size | Each Markdown file under `docs/` holds at most the words its depth allows: 800 for `docs/<a>.md`, 1,600 for `docs/<a>/<b>.md` and 3,200 for `docs/<a>/<b>/<c>.md`. No Markdown file sits deeper. A folder's `README.md` counts at the folder's own depth, so `docs/<a>/README.md` holds at most 800 words. Files under `docs/reference/`, and `docs/commands.md`, hold docs generated from code and are exempt. |
| REPO-9 | design | Each Markdown file under `docs/` is linked from its parent, so a reader reaches every doc from DOCS.md. DOCS.md is the parent of each file directly in `docs/`. The parent of a file in a folder below `docs/` is the folder's `README.md`, or else the file beside the folder that has the folder's name and `.md`. A folder's `README.md` is linked from the parent the folder would have as a file. REPO-8's exempt files are exempt here too. |
