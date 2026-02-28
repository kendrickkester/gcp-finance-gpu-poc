import json
import os
import time
from typing import Dict, Any, List

import numpy as np
import torch

def _cuda_sync():
    if torch.cuda.is_available():
        torch.cuda.synchronize()

def measure_inference(step_fn, iters: int, warmup: int) -> List[float]:
    times = []
    for _ in range(warmup):
        step_fn()
    _cuda_sync()

    for _ in range(iters):
        t0 = time.perf_counter()
        step_fn()
        _cuda_sync()
        t1 = time.perf_counter()
        times.append((t1 - t0) * 1000.0)
    return times

def summarize_times(times: List[float]) -> Dict[str, float]:
    arr = np.array(times, dtype=np.float64)
    return {
        "avg_ms": float(arr.mean()),
        "p50_ms": float(np.percentile(arr, 50)),
        "p95_ms": float(np.percentile(arr, 95)),
    }

def write_json(path: str, payload: Dict[str, Any]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2, sort_keys=True)