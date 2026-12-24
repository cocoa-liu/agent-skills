---
name: sglang-ci-triage
description: >-
  Triage and root-cause analyze GitHub Actions CI failures in sgl-project/sglang
  (NVIDIA GPU, AMD ROCm, and Ascend NPU). Use when given a GitHub Actions run or
  job URL, or asked to investigate why a PR check, extra test, or nightly CI job
  failed, distinguish root-cause vs fail-fast cascades, bisect main regressions,
  and locate offending commits and code with minimal fix recommendations.
---

# SGLang CI Failure Triage

Given a GitHub Actions URL (`.../actions/runs/<RUN_ID>/job/<JOB_ID>` or `.../actions/runs/<RUN_ID>`) or a CI failure report for `sgl-project/sglang`, execute the following evidence-driven triage workflow.

## Prerequisites & Workspace Rules

- Requires `gh` CLI authenticated with GitHub and a local `sglang` git checkout (for `git log` / `git show` / source inspection).
- **Read-only by default**: keep the user's git working tree clean; do not edit SGLang source files or leave untracked logs/reports inside the repo unless explicitly requested.
- Logs and metadata are cached outside the repo in `${SGLANG_CI_TRIAGE_DIR:-/tmp/sglang-ci-triage}` so any branch stays clean.
- Avoid pasting huge raw logs in the final reply; quote only the exact failure signature and key metrics/lines.

## Standard 6-Step Triage Workflow

### Step 1: Fetch Run / Job Metadata and Logs

Run the bundled fetch script located next to this skill (`scripts/fetch_ci_job.sh`):

```bash
<skill_dir>/scripts/fetch_ci_job.sh "<GITHUB_ACTIONS_URL>"
```

Record:
- `event` (`pull_request_target` / `schedule` / `workflow_dispatch` / `push`), `headBranch`, `headSha`, workflow name, PR number (if applicable).
- Non-success jobs and which step failed.
- Runner name, hardware (GPU/NPU model), Docker image tag, driver/CUDA/CANN, `torch`/`torch_npu`/`triton`/`sgl-kernel`/`flashinfer` versions.

> Note: `fetch_ci_job.sh` automatically falls back from `gh run view --job --log` to `gh api repos/<repo>/actions/jobs/<job_id>/logs` when the former returns empty output (common on some self-hosted / Ascend NPU runners).

