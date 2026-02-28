#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source .venv/bin/activate

echo "==> Running POC1 benchmark: baseline"
python poc1_pytorch_optimization/src/bench_infer.py --mode baseline --out poc1_pytorch_optimization/results/infer_baseline.json

echo "==> Running POC1 benchmark: amp"
python poc1_pytorch_optimization/src/bench_infer.py --mode amp --out poc1_pytorch_optimization/results/infer_amp.json

echo "==> Running POC1 benchmark: compile"
python poc1_pytorch_optimization/src/bench_infer.py --mode compile --out poc1_pytorch_optimization/results/infer_compile.json

echo "==> Running POC1 benchmark: amp+compile"
python poc1_pytorch_optimization/src/bench_infer.py --mode amp_compile --out poc1_pytorch_optimization/results/infer_amp_compile.json

echo
echo "==> Summary:"
python poc1_pytorch_optimization/src/summarize_results.py poc1_pytorch_optimization/results