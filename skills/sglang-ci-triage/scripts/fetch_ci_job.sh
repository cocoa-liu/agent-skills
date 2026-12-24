#!/usr/bin/env bash
set -euo pipefail

# Fetch GitHub Actions run metadata and job logs for SGLang CI triage.
#
# Usage:
#   fetch_ci_job.sh "<github_actions_run_or_job_url>"
#
# Supported URLs:
#   https://github.com/<owner>/<repo>/actions/runs/<run_id>/job/<job_id>
#   https://github.com/<owner>/<repo>/actions/runs/<run_id>
#
# Cache directory defaults to /tmp/sglang-ci-triage (override via SGLANG_CI_TRIAGE_DIR).

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <github-actions-run-or-job-url>" >&2
  exit 1
fi

URL="$1"
CACHE_ROOT="${SGLANG_CI_TRIAGE_DIR:-/tmp/sglang-ci-triage}"
LOG_DIR="${CACHE_ROOT}/logs"
mkdir -p "${LOG_DIR}"

REPO="sgl-project/sglang"
RUN_ID=""
JOB_ID=""

if [[ "$URL" =~ github\.com/([^/]+/[^/]+)/actions/runs/([0-9]+)(/job/([0-9]+))? ]]; then
  REPO="${BASH_REMATCH[1]}"
  RUN_ID="${BASH_REMATCH[2]}"
  JOB_ID="${BASH_REMATCH[4]:-}"
else
  echo "Error: cannot parse GitHub Actions URL: $URL" >&2
  exit 1
fi

echo "=== Repo: ${REPO} | Run: ${RUN_ID} | Job: ${JOB_ID:-<none>} ==="

META_FILE="${LOG_DIR}/run-${RUN_ID}.json"
if [[ ! -s "${META_FILE}" ]]; then
  gh run view "${RUN_ID}" --repo "${REPO}" \
    --json databaseId,workflowName,displayTitle,event,headBranch,headSha,status,conclusion,createdAt,updatedAt,url,jobs \
    > "${META_FILE}"
fi

python3 - "${META_FILE}" "${JOB_ID}" <<'PY'
import json, sys

meta_path, target_job_id = sys.argv[1], sys.argv[2]
with open(meta_path, "r", encoding="utf-8") as f:
    data = json.load(f)

print(f"Workflow : {data.get('workflowName')}")
print(f"Title    : {data.get('displayTitle')}")
print(f"Event    : {data.get('event')}")
print(f"Branch   : {data.get('headBranch')}")
print(f"Head SHA : {data.get('headSha')}")
print(f"Status   : {data.get('status')} / Conclusion: {data.get('conclusion')}")
print(f"Created  : {data.get('createdAt')}")
print(f"URL      : {data.get('url')}")

jobs = data.get("jobs") or []
bad = [j for j in jobs if j.get("conclusion") in ("failure", "cancelled", "timed_out")]
print(f"\nNon-success jobs ({len(bad)} / {len(jobs)}):")
for j in bad:
    mark = " <-- TARGET" if target_job_id and str(j.get("databaseId")) == target_job_id else ""
    print(f"  - [{j.get('conclusion')}] {j.get('name')} (id={j.get('databaseId')}){mark}")
    for s in j.get("steps") or []:
        if s.get("conclusion") in ("failure", "cancelled", "timed_out"):
            print(f"      step failed: {s.get('name')} ({s.get('conclusion')})")

if target_job_id:
    found = [j for j in jobs if str(j.get("databaseId")) == target_job_id]
    if found:
        j = found[0]
        print(f"\nTarget job detail: {j.get('name')} | conclusion={j.get('conclusion')} | started={j.get('startedAt')} | completed={j.get('completedAt')}")
        print(f"  url: {j.get('url')}")
    else:
        print(f"\nWarning: job {target_job_id} not found in run metadata.")
PY

if [[ -n "${JOB_ID}" ]]; then
  LOG_FILE="${LOG_DIR}/run-${RUN_ID}-job-${JOB_ID}.log"
  if [[ ! -s "${LOG_FILE}" ]]; then
    echo ""
    echo "Fetching log for job ${JOB_ID} -> ${LOG_FILE} ..."
    gh run view "${RUN_ID}" --repo "${REPO}" --job "${JOB_ID}" --log > "${LOG_FILE}" 2>&1 || true
    if [[ ! -s "${LOG_FILE}" ]]; then
      echo "Fallback to gh api repos/${REPO}/actions/jobs/${JOB_ID}/logs ..."
      gh api "repos/${REPO}/actions/jobs/${JOB_ID}/logs" > "${LOG_FILE}" 2>&1 || true
    fi
  else
    echo ""
    echo "Using cached log: ${LOG_FILE}"
  fi

  LINE_COUNT="$(wc -l < "${LOG_FILE}")"
  echo "Log lines: ${LINE_COUNT}"
  echo ""
  echo "=== Runner / Env Highlights ==="
  grep -E "Runner name|Machine name|NVIDIA-SMI|Driver Version|CUDA Version|NPU_.*IMAGE|huawei\.com/ascend|torch==|torch_npu|triton[-_]ascend|sgl[-_]kernel|flashinfer|rocm" "${LOG_FILE}" | head -n 25 || true

  echo ""
  echo "=== Fail-fast / Root Cause Highlights ==="
  grep -E "Fail-fast: skipping|Process completed with exit code|AssertionError|PerformanceValidationError|\[Consistency Check\].*FAILED|FAILED |ERROR:|TimeoutExpired|OutOfMemoryError|CUDA out of memory|Traceback \(most recent call last\)|##\[error\]" "${LOG_FILE}" | tail -n 60 || true
fi
