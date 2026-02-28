# GPU Finance GPU POCs (GCP Programmatic Kit)

This kit runs end-to-end **programmatically** on Google Cloud:
- provisions a GPU VM (recommended **G2 / NVIDIA L4**) in **us-east4**
- runs **POC1** (PyTorch profiler + torch.compile) and **POC2** (CUDA Black-Scholes + Nsight)
- uploads artifacts to GCS
- downloads artifacts locally
- optionally **stops** the VM (cost-saving) or **deletes** it

## Prereqs (local machine or Cloud Shell)
- `gcloud` installed and authenticated
- permissions to create Compute Engine instances + write to a GCS bucket

## Quickstart
1) Copy config template and edit:
```bash
cp gcp/config.env.example gcp/config.env
# edit gcp/config.env
```

2) Run the full pipeline:
```bash
bash gcp/provision_and_run.sh
```

Artifacts will be downloaded locally to:
- `./artifacts/<RUN_ID>/artifacts/`
and stored in GCS:
- `gs://<BUCKET>/<PREFIX>/<RUN_ID>/artifacts/`

## Cost controls (recommended usage)
- **Keep the VM for tuning** but **stop it after each run** (saves compute/GPU cost, keeps disk):
  - set `DELETE_INSTANCE_AFTER="false"`
  - set `STOP_INSTANCE_AFTER="true"`
- To resume later:
  ```bash
  bash gcp/start_instance.sh <INSTANCE_NAME>
  ```
- To stop any time:
  ```bash
  bash gcp/stop_instance.sh <INSTANCE_NAME>
  ```
- To delete when finished:
  ```bash
  bash gcp/delete_instance.sh <INSTANCE_NAME>
  ```

## Optional: rerun on an existing instance (no manual SSH)
If you keep an instance around, you can re-run the workload programmatically:
```bash
bash gcp/run_on_existing_instance.sh <INSTANCE_NAME>
```
