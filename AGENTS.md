# Project Bundeswehr

- Review the entire project for context at the start of every prompt. If `CreateProcessAsUserW failed: 1312` occurs, stop immediately and notify the user.
- Communicate with the user in German. Write repository content, pull requests and issues in English. For questions and analysis, leave files unchanged.
- The active faction is in `bw_fraktion/`. Keep gameplay changes and changes to other mods within the agreed scope. Implement new gameplay features for single-player and multiplayer, including both sides and both host and client roles.
- For each new development task, check the working tree, branch and remote. Update `origin/main` and create a local branch from it. Continue existing tasks on their own branch. Preserve open work and use a separate worktree when needed.
- Develop only in the Git checkout. Preview installation with `./tools/install-faction.ps1 -WhatIf` and reconcile unknown differences in the game folder first.
- Close Defilade before installing with `./tools/install-faction.ps1`. The installer verifies every file with SHA-256 and keeps the previous copy in `Bundeswehr-Backups` in the game directory. Use `-CheckOnly` for a read-only comparison.
- The default game directory is `C:\Program Files (x86)\Steam\steamapps\common\Defilade`. Use `-GameDir` for other installations. Leave original game files unchanged and report file verification separately from gameplay tests.
- Commit, push, open a pull request, merge, publish or build a ZIP only on explicit request.
- Run only the 20 local Godot tests and registry checks (`python tools/tests.py --quick`) for development, pull requests, pushes and version tags. No Defilade installation is required for these checks.
- Set up the hook once per clone as described in the [Git hook guide](CONTRIBUTING.md#git-hook). For the same commit, reuse passed results, resume outstanding tests and retry failed tests only once. Use the summary for successful checks and read only the affected logs on failure. All checks required for the push must pass.
