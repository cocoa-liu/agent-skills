# Wan2.2 W8A8 — pixel drift with high CLIP

In the [same A3 job](https://github.com/sgl-project/sglang/actions/runs/51427093950/job/158913478829), `wan2_2_t2v_14b_w8a8_2npu` had minimum CLIP 0.9930 but minimum SSIM 0.6928 (required 0.92). Diagnose this independently of MOVA latency.

- **L1** — [#60906](https://github.com/sgl-project/sglang/pull/60906) fused UMT5 projections. Different accumulation order is plausible. Frame metrics cannot identify a specific operator or a 1-ULP error.
- **L2** — [#61057](https://github.com/sgl-project/sglang/pull/61057) reverted three changes together. At main `82b32b6a4d` the affected encoder path matched the previous pass. With a comparable rerun pending, record `REVERTED_PENDING_VERIFY` for that snapshot.

Check current main again. If the failure persists, verify weights and frame alignment, hold inputs and seed fixed, and compare embeddings and the first diverging denoising step. Isolate fusion before assigning causality. Require quality and repeatability evidence before updating reference frames.
