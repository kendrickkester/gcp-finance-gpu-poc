#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../poc2_cuda_blackscholes"
./build/black_scholes --n 20000000 --iters 20 --kernel naive
./build/black_scholes --n 20000000 --iters 20 --kernel opt