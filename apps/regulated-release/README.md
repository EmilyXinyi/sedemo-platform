# regulated-release

**Story:** Every prod change is approved, ticketed and auditable, without slowing teams down.

Pick the prospect's ticketing system, Jira or ServiceNow. Kargo runs the checks, opens the change with the evidence in it, waits for the approval, rolls out one region at a time and updates the change.

## Pipeline

```
Warehouse (image + chart, one Freight)
  → dev       manual  setup form · deploy · smoke test
  → staging   manual  deploy · smoke test
      ├→ change-jira  manual ─┐  release form · checks · rendered diff
      └→ change-snow  manual ─┤  · ticket · approval (Normal only)
                              ↓  either one is enough
        prod-east     auto    policy check · approval on record? · deploy · smoke test
          → prod-west auto    after a 2 minute soak, same steps
            → close-change  auto  update the change · audit event
```

| Beat | What it shows | Where |
|---|---|---|
| Evidence first | Image scan, policy check, CI evidence and secret scan pass before anyone is asked to approve | `change-jira` or `change-snow` |
| Informed approval | The change links the exact manifests that will change in prod | the ticket, and **rendered diff** on the promotion |
| Their tool, their process | The approver never opens Kargo | Jira or ServiceNow |
| No side door | A Freight with no approval on record can't deploy, even if someone approves it by hand in Kargo | `prod-east` |
| Fast lane for routine changes | A Standard change is pre-approved: same checks, same ticket, no wait | change type in the `dev` form |
| Hands off after approval | One region, a soak, then the next | `prod-east`, `prod-west` |
| Break glass | An emergency skips the ticket, needs a second group, and is flagged for review | release type **Emergency** |

## Pre-demo checklist

1. In the [Kargo project](https://kargo.akpdemoapps.link/project/regulated-release), have one Freight verified in staging that isn't in prod yet.
2. Promote it through the change stage you plan to show, up to the waiting approval, to confirm that it passes the checks and that you can approve the ticket. The image scan blocks on CRITICAL CVEs, and an older image can start to fail when a new CVE is published. Then abort the promotion and close the ticket by hand.
3. You are in `sedemo-admin`, which answers both forms. To show break glass, someone in `sedemo-breakglass` is on hand.
4. For a clear rendered diff, prod should run a different image from the one you will release.

## Talk track

1. **One Freight.** Promote it to dev and choose the change type: **Normal** to show the approval, **Standard** to show the fast lane. Then promote it to staging. The image and the chart move together.
2. **Open the change.** Promote to `change-jira` or `change-snow`. Fill in the form: **Planned**, and one line on what changes.
3. **Checks before people.** Watch the checks run. Nobody is asked to approve something that already failed.
4. **The approver's view.** Open the ticket from the promotion. It has the note, the change type and who chose it, the checks that passed and the rendered diff.
5. **Approve.** Jira: move the ticket to **Approved**. ServiceNow: move the change to **Implement**. Kargo notices on its next check and continues.
6. **Prod.** `prod-east` deploys on its own, soaks for 2 minutes, then `prod-west` follows.
7. **The record.** `close-change` updates the change. Open the Freight: who asked, who approved, which change and which checks.

### Optional: a Standard change

Choose **Standard** in dev. The change stage runs the same checks and opens the same ticket, then continues without an approval. In ServiceNow the change comes from the Standard template and moves to Implement on its own. In Jira the ticket is only a record.

The point for the prospect: routine changes don't wait for the approval board, and they are still recorded. Only `sedemo-admin` can choose it, and the ticket and the Freight name who did.

### Optional: no side door

Take a Freight that is only in staging, approve it by hand for `prod-east` in Kargo, and promote it. `prod-east` stops before it deploys anything and records a `prod-release-blocked` audit event.

### Optional: a failed deploy

In the dev form, tick **Fail the prod-west deploy**. `prod-east` succeeds and `prod-west` fails. The Jira ticket gets a comment, or the ServiceNow change moves to Review as unsuccessful. To recover, promote the Freight to dev again without the tick, then to `prod-west`.

### Optional: break glass

Choose **Emergency** in the change stage's form. The change type from dev doesn't matter then. The checks run but only report, someone in `sedemo-breakglass` must authorize it, and an incident is opened in the same system. The Freight is marked `break-glass-review: pending`.

## How it works

The controls are shared tasks in [`kargo-shared/controls/`](/kargo-shared/controls/). The release form and the two gates are local copies in [`kargo/controls.yaml`](kargo/controls.yaml), because the shared ones don't know Standard changes yet. They can go once the shared tasks do.

The dev form writes `change-type` and `change-type-set-by` to the Freight, and the gates read it. If it is missing, the gates treat the change as Normal, so a gap never skips an approval.

The change stage writes its result to the Freight: `prod-release`, `prod-approved-by`, `prod-change` and the rest. Each prod stage passes those values to `controls-record`, which stops a release that nobody approved. Who asked for the change is in `change-requested-by`, because the prod stages promote on their own and `prod-promoted-by` ends up naming Kargo.

The rendered diff compares what `prod-east` runs now with the Freight. `prod-west` uses the same chart and image. The Freight pins the commit and the image, so what was reviewed is what deploys.

The policies in [`policies/`](policies/prod-policies.yaml) are read from `main`, not from the Freight's commit, so a release can't weaken them.

## Making releases

Run [Publish new image](https://github.com/akuity/sedemo-monorepo/actions/workflows/publish-rollouts-app.yml) in `sedemo-monorepo`, or change `chart/` or `env/` and push to `main`. Freight appears within a few minutes, ready to promote to dev. Images with a `-bad` tag are ignored here.

## Shared secrets

| Secret | Used for |
|---|---|
| `jira-access-secret` | Jira tickets |
| `kargo-step-snow` | ServiceNow changes |
| `github-pr-token` | reading CI results from GitHub |

## URLs

- App: `https://regulated-release-{stage}.akpdemoapps.link`, where `{stage}` is `dev`, `staging`, `prod-east` or `prod-west`
- Kargo: <https://kargo.akpdemoapps.link/project/regulated-release>

## Known limitations

- Standard changes in ServiceNow depend on one template in our instance (`standardTemplate` in `kargo/controls.yaml`). If it is deleted, they fail.
- Dev waits for the form, so nothing deploys on its own.
- ServiceNow gets one change for the release, not one change task per region as in `demo-snow`.
- A finished Jira ticket gets a comment and stays in **Approved**.
- Rejecting a ticket doesn't end the wait. Abort the promotion.
- Aborting leaves the ticket open, so close it by hand. Every promotion to a change stage opens a new one.
- `prod-east` promotes the newest approved Freight. To go back to an older one, promote it by hand.
- Each promotion to a change stage leaves a `kargo/promotion/...` branch with the rendered diff. Delete them now and then.
- Each `rollouts-app` build deletes all but the newest five image tags, so an old Freight may no longer deploy.
- Argo CD shows an error for a stage until its first promotion creates its `rendered/regulated-release/{stage}` branch.
