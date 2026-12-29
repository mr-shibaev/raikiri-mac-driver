---
name: push
description: Rules for pushing in raikiri-mac-driver. Use before any git push or tag push in this repository - CI runs on a runner on this Mac that must be started before the push and stopped after the run is green.
---

# Pushing

CI (`.github/workflows/ci.yml`) runs on a self-hosted GitHub Actions runner on this Mac. It is
kept stopped while nothing needs it. Without it a run waits in GitHub's queue forever.

Push only when the user asks for it in the current message. Then:

1. Start the runner: `make github-runner-start`. Check that GitHub sees it:
   `gh api repos/mr-shibaev/raikiri-mac-driver/actions/runners --jq '.runners[] | "\(.name) \(.status)"'`
   must say `mac online`.
2. Push.
3. Wait for the run of the pushed commit: take its id from
   `gh run list --branch <branch> --limit 1 --json databaseId,headSha,status`, then
   `gh run watch <id> --exit-status`. A pushed tag starts a run of its own: wait for that one
   too.
4. Green: stop the runner with `make github-runner-stop` and check that the same `gh api` call
   says `mac offline`.
5. Red: report the failure with its log (`gh run view <id> --log-failed`) and leave the runner
   running for the fix's run. Stop it once a run is green or the user says to.

Never loosen the repository's approval for workflow runs from outside contributors: a job runs
under the user's account on this Mac.
