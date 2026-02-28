#!/usr/bin/env bash
set -euo pipefail

echo "== GPU =="
command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi || echo "nvidia-smi not found"

echo
echo "== CUDA =="
command -v nvcc >/dev/null 2>&1 && nvcc --version || echo "nvcc not found (CUDA toolkit missing?)"

echo
echo "== Nsight (optional) =="
command -v nsys >/dev/null 2>&1 && nsys --version || echo "nsys not found (Nsight Systems CLI missing)"
command -v ncu  >/dev/null 2>&1 && ncu  --version || echo "ncu not found (Nsight Compute CLI missing)"

echo
echo "== Python / Torch =="
python3 - <<'PY'
import sys
print("python:", sys.version)
try:
    import torch
    print("torch:", torch.__version__)
    print("torch cuda:", torch.version.cuda)
    print("cuda available:", torch.cuda.is_available())
    if torch.cuda.is_available():
        print("gpu:", torch.cuda.get_device_name(0))
except Exception as e:
    print("torch import failed:", e)
PY