# repo-baseline

A template for repositories where AI agents write, review and merge pull requests.
It copies files only. Repository settings are applied by `New-RepoBaseline.ps1`.

## New repository

With the GitHub CLI signed in as the owner, run this from a clone of this template:

```powershell
.\New-RepoBaseline.ps1 -Repo <name> -Create
```

It creates a private repository (add `-Public` for a public one) and applies the settings. The agent's
first pull request then describes the project and fills in the `test` job, which fails until it does.
See "First pull request" in `AGENTS.md`.

Changes to this template go through a pull request, like any other repository.

## What you get

- Agent rules (`AGENTS.md`): iterate in draft, merge when checks and review pass, and ask the owner
  before merging sensitive changes.
- `copilot-review`: a check that passes once Copilot has reviewed the latest commit. No approval needed.
  Comment threads must be resolved before merging.
- `security`: a secret scan of the full history.
- `test`: fails until the project adds its build and tests.
- Settings: squash merge only, Dependabot alerts, branch rulesets. Public repositories also get secret
  scanning, push protection, private vulnerability reporting and CodeQL.

## Limits

- The owner confirmation for sensitive changes is an instruction, not something GitHub enforces.
- A pull request can change the workflows that check it.
- If Copilot cannot review any file in a pull request, `copilot-review` fails until the rule is relaxed.
- Rulesets on private repositories need a paid GitHub plan.
- Dependabot does not update the pinned secret scanner version.
