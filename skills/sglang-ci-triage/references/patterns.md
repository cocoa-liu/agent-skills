# SGLang CI Common Failure Patterns

Reference catalog for `sglang-ci-triage`: **Signature -> Investigation -> Typical Root Cause -> Action**.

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
    - High `clip` (e.g., `>0.99`) + degraded `ssim`/`psnr` usually indicates a tiny BF16/FP16 1-ULP trajectory shift (e.g., from GEMM fusion such as merging `wi_0` + `wi_1` into `gate_up_proj`, or changing matmul tiling/accumulation order on a specific backend like Ascend CANN) amplified across many encoder layers and multi-step (especially W8A8 quantized) denoising — **not** broken weight loading.
    - Low `clip` indicates real corruption (wrong weights, broken mask/RoPE/attention, NaN/Inf).
  - Check hardware specificity (H100/B200/GB300/MI35x/Ascend A3) and recent kernel/quant/attention/GEMM commits.
- **Action**: Locate the exact operator change. If it is a real bug, fix the operator; if it is a benign fusion creating a new deterministic trajectory on a specific hardware backend, verify single-layer error & visual quality before refreshing that hardware's GT (avoid adding ad-hoc `is_npu()` / `is_cuda()` workarounds in shared model code).

## 5. Performance Regression (`PerformanceValidationError`)

- **Signature**: `PerformanceValidationError: [performance] Validation failed for 'Stage '...''` where one stage regresses sharply (e.g., 2x–3x) while other stages and E2E remain normal or faster.
- **Investigation**:
  - Compare stage timings against the last 1–2 passing runs on the same image.
  - Check **default config inheritance traps**: e.g., `PipelineConfig.vae_tiling = True` in base config being inherited by a model config (like `MOVAPipelineConfig`) that previously ignored `use_tiling`, until a PR adds a tiling branch to the shared VAE (`AutoencoderKLWan.decode`), unexpectedly forcing spatial-tiled decode on small resolutions.
- **Action**: Fix the unintended default/config inheritance (e.g., explicitly set `vae_tiling: bool = False` in the model's `PipelineConfig`) rather than blindly loosening performance baselines.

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
