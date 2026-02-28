#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source .venv/bin/activate

STAMP="$(date +%Y%m%d_%H%M%S)"
OUTDIR="poc1_pytorch_optimization/traces/${STAMP}"
mkdir -p "${OUTDIR}"

echo "==> Capturing PyTorch profiler trace (baseline)..."
python poc1_pytorch_optimization/src/profile_infer.py --mode baseline --trace-dir "${OUTDIR}/baseline"

echo "==> Capturing PyTorch profiler trace (amp+compile)..."
python poc1_pytorch_optimization/src/profile_infer.py --mode amp_compile --trace-dir "${OUTDIR}/amp_compile"

echo "Traces written to: ${OUTDIR}"