# MOVA 360p — shared decoder change on Ascend

The scheduled [A3 job](https://github.com/sgl-project/sglang/actions/runs/51427093950/job/158913478829) failed `mova_360p_ti2va_2npu`. The decode stage took 991.86 ms against 939.21 ms, up from 362.63 ms in the [previous pass](https://github.com/sgl-project/sglang/actions/runs/51283705614). End-to-end latency was within budget.

[PR #60901](https://github.com/sgl-project/sglang/pull/60901) aimed to reduce memory pressure for Wan2.2. MOVA also calls [the shared cached decoder](https://github.com/sgl-project/sglang/blob/491a8120f8/python/sglang/multimodal_gen/runtime/models/vaes/wanvae.py#L2199).

| Ascend 360p | Before #60901 | Failing revision | [Proposed #61194](https://github.com/sgl-project/sglang/pull/61194) |
|---|---|---|---|
| Pipeline tiling default | True | True | False |
| Cached decode | Whole frame | Spatial tiles | Whole frame expected |

**L2** — the inherited flag enables tiling. The new guard checks either spatial dimension against the tile limit. A 44 × 80 latent with 32 × 32 tiles and stride 24 implies eight serial regions. The logs do not establish each cost's contribution or an NPU kernel defect.

The proposed default affects both CI and production Ascend 360p. Non-NPU and 720p callers retain their defaults. Explicit tiling can reduce peak memory. Compare stage latency, peak HBM and visual quality on the same hardware before claiming recovery.
