#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../poc2_cuda_blackscholes"
mkdir -p build
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CUDA_ARCHITECTURES=89
cmake --build build -j
echo "Built: poc2_cuda_blackscholes/build/black_scholes"