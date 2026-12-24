# SGLang CI Common Failure Patterns

Reference catalog for `sglang-ci-triage`: **Signature -> Investigation -> Typical Root Cause -> Action**.

## 0. Workflow gates and execution state

Read both status and conclusion. Check the actual workflow revision, attempt, PR head and prerequisite jobs before assigning a cause.

| Observation | Evidence and action |
|---|---|
| `action_required` | Inspect the Actions banner for fork approval. If confirmed, identify the maintainer approval needed for this run. |
| `skipped` or finish-only failure | Inspect gate outputs, draft status, required labels, head approval, rebase and path filters. Distinguish intentional opt-out from fail-fast. |
| `queued`, `waiting`, `pending`, `in_progress` | Check runner availability, concurrency, environment approval and last progress. Recheck before diagnosing a timeout. |
| `startup_failure` or `stale` | Inspect workflow annotations and newer attempts for the same head. |
| `cancelled` | Check for superseding runs, manual cancellation or a sibling failure. |

Example: [Lint run 51540826141](https://github.com/sgl-project/sglang/actions/runs/51540826141) reported `action_required` when inspected. Local formatter results and remote execution status are separate evidence.

## 1. Fail-Fast Cascade (Not the Real Root Cause)

- **Signature**: `Fail-fast: skipping -- root cause job(s): ...`, `wait-for-base-a` / `wait-for-base-b` failure, or `*-finish` failing on `Check all dependent job statuses`.
- **Investigation**: Parse the `root cause job(s)` name or inspect `gh run view <RUN_ID> --json jobs` to jump to the actual failing job ID.
- **Action**: Always triage the root-cause job, never stop at a cascade victim.

## 2. Timeout / Hang

- **Signature**: `The action ... has timed out`, `TimeoutExpired`, long silence from worker processes, NCCL/HCCL collective hang, server startup health-check timeout.
- **Investigation**:
  - Distinguish **slow startup** (weight download, `torch.compile`, CUDA/ACL graph capture) from **runtime deadlock/hang**.
  - Compare per-stage timings against the last passing run of the same suite.
  - Check for leaked GPU/NPU processes or port collisions.
- **Action**: For legitimate runtime growth, split shards or adjust `timeout_per_file`; for hangs, inspect rank state divergence (see `.agents/skills/debug-distributed-hang/SKILL.md`).

## 3. VRAM / Host RAM OOM

- **Signature**: `CUDA out of memory`, `NPU out of memory`, `OutOfMemoryError`, `exit code 137`, `Killed`.
- **Investigation**: Check whether memory usage regressed in a recent commit, whether `mem_fraction_static` / KV pool / residency defaults changed, or whether the runner has smaller memory than usual.
- **Action**: Separate code memory regression from runner spec mismatch or residual processes.

## 4. Accuracy / Logprobs / KL / Diffusion Consistency Drift

- **Signature**: `AssertionError` on `kl_div`, `logprobs mismatch`, `max_diff`, `allclose`, or `[Consistency Check] ... FAILED` (`ssim`, `psnr`, `mean_abs_diff`).
- **Investigation**:
  - Record exact numbers vs thresholds and check reproducibility across runs.
  - For **Diffusion Consistency** failures, compare **semantic (`clip`) vs pixel-level (`ssim`, `psnr`, `mean_abs_diff`)**:
    - High CLIP with low SSIM/PSNR establishes semantic similarity alongside pixel drift. Check preprocessing, frame alignment, weight mapping and precision changes. CLIP alone cannot exclude loading errors or quantify ULP differences.
    - Low CLIP warrants checking inputs, weights, masks, attention and nonfinite values. Repeat with fixed seeds and compare the earliest differing tensor before attributing a cause.
    - Report ULP magnitudes only from measured tensors with the dtype and comparison method. Before recommending new GT, confirm expected behavior, repeatability and quality. See [Wan case](cases/wan-umt5-drift.md).
  - Check hardware specificity (H100/B200/GB300/MI35x/Ascend A3) and recent kernel/quant/attention/GEMM commits.
- **Action**: Locate the exact operator change. If it is a real bug, fix the operator; if it is a benign fusion creating a new deterministic trajectory on a specific hardware backend, verify single-layer error & visual quality before refreshing that hardware's GT (avoid adding ad-hoc `is_npu()` / `is_cuda()` workarounds in shared model code).

## 5. Performance Regression (`PerformanceValidationError`)

- **Signature**: `PerformanceValidationError: [performance] Validation failed for 'Stage '...''` where one stage regresses sharply (e.g., 2x–3x) while other stages and E2E remain normal or faster.
- **Investigation**:
  - Compare stage timings against the last 1–2 passing runs on the same image.
  - Check **default config inheritance traps**: e.g., `PipelineConfig.vae_tiling = True` in base config being inherited by a model config (like `MOVAPipelineConfig`) that previously ignored `use_tiling`, until a PR adds a tiling branch to the shared VAE (`AutoencoderKLWan.decode`), unexpectedly forcing spatial-tiled decode on small resolutions.
- **Action**: Trace the effective flag through model selection and CLI overrides. Compare the scope of any proposed change across hardware and resolutions before selecting a default. See [MOVA case](cases/mova-vae-tiling.md).

## 6. Env / Dependency Drift

- **Signature**: `ImportError`, `AttributeError`, `TypeError: unexpected keyword argument`, unexpected package/CANN/CUDA/triton version.
- **Investigation**: Diff container image tags and installed package versions (`torch`, `torch_npu`, `transformers`, `diffusers`, `sgl-kernel`, `flashinfer`, `triton-ascend`) between the failing job and the last passing job.
- **Action**: Identify unpinned dependencies or stale CI images.

## 7. Infra / Network / Download Flake

- **Signature**: `ConnectionResetError`, `ReadTimeout`, HuggingFace/ModelScope `429`/`5xx`, Docker pull failure, GitHub API rate limit, runner disconnected.
- **Investigation**: Verify the failure occurred during setup/download/container init and is unrelated to code changes.
- **Action**: Classify as `Infra / Network` and recommend rerun; escalate to infra if recurring.

## 8. Useful Diagnostic Commands

```bash
# List recent main runs for a workflow
gh run list --repo sgl-project/sglang --workflow="<WORKFLOW_NAME>" --branch main --limit 15 \
  --json databaseId,conclusion,createdAt,headSha,event

# Find a specific job's conclusion and ID across runs
gh run view <RUN_ID> --repo sgl-project/sglang --json jobs \
  --jq '.jobs[] | select(.name | contains("<JOB_SUBSTR>")) | "\(.conclusion) | \(.name) | \(.databaseId)"'

# Directly download raw job log (reliable fallback when `gh run view --log` is empty)
gh api repos/sgl-project/sglang/actions/jobs/<JOB_ID>/logs > /tmp/job-<JOB_ID>.log

# Inspect suspect commits in a regression window
git fetch origin main --quiet
git log --oneline <LAST_PASS_SHA>..<FIRST_FAIL_SHA> -- <relevant_paths>
```
