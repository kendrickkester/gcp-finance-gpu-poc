#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_ZIP="${ROOT_DIR}/gpu_finance_accel_gcp_kit_useast4.zip"
rm -f "${OUT_ZIP}"
(cd "${ROOT_DIR}" && zip -r "${OUT_ZIP}" . -x "artifacts/*" -x "*.zip")
echo "Wrote ${OUT_ZIP}"