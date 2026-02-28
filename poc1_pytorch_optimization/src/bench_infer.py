import argparse
import torch
import torch.nn as nn

from model import MLP
from utils import measure_inference, summarize_times, write_json

def make_model(in_dim: int, hidden_dim: int, layers: int, mode: str, device: torch.device) -> nn.Module:
    model = MLP(in_dim=in_dim, hidden_dim=hidden_dim, layers=layers).to(device).eval()
    if mode in ("compile", "amp_compile"):
        model = torch.compile(model)  # type: ignore[attr-defined]
    return model

@torch.no_grad()
def main():
    p = argparse.ArgumentParser()
    p.add_argument("--mode", choices=["baseline", "amp", "compile", "amp_compile"], required=True)
    p.add_argument("--batch-size", type=int, default=4096)
    p.add_argument("--iters", type=int, default=200)
    p.add_argument("--warmup", type=int, default=30)
    p.add_argument("--in-dim", type=int, default=256)
    p.add_argument("--hidden-dim", type=int, default=2048)
    p.add_argument("--layers", type=int, default=6)
    p.add_argument("--out", type=str, required=True)
    args = p.parse_args()

    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    torch.backends.cudnn.benchmark = True

    model = make_model(args.in_dim, args.hidden_dim, args.layers, args.mode, device)
    x = torch.randn(args.batch_size, args.in_dim, device=device, dtype=torch.float32)
    amp = args.mode in ("amp", "amp_compile")

    def step():
        if amp and device.type == "cuda":
            with torch.autocast(device_type="cuda", dtype=torch.float16):
                _ = model(x)
        else:
            _ = model(x)

    if device.type == "cuda":
        torch.cuda.reset_peak_memory_stats()

    times = measure_inference(step, iters=args.iters, warmup=args.warmup)
    stats = summarize_times(times)

    max_mem_mb = 0.0
    if device.type == "cuda":
        max_mem_mb = float(torch.cuda.max_memory_allocated() / (1024.0 * 1024.0))

    payload = {
        "mode": args.mode,
        "device": str(device),
        "batch_size": args.batch_size,
        "iters": args.iters,
        "warmup": args.warmup,
        "in_dim": args.in_dim,
        "hidden_dim": args.hidden_dim,
        "layers": args.layers,
        "max_mem_mb": max_mem_mb,
        **stats,
    }
    print(payload)
    write_json(args.out, payload)

if __name__ == "__main__":
    main()