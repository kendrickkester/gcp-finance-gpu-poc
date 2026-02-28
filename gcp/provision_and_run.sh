\
    #!/usr/bin/env bash
    set -euo pipefail

    ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    CFG="${ROOT_DIR}/gcp/config.env"

    if [[ ! -f "${CFG}" ]]; then
      echo "Missing ${CFG}. Copy gcp/config.env.example to gcp/config.env and edit it."
      exit 1
    fi

    # shellcheck disable=SC1090
    source "${CFG}"

    command -v gcloud >/dev/null 2>&1 || { echo "gcloud not found. Install Google Cloud SDK."; exit 1; }

    RUN_ID="$(date +%Y%m%d-%H%M%S)"
    INSTANCE_NAME="${INSTANCE_PREFIX}-${RUN_ID}"
    LOCAL_ARTIFACTS_DIR="${ROOT_DIR}/artifacts/${RUN_ID}"
    mkdir -p "${LOCAL_ARTIFACTS_DIR}"

    KIT_ZIP_LOCAL="${ROOT_DIR}/gpu_finance_accel_gcp_kit_useast4.zip"
    if [[ ! -f "${KIT_ZIP_LOCAL}" ]]; then
      echo "Kit zip not found at ${KIT_ZIP_LOCAL}"
      echo "Make sure you run this script from the extracted kit folder that contains the zip."
      exit 1
    fi

    echo "==> Using RUN_ID=${RUN_ID}"
    echo "==> Instance: ${INSTANCE_NAME}"
    echo "==> Region/Zone: ${REGION}/${ZONE}"
    echo "==> Artifacts local dir: ${LOCAL_ARTIFACTS_DIR}"

    gcloud config set project "${PROJECT_ID}" >/dev/null

    # Ensure bucket exists (best-effort)
    echo "==> Ensuring GCS bucket gs://${GCS_BUCKET} exists (best-effort)..."
    if ! gcloud storage buckets describe "gs://${GCS_BUCKET}" >/dev/null 2>&1; then
      echo "Bucket not found. Attempting to create gs://${GCS_BUCKET} in ${REGION}..."
      if ! gcloud storage buckets create "gs://${GCS_BUCKET}" --location="${REGION}" >/dev/null 2>&1; then
        echo "Bucket create in ${REGION} failed. Falling back to multi-region US..."
        gcloud storage buckets create "gs://${GCS_BUCKET}" --location="US" >/dev/null
      fi
    fi

    GCS_RUN_PATH="gs://${GCS_BUCKET}/${GCS_PREFIX}/${RUN_ID}"
    GCS_KIT_PATH="${GCS_RUN_PATH}/kit.zip"

    echo "==> Uploading kit zip to ${GCS_KIT_PATH}..."
    gcloud storage cp "${KIT_ZIP_LOCAL}" "${GCS_KIT_PATH}" >/dev/null

    STARTUP_TMP="$(mktemp)"
    cat > "${STARTUP_TMP}" <<'STARTUP'
    #!/usr/bin/env bash
    set -euo pipefail

    GCS_KIT_PATH="__GCS_KIT_PATH__"
    GCS_RUN_PATH="__GCS_RUN_PATH__"

    WORKDIR="/opt/gpu-kit"
    LOG="/var/log/gpu-kit-run.log"
    exec > >(tee -a "${LOG}") 2>&1

    echo "===== GPU KIT START ====="
    date

    mkdir -p "${WORKDIR}"
    cd "${WORKDIR}"

    echo "==> Downloading kit zip from GCS: ${GCS_KIT_PATH}"
    if command -v gcloud >/dev/null 2>&1; then
      gcloud storage cp "${GCS_KIT_PATH}" "${WORKDIR}/kit.zip"
    elif command -v gsutil >/dev/null 2>&1; then
      gsutil cp "${GCS_KIT_PATH}" "${WORKDIR}/kit.zip"
    else
      echo "Neither gcloud nor gsutil found on VM. Aborting."
      exit 1
    fi

    echo "==> Unzipping kit..."
    unzip -o "${WORKDIR}/kit.zip" -d "${WORKDIR}/src"
    cd "${WORKDIR}/src"

    echo "==> Running end-to-end pipeline..."
    bash scripts/run_everything.sh

    echo "==> Uploading artifacts to ${GCS_RUN_PATH}"
    if command -v gcloud >/dev/null 2>&1; then
      gcloud storage cp -r artifacts "${GCS_RUN_PATH}/"
    elif command -v gsutil >/dev/null 2>&1; then
      gsutil -m cp -r artifacts "${GCS_RUN_PATH}/"
    fi

    echo "ALL_DONE"
    echo "===== GPU KIT END ====="
    date
    STARTUP

    sed -i "s|__GCS_KIT_PATH__|${GCS_KIT_PATH}|g" "${STARTUP_TMP}"
    sed -i "s|__GCS_RUN_PATH__|${GCS_RUN_PATH}|g" "${STARTUP_TMP}"

    echo "==> Creating GPU VM with startup script..."
    gcloud compute instances create "${INSTANCE_NAME}" \
      --zone="${ZONE}" \
      --machine-type="${MACHINE_TYPE}" \
      --image-family="${IMAGE_FAMILY}" \
      --image-project="${IMAGE_PROJECT}" \
      --boot-disk-size="${DISK_GB}GB" \
      --maintenance-policy=TERMINATE \
      --provisioning-model=STANDARD \
      --scopes=https://www.googleapis.com/auth/cloud-platform \
      --labels="purpose=gpu-poc,run_id=${RUN_ID},region=${REGION}" \
      --metadata-from-file startup-script="${STARTUP_TMP}"

    rm -f "${STARTUP_TMP}"

    echo "==> Waiting for completion marker (serial output contains ALL_DONE)..."
    MAX_SECS=$((3*60*60))
    SLEEP_SECS=20
    START_TS=$(date +%s)

    while true; do
      NOW=$(date +%s)
      ELAPSED=$((NOW-START_TS))
      if (( ELAPSED > MAX_SECS )); then
        echo "Timed out waiting for completion. Check logs:"
        echo "  gcloud compute instances get-serial-port-output ${INSTANCE_NAME} --zone ${ZONE} --port 1 | tail -200"
        exit 2
      fi

      OUT="$(gcloud compute instances get-serial-port-output "${INSTANCE_NAME}" --zone "${ZONE}" --port 1 2>/dev/null | tail -200 || true)"
      if echo "${OUT}" | grep -q "ALL_DONE"; then
        echo "==> Completion detected."
        break
      fi
      echo "  ...still running (${ELAPSED}s elapsed)"
      sleep "${SLEEP_SECS}"
    done

    echo "==> Downloading artifacts from ${GCS_RUN_PATH}/artifacts to ${LOCAL_ARTIFACTS_DIR} ..."
    gcloud storage cp -r "${GCS_RUN_PATH}/artifacts" "${LOCAL_ARTIFACTS_DIR}/" >/dev/null

    echo "==> Local artifacts available at: ${LOCAL_ARTIFACTS_DIR}/artifacts"

    if [[ "${DELETE_KIT_AFTER}" == "true" ]]; then
      echo "==> Deleting uploaded kit zip in GCS: ${GCS_KIT_PATH}"
      gcloud storage rm "${GCS_KIT_PATH}" >/dev/null || true
    fi

    if [[ "${DELETE_INSTANCE_AFTER}" == "true" ]]; then
      echo "==> Deleting instance ${INSTANCE_NAME}"
      gcloud compute instances delete "${INSTANCE_NAME}" --zone "${ZONE}" --quiet
    else
      if [[ "${STOP_INSTANCE_AFTER}" == "true" ]]; then
        echo "==> Stopping instance ${INSTANCE_NAME} (saves compute/GPU cost, keeps disk)..."
        gcloud compute instances stop "${INSTANCE_NAME}" --zone "${ZONE}" --quiet
      else
        echo "==> Leaving instance running: ${INSTANCE_NAME}"
      fi
      echo "You can manage it with:"
      echo "  bash gcp/stop_instance.sh ${INSTANCE_NAME}"
      echo "  bash gcp/start_instance.sh ${INSTANCE_NAME}"
      echo "  bash gcp/delete_instance.sh ${INSTANCE_NAME}"
    fi

    echo "DONE. Artifacts: ${LOCAL_ARTIFACTS_DIR}/artifacts"