Before reading failure logs, check the run and job status for the requested attempt. For `action_required`, skipped jobs, queued work or a failed finish job with no executed tests, consult [gate diagnostics](references/patterns.md#0-workflow-gates-and-execution-state). Report the blocker and who can resolve it. Continue investigating any independent executed failures. Record the SHA actually checked out by the test, especially for `pull_request_target`.

### Step 2: Separate Root Cause from Fail-Fast Cascades

SGLang CI has 4 fail-fast layers (consult `.agents/skills/ci-workflow-guide/SKILL.md` if present):
1. **Method -> file**: unittest `-f` stops on first failure in a file (note: `multimodal_gen` pytest suites run without `-x`, so multiple cases in one file can fail independently).
2. **File -> suite**: non-scheduled runs stop on first failing file.
3. **Job -> job**: `check-pr-test-health` exits early with `Fail-fast: skipping -- root cause job(s): ...`.
4. **Stage -> stage**: `wait-for-base-a` / `wait-for-base-b` or `*-finish` fails/skips downstream jobs.

If the target URL points to a cascade victim (layer 3/4), immediately fetch and analyze the root-cause job(s) instead.

### Step 3: Extract Exact Failure Signatures

Locate every distinct failing test case in the log (a single job may have multiple independent failures):
- Exact test node ID (e.g., `test/.../test_foo.py::TestCls::test_bar[param]`).
- Failure type:
  - Assertion / numerical accuracy / KL / Diffusion Consistency (`clip`, `ssim`, `psnr`, `mean_abs_diff`)
  - Performance regression (`PerformanceValidationError`, stage timing vs baseline & limit)
  - Exception / Traceback (import error, CUDA/NPU kernel error, collective/HCCL/NCCL error)
  - Timeout / Hang (`timeout_per_file`, health check timeout, rank divergence)
  - OOM (`CUDA out of memory`, `OutOfMemoryError`, exit code 137 / `Killed`)
  - Env / dependency drift or Infra / network flake
- Preserve exact numbers, thresholds, error codes, and ~30 lines of context around the failure.

### Step 4: Compare History & Classify Root Cause

Choose the attribution path by `event`:

- **PR Run (`pull_request` / `pull_request_target`)**:
  1. Check whether failing tests/modules overlap with the PR diff (`gh pr diff <PR>`).
  2. If unclear, check recent `main` scheduled runs of the same workflow to see if `main` is already failing with the same signature.
  3. Compare runner hardware / image / package versions against the last passing run.
- **Scheduled / Main Run (`schedule` / `workflow_dispatch` / `push`)**:
  1. List recent runs of the same workflow on `main`:
     ```bash
     gh run list --repo sgl-project/sglang --workflow="<WORKFLOW_NAME>" --branch main --limit 15 \
       --json databaseId,conclusion,createdAt,headSha,event
     ```
  2. Find the tightest `LAST_PASS_SHA..FIRST_FAIL_SHA` window for the specific failing job (not just overall run conclusion).
  3. Fetch the last passing job's log and compare runner, Docker image, key metrics (stage latency, SSIM/KL, memory) against the failing job.
  4. Inspect commits in the window (run `git fetch origin main --quiet` first if needed):
     ```bash
     git log --oneline <LAST_PASS_SHA>..<FIRST_FAIL_SHA> -- <relevant_paths>
     ```
     Also check full `git log --oneline <LAST_PASS_SHA>..<FIRST_FAIL_SHA>` if the regression could come from shared infra/layers.

For each executed failure, choose the best supported category independently. Use `Unresolved` when evidence is insufficient. Record gates separately.
1. `PR Regression` — introduced by the PR itself
2. `Main Regression` — introduced by a commit already merged to `main`
3. `Hardware / Runner Specific` — triggered only on specific GPU/NPU architecture, runner host, or driver
4. `Flaky / Nondeterministic` — concurrency, port conflict, timing, or borderline threshold
5. `Env / Dependency Drift` — container image or third-party package version change
6. `Infra / Network` — image pull, HF/ModelScope download failure, runner offline, API limit

Consult `references/patterns.md` for known failure patterns and diagnostic shortcuts.

### Step 5: Verify the failing path and current upstream state

Use the tested SHA for the historical diagnosis. Before recommending a fix, resolve the current official main SHA with `gh api repos/sgl-project/sglang/commits/main --jq .sha`. Inspect subsequent changes to the relevant files, reverts, and open/merged PRs or issues mentioning the suspect PR, symbol or test. For a main regression, check ancestry before using `git log <FAIL_SHA>..<MAIN_SHA> -- <paths>`. For a diverged PR compare its merge base, tested head and current main separately. Check whether the same case actually ran on comparable hardware after a change.

Record one upstream status per case with a SHA or link:
- `OPEN` — current evidence reproduces the failure.
- `FIX_IN_PROGRESS` — an open PR addresses the same failure.
- `REVERTED_PENDING_VERIFY` or `FIX_PENDING_VERIFY` — relevant change reverted or patched, comparable rerun pending.
- `FIXED_UPSTREAM` — landed change and a passing comparable case confirmed.
- `UNKNOWN` — missing history, unavailable upstream, or ambiguous match. State the missing evidence.

For each causal claim, use the highest supported evidence level:
- **L1 Suspected** — signature or timing suggests a candidate.
- **L2 Code verified** — source confirms the conditional path given the recorded configuration.
- **L3 Reproduced** — a comparable run reproduces the symptom.
- **L4 Confirmed** — a controlled comparison isolates the change causing it.

A reproduced symptom can still have an L1 cause. A combined revert cannot isolate one commit.

Inspect suspect diffs with `git show <SHA>` and source at the tested revision with `git show <TESTED_SHA>:<path>`.
- Trace the exact execution path on the target hardware (note platform guards like `current_platform.is_cuda()`, default config inheritance, and quantization/precision flags).
- Distinguish **product bug**, **unintended default/config side effect**, **verified numerical shift that may warrant a GT refresh**, **test fragility**, and **CI resource/timeout misconfiguration**.
- For code regressions compare the last good, failing and proposed paths side by side. Trace inherited defaults, runtime overrides, guards, shared components and the upstream optimization's intent. Label projected behavior and unmeasured metrics.
- For shared changes, compare affected hardware, model variants/resolutions, production versus CI, explicit overrides, latency, memory and output quality. Explain which callers need the change and why. Prefer a scoped configuration default when evidence supports that scope.
- For worked examples see [MOVA latency](references/cases/mova-vae-tiling.md) and [Wan consistency](references/cases/wan-umt5-drift.md).

### Step 6: Deliver concise, evidence-driven output

Use [the report template](references/report-template.md) for saved reports. In chat, summarize the run and each independent failure with its signature, historical comparison, category, evidence level, suspect SHA/PR, source paths and lines, upstream status and next action. Include the path comparison and impact assessment for code regressions. For a blocked workflow give the gate evidence and next action only.

When asked to save a report, use the requested location or `${SGLANG_CI_TRIAGE_DIR:-/tmp/sglang-ci-triage}/reports/<run_id>-<job_id>.md`.

## Related SGLang Repo Skills (Use When Needed)

- `.agents/skills/ci-workflow-guide/SKILL.md`: CI tiers, stages, fail-fast orchestration.
- `.agents/skills/sglang-bisect-ci-regression/SKILL.md`: Deep commit bisection & remote GPU reproduction.
- `.agents/skills/rerun-test/SKILL.md`: Triggering targeted `/rerun-test` PR comments.
- `.agents/skills/babysit-pr-to-pass-ci/SKILL.md`: Ongoing PR CI monitoring and auto-retry loop.
