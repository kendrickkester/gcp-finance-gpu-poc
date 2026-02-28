#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../poc2_cuda_blackscholes"
mkdir -p profiles

if ! command -v nsys >/dev/null 2>&1; then
  echo "nsys not found. Run scripts/optional_install_nsight.sh"
  exit 1
fi

echo "==> Nsight Systems profiling (naive)..."
nsys profile -o profiles/nsys_blackscholes_naive --stats=true       ./build/black_scholes --n 20000000 --iters 20 --kernel naive

echo "==> Nsight Systems profiling (opt)..."
nsys profile -o profiles/nsys_blackscholes_opt --stats=true       ./build/black_scholes --n 20000000 --iters 20 --kernel opt