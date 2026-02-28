#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../poc2_cuda_blackscholes"
mkdir -p profiles

if ! command -v ncu >/dev/null 2>&1; then
  echo "ncu not found. Run scripts/optional_install_nsight.sh"
  exit 1
fi

echo "==> Nsight Compute profiling (naive)..."
ncu --set speedOfLight --target-processes all       -o profiles/ncu_blackscholes_naive_sol       ./build/black_scholes --n 20000000 --iters 5 --kernel naive

echo "==> Nsight Compute profiling (opt)..."
ncu --set speedOfLight --target-processes all       -o profiles/ncu_blackscholes_opt_sol       ./build/black_scholes --n 20000000 --iters 5 --kernel opt