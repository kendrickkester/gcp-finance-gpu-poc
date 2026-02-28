#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CFG="${ROOT_DIR}/gcp/config.env"
[[ -f "${CFG}" ]] || { echo "Missing ${CFG}"; exit 1; }
# shellcheck disable=SC1090
source "${CFG}"

if [[ $# -ne 1 ]]; then
  echo "Usage: bash gcp/delete_instance.sh <INSTANCE_NAME>"
  exit 2
fi
INSTANCE_NAME="$1"

gcloud config set project "${PROJECT_ID}" >/dev/null
gcloud compute instances delete "${INSTANCE_NAME}" --zone "${ZONE}"