# CI triage — <workflow> / <run and attempt>

## Run summary

Link the run and root jobs. Record event, branch, PR if applicable, tested SHA, runner, devices, image and relevant versions. List gate decisions and downstream cancellations separately. If execution stopped at a gate, give the evidence and next action and end here.

## <Test node ID> — <category> / <upstream status>

Repeat this section for each independent failure. Omit inapplicable rows. Mark missing evidence as unknown.

### Observations

| Run/job link | Tested SHA | Hardware and environment differences | Metric or error | Limit | Outcome |
|---|---|---|---|---|---|
| Last comparable pass | | | | | |
| First observed failure | | | | | |

Quote the decisive error line. Record the regression window, suspect PR and SHA, and file/line links pinned to the tested revision. Explain the upstream change's purpose.

### Cause and confidence

| Claim | Level (L1–L4) | Supporting evidence | Remaining uncertainty |
|---|---|---|---|
| | | | |

For code regressions trace the effective runtime path. Distinguish observed metrics from estimates.

| Behavior | Last good | Failing | Proposed or landed fix |
|---|---|---|---|
| Config, overrides and guards | | | |
| Execution path and metric | | | |

### Current upstream and scope

Record official main SHA, follow-up commits, open fixes and latest comparable test result. Explain the recommended action given that status.

| Platform / model / resolution | CI and production behavior before → after | Overrides | Latency, memory and quality trade-offs |
|---|---|---|---|
| | | | |

### Conclusion and next action

State what the evidence supports, any measured results, and the smallest check that would resolve the remaining uncertainty.
