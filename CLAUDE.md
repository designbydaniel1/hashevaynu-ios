# Notes for working on this repo

## GitHub Actions minutes (read before adding or running workflows)
In December 2026 this account ran out of GitHub Actions minutes in the first week and every
workflow stopped ("recent account payments have failed or your spending limit needs to be
increased"). Causes: about 900 minutes of Mac builds in a week (Mac minutes count 10x against
a private repo's free allowance) plus a sync job every 30 minutes. The repo was made public
afterwards: GitHub's standard runners are free for public repos.

Rules for this repo, and for new projects of the same owner:
- **Mac builds run only by hand** (`workflow_dispatch`), never on every push. Start one when a
  change needs checking, not after each commit. Batch changes, then build once.
- **Screenshots are opt-in** (the `screenshots` input of Build iOS app). They add minutes per run.
- **Scheduled jobs: every 2 hours or slower** unless there's a real need. Each run is billed as at
  least a full minute, so a job every 30 minutes uses ~1,400 minutes a month on its own.
- **Private repo?** Expect Mac builds to use up the free allowance fast. Either make the repo public,
  or set an Actions budget above $0 in github.com/settings/billing before relying on CI.
- If a run fails in seconds with a billing message, it's the allowance or budget, not the code.
