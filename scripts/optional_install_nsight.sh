#!/usr/bin/env bash
set -euo pipefail

if command -v nsys >/dev/null 2>&1 && command -v ncu >/dev/null 2>&1; then
  echo "Nsight already present: nsys and ncu found."
  exit 0
fi

echo "Installing Nsight Systems CLI and Nsight Compute from NVIDIA repositories..."
sudo apt-get update -y
sudo apt-get install -y --no-install-recommends ca-certificates curl gnupg

curl -fsSL https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2204/x86_64/3bf863cc.pub       | sudo gpg --dearmor -o /usr/share/keyrings/nvidia-cuda.gpg

echo "deb [signed-by=/usr/share/keyrings/nvidia-cuda.gpg] https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2204/x86_64/ /"       | sudo tee /etc/apt/sources.list.d/nvidia-cuda-ubuntu2204.list >/dev/null

echo "deb [signed-by=/usr/share/keyrings/nvidia-cuda.gpg] https://developer.download.nvidia.com/devtools/repos/ubuntu2204/x86_64/ /"       | sudo tee /etc/apt/sources.list.d/nvidia-devtools-ubuntu2204.list >/dev/null

sudo apt-get update -y
sudo apt-get install -y nsight-systems-cli nsight-compute || {
  echo "Nsight install failed. You may already have Nsight under /usr/local/cuda/bin."
  exit 1
}

echo "Installed:"
nsys --version || true
ncu --version || true