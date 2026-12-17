---
name: prepare-focused-pr
description: Prepare a PR from completed local work by selecting the changes needed for the requested outcome and writing or revising the title and description for maintainers.
---

# Prepare Focused PR

Write as the engineer who made the patch to the maintainer reviewing it.

If you are unclear about the task or the problem the user wants solved, ask the user before proceeding. Do not start drafting from a vague understanding or compensate for it with more detail.

Ground the explanation in the user's intended outcome, the final diff, and the verification evidence. Do not mistake an intermediate failure or the investigation history for the task itself.

Before preparing the PR, inspect the branch diff against the target base, along with staged, unstaged, and untracked local changes. From the locally completed solution, submit only the self-contained changes needed to deliver and verify the requested outcome. Include necessary tests and integration changes; exclude unrelated edits and temporary work artifacts. Preserve excluded local work. Do not redo a working solution just to shrink the diff. Make sure verification still applies to the selected changes; otherwise rerun relevant checks or report the gap.

Once the intended outcome is clear, select only the changes needed to deliver or verify it. Group them into local commits by engineering purpose rather than by file or investigation order. Check the final diff against the target base and confirm which verification results apply. Only then draft or revise the PR title and body.

Give each commit one engineering purpose so a maintainer can review it in isolation. Keep related implementation and regression tests together when they serve the same purpose. A single cohesive fix can use a single commit.

Organize Modifications around the problems the final patch solves. For each problem, explain what goes wrong or what capability is missing, then state the chosen solution before listing files. Lead each file entry with its path or symbol and explain what changed there or which behavior its test verifies. When several changes solve one problem together, introduce that problem once and group the files by the part of the solution they implement. Add commit links after the explanation when they help a reviewer navigate.

[SGLang-Omni PR #4838](https://github.com/sgl-project/sglang-omni/pull/4838) illustrates cohesive commits, file-level explanations, and how to report accuracy and benchmark results in the target repository's template. Here is its decoder weight fix rewritten in the order above.

> **Make Ascend normalization use the newly loaded decoder weights**
>
> Drama 3 copies decoder weights directly, bypassing the load hook that updates the `gemma_weight` buffer read by Ascend residual RMSNorm. Refresh the buffer after all decoder weights have been loaded.
>
> - `weights.py` — Walk the decoder's `GemmaRMSNorm` modules and call `refresh_gemma_weight()` on each one.
> - `test_audio_decoder.py` — Check that every decoder norm's `gemma_weight` equals its newly loaded weight plus one.

Use this reasoning spine where it helps:

`problem → why it happens → change → decisive verification`

Read and follow the target repository's PR template and description requirements. For SGLang-Omni, fill in Motivation and Modifications with the actual goal and changes before marking the PR ready for review.

Use these repository headings as a reference. Without a template, use the applicable SGLang-Omni headings in this order. For a small fix, Motivation, Modifications and a short verification result may be enough.

| SGLang-Omni | SGLang main |
|---|---|
| Motivation | Motivation |
| Modifications | Modifications |
| Related Issues | — |
| Accuracy Test | Accuracy Tests |
| Benchmark & Profiling | Speed Tests and Profiling |
| Checklist | Checklist |
| CI | — |
| — | Review and Merge Process |

Link relevant issues or PRs where their relationship is clear. Use a separate Related PRs section if it helps the review. Preserve the target template's checklist and process instructions. Report CI status only from observed results.

Keep required sections. Mark an inapplicable check as N/A where appropriate. For an applicable check that has not run, say what is pending. Include background and test details only where they help a maintainer assess the patch.

1. Lead with the intended outcome and the concrete change that delivers it. For a feature or compatibility PR, state the capability being added. Explain an underlying failure only where it helps the maintainer understand the actual patch.

   Write the title around the main change the PR delivers, naming the affected component and any essential scope.

   Read the target repository's current contribution guidelines and PR title checks. Follow and validate its title format before submitting.

   For example, the [SGLang main repository title check](https://github.com/sgl-project/sglang/blob/main/.github/workflows/pr-title.yml) accepts:

   `[Type] scope: title`

   or

   `[Type] [Hardware] scope: title`

   | Field | Requirement |
   |---|---|
   | Type | Feat, Fix, Refactor, Perf, Doc, Test, CI, Chore, Misc |
   | Hardware | Optional. Use one tag starting with an ASCII letter or digit, followed by ASCII letters, digits, dots, underscores, plus signs or hyphens. |
   | Scope | Required; a module or model name, using ASCII letters, digits and single separators (`.`, `_`, `/`, `-`) between alphanumeric groups |
   | Title | A non-empty, concrete description of the main change |
   | Spacing | One space between fields and after the colon; no leading or trailing whitespace |
   | Revert | GitHub's default `Revert "original title"` format |

   Use uppercase hardware tags such as NPU, AMD, NVIDIA and MI300X, except for the canonical spellings Intel, Apple, Huawei and Ascend.

   Examples:

   - [Fix] attention: Fix KV cache indexing
   - [Fix] [NPU] nemotron-h: Fix cached-state continuation
   - [Feat] [NPU] Ming-Omni-TTS: Enable inference on Ascend NPU

   Follow the actual target repository's rules rather than blindly applying SGLang's format. Keep the title consistent with the final diff and description.

2. Organize the explanation around the original problem, final changes, and supporting evidence.

   Lead each substantive section and each logical change with its main point, followed by the reasons or evidence needed to understand it.

   | Section | What to communicate first |
   |---|---|
   | Motivation | Why the PR is needed and what outcome it aims to deliver |
   | Modifications | The problem and chosen solution, followed by each relevant file's contribution |
   | Related Issues / PRs | The relevant issue or PR and its relationship to this change |
   | Accuracy Test | The main finding supported by the accuracy results |
   | Benchmark & Profiling | The most important performance or profiling finding |
   | Validation (when needed) | Which key behaviors have been verified |

   Do not mechanically introduce each section with "Conclusion:". Express the main point naturally in direct engineering language.

   For example, [SGLang-Omni PR #1720](https://github.com/sgl-project/sglang-omni/pull/1720) reports the following eager-path result:

   "Across two consecutive 50-request passes, live tensor memory grew by 171.5 and 169.7 MiB on the baseline. With autograd disabled in the Talker code predictor, it grew by 1.86 MiB in the first pass and 0 MiB in the second."

   Give the conditions that affect interpretation. Here the service stayed up across passes and measurements followed queue drain and device synchronization. Identify the tested revision when the measurements predate the final diff.

   When supporting data, reproduction commands or environment details are extensive, use collapsible `<details>` sections. Keep key evidence and material limitations visible.

   Include background and implementation details only when needed to understand or assess the patch. Aim for precision, not a target length.

3. Use concrete code entities, ordinary technical verbs, and observed results. Explain prerequisites before relying on them, and explain each necessary point once.

4. Keep investigation history in working notes. Include known issues that affect correctness, applicability, or the merge decision; do not hide them to simplify the narrative.

5. Match claims to evidence. Identify comparison sources and material differences in test conditions when they affect interpretation. Distinguish completed verification from pending checks.

6. State the relevant scope positively. Do not enumerate everything the patch does not change or disclaim claims that were never made.

7. Do not explain what is already self-evident from the code, data, or table. Present the evidence and state its decision-relevant takeaway once.

For multiple independent PRs, treat each as a separate task. Finish understanding the request, analyzing the diff, checking the evidence, drafting, and reviewing one PR before starting the next. Do not substitute one PR's analysis or verification results for another's.

Deliver each PR's proposed title and body in its own Markdown file for user review, unless the user requests another format. Generate a self-contained local HTML preview from the same draft and local commits, with three tabs like a GitHub pull request:

- Conversation: show the proposed title and rendered PR body.
- Commits: list the commits in order and let the user open each commit's diff.
- Files changed: use a compact file tree on the left and show the full PR diff against the target base on the right in a single column, with `-` for removals and `+` for additions.

Use [the local PR review example](../examples/pr-review.html) as the visual reference for the header and file tree, and populate the preview from the current PR’s draft, commits, and diff.

Keep the review files outside the PR diff unless requested. Once the user approves the version shown, push the branch and create or update the PR. If the draft or commits change before publication, refresh the preview for approval.

Before finishing, ask:

Can a maintainer who did not participate in the discussion understand why the change is needed, how the code achieves the intended outcome, and what the verification supports?

Read each Modifications group with the commit links hidden. Before the first file entry, can you identify the problem and the chosen solution? Do the file entries show where to review that solution and any corresponding tests? Revise any group that leaves the reader to reconstruct the answer from the diff.

Remove content that does not help that judgment and supply missing essential evidence. If this review exposes uncertainty about the task itself, ask the user rather than covering it with more prose.

## Optional example: patch scope, commit grouping, and PR sections

In <https://github.com/sgl-project/sglang-omni/pull/3295>, notice how the patch includes only the changes needed to deliver and verify NPU support. The author groups [commits](https://github.com/sgl-project/sglang-omni/pull/3295/commits) by engineering purpose and separates motivation, accuracy, and performance. Use these choices where they fit the current patch and the target repository's template.
