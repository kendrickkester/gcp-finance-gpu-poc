\
    #!/usr/bin/env bash
    set -euo pipefail

    ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    CFG="${ROOT_DIR}/gcp/config.env"
    [[ -f "${CFG}" ]] || { echo "Missing ${CFG}"; exit 1; }
    # shellcheck disable=SC1090
    source "${CFG}"

    if [[ $# -ne 1 ]]; then
      echo "Usage: bash gcp/run_on_existing_instance.sh <INSTANCE_NAME>"
      exit 2
    fi
    INSTANCE_NAME="$1"

    command -v gcloud >/dev/null 2>&1 || { echo "gcloud not found."; exit 1; }

    RUN_ID="$(date +%Y%m%d-%H%M%S)"
    KIT_ZIP_LOCAL="${ROOT_DIR}/gpu_finance_accel_gcp_kit_useast4.zip"
    [[ -f "${KIT_ZIP_LOCAL}" ]] || { echo "Missing ${KIT_ZIP_LOCAL}"; exit 1; }

    gcloud config set project "${PROJECT_ID}" >/dev/null

    echo "==> Starting instance (if stopped): ${INSTANCE_NAME}"
    gcloud compute instances start "${INSTANCE_NAME}" --zone "${ZONE}" --quiet || true

    # Ensure bucket exists (best-effort)
    if ! gcloud storage buckets describe "gs://${GCS_BUCKET}" >/dev/null 2>&1; then
      echo "Bucket not found. Creating gs://${GCS_BUCKET}..."
      if ! gcloud storage buckets create "gs://${GCS_BUCKET}" --location="${REGION}" >/dev/null 2>&1; then
        gcloud storage buckets create "gs://${GCS_BUCKET}" --location="US" >/dev/null
      fi
    fi

    GCS_RUN_PATH="gs://${GCS_BUCKET}/${GCS_PREFIX}/${RUN_ID}"
    GCS_KIT_PATH="${GCS_RUN_PATH}/kit.zip"

    echo "==> Uploading kit zip to ${GCS_KIT_PATH}"
    gcloud storage cp "${KIT_ZIP_LOCAL}" "${GCS_KIT_PATH}" >/dev/null

    echo "==> Running pipeline on instance via non-interactive SSH command..."
    # This uses gcloud compute ssh but does not require interactive login.
    gcloud compute ssh "${INSTANCE_NAME}" --zone "${ZONE}" --command "
      set -euo pipefail
      sudo mkdir -p /opt/gpu-kit && sudo chown \$(whoami):\$(whoami) /opt/gpu-kit
      cd /opt/gpu-kit
      if command -v gcloud >/dev/null 2>&1; then
        gcloud storage cp '${GCS_KIT_PATH}' kit.zip
      else
        gsutil cp '${GCS_KIT_PATH}' kit.zip
      fi
      rm -rf src && unzip -o kit.zip -d src
      cd src
      bash scripts/run_everything.sh
      if command -v gcloud >/dev/null 2>&1; then
        gcloud storage cp -r artifacts '${GCS_RUN_PATH}/'
      else
        gsutil -m cp -r artifacts '${GCS_RUN_PATH}/'
      fi
      echo 'ALL_DONE'
    "

    echo "==> Downloading artifacts to ${ROOT_DIR}/artifacts/${RUN_ID}"
    mkdir -p "${ROOT_DIR}/artifacts/${RUN_ID}"
    gcloud storage cp -r "${GCS_RUN_PATH}/artifacts" "${ROOT_DIR}/artifacts/${RUN_ID}/" >/dev/null

    if [[ "${STOP_INSTANCE_AFTER}" == "true" ]]; then
      echo "==> Stopping instance ${INSTANCE_NAME}"
      gcloud compute instances stop "${INSTANCE_NAME}" --zone "${ZONE}" --quiet
    fi

    echo "DONE. Artifacts at: ${ROOT_DIR}/artifacts/${RUN_ID}/artifacts"