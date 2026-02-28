#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

echo "==> Installing system deps..."
sudo apt-get update -y
sudo apt-get install -y --no-install-recommends       git ca-certificates curl gnupg       build-essential cmake ninja-build pkg-config       python3 python3-venv python3-dev       unzip zip

echo "==> Setting kernel.perf_event_paranoid=2 (best-effort)..."
sudo sysctl -w kernel.perf_event_paranoid=2 >/dev/null 2>&1 || true

echo "==> Creating venv..."
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip wheel
python -m pip install -r requirements.txt

echo "==> Checking environment..."
bash scripts/check_env.sh || true

echo "==> Ensuring Nsight tools exist (best-effort)..."
bash scripts/optional_install_nsight.sh || true

echo "==> Running POC1 benchmarks..."
bash scripts/run_poc1_all.sh

echo "==> Capturing POC1 traces..."
bash scripts/run_poc1_profile.sh

echo "==> Building POC2..."
bash scripts/build_poc2.sh

echo "==> Running POC2..."
bash scripts/run_poc2.sh

echo "==> Profiling POC2 with Nsight Systems..."
bash scripts/profile_poc2_nsys.sh || true

echo "==> Profiling POC2 with Nsight Compute..."
bash scripts/profile_poc2_ncu.sh || true

echo "==> Packaging artifacts..."
mkdir -p artifacts
TS="$(date +%Y%m%d_%H%M%S)"
OUT_DIR="artifacts/run_${TS}"
mkdir -p "${OUT_DIR}"

cp -r poc1_pytorch_optimization/results "${OUT_DIR}/poc1_results"
cp -r poc1_pytorch_optimization/traces "${OUT_DIR}/poc1_traces" || true
cp -r poc2_cuda_blackscholes/profiles "${OUT_DIR}/poc2_profiles" || true
cp -r poc2_cuda_blackscholes/build "${OUT_DIR}/poc2_build" || true
cp -r blog "${OUT_DIR}/blog_templates"

tar -czf "artifacts/artifacts_${TS}.tar.gz" -C artifacts "run_${TS}"
echo "==> Done. Artifacts at ${OUT_DIR} and artifacts/artifacts_${TS}.tar.gz"