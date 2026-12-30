# Agent instructions

## Common rules

The sections under "This repository" may be stricter than these rules.

### Delivery
- Work on a feature branch and deliver through a pull request. Never push to `main`.
- Keep the change focused and preserve unrelated work.
- Add or update tests when behavior changes. Never weaken, skip or delete a test to make a check pass.
- Report only the checks you ran, and say what you did not. If you are blocked, name the blocker.
- Never commit secrets, credentials or personal data.

### Code review
- Iterate in draft. Mark the pull request ready before expecting a Copilot review, then wait for its review
  of the latest commit. If none arrives, say so.
- Check every comment against the code. Do not apply suggestions blindly.
- Fix valid findings. For a rejected finding, reply with the reason.
- Resolve a thread only after the fix is pushed or the reason is posted. Leave it open if the owner must decide.
- Never approve your own work or bypass branch protection.
- A reply saying the change could not be reviewed is not a review.

### Merging
- Merge only when checks pass, the latest commit is reviewed, threads are resolved and the merge rule below allows it.
- Always get the owner's confirmation before merging changes to workflows, Dependabot, agent instructions,
  security tooling, deploy or release code, or code that handles tokens or secrets.
- Get the owner's confirmation before merging a major version update of a dependency.

### Loop limits
- After three failed attempts at the same fix, stop and report the blocker.
- Verify behavior end to end before saying it works.
- Never remove or edit a test to make it pass.

### Workflows
- Default to `permissions: contents: read`; widen per job only as needed.
- Do not use `pull_request_target`.
- Pin actions to a full commit SHA.

## This repository

**Merge rule:** an implementation request includes merging; don't wait to be asked. Sensitive changes above still need confirmation.

<!-- Add: what this project is, how to set it up and test it, and what agents must not run. -->

### First pull request

Until "This repository" describes the project, the first pull request must:

1. Run `.\New-RepoBaseline.ps1 -Repo <name> -WhatIf`, show the owner the output, and run it without
   `-WhatIf` once the owner agrees. If this session cannot change repository settings, give the owner
   both commands instead, and say in the pull request that the settings are not applied yet.
2. Describe the project under "This repository".
3. Replace the placeholder step in `.github/workflows/test.yml` with its build and tests.
4. Add its ecosystem to `.github/dependabot.yml`.

Then delete this section.
