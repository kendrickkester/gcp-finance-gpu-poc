import argparse
import os
import torch
from torch.profiler import profile, ProfilerActivity, schedule, tensorboard_trace_handler
from model import MLP

@torch.no_grad()
def main():
    p = argparse.ArgumentParser()
    p.add_argument("--mode", choices=["baseline", "amp", "compile", "amp_compile"], required=True)
    p.add_argument("--trace-dir", type=str, required=True)
    p.add_argument("--batch-size", type=int, default=4096)
    p.add_argument("--steps", type=int, default=80)
    p.add_argument("--in-dim", type=int, default=256)
    p.add_argument("--hidden-dim", type=int, default=2048)
    p.add_argument("--layers", type=int, default=6)
    args = p.parse_args()

    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    os.makedirs(args.trace_dir, exist_ok=True)

    model = MLP(in_dim=args.in_dim, hidden_dim=args.hidden_dim, layers=args.layers).to(device).eval()
    if args.mode in ("compile", "amp_compile"):
        model = torch.compile(model)  # type: ignore[attr-defined]

    x = torch.randn(args.batch_size, args.in_dim, device=device, dtype=torch.float32)
    amp = args.mode in ("amp", "amp_compile")

    def step():
        if amp and device.type == "cuda":
            with torch.autocast(device_type="cuda", dtype=torch.float16):
                _ = model(x)
        else:
            _ = model(x)

    prof_sched = schedule(wait=10, warmup=10, active=20, repeat=1)

    with profile(
        activities=[ProfilerActivity.CPU, ProfilerActivity.CUDA] if device.type == "cuda" else [ProfilerActivity.CPU],
        schedule=prof_sched,
        on_trace_ready=tensorboard_trace_handler(args.trace_dir),
        record_shapes=True,
        profile_memory=True,
        with_stack=False,
    ) as prof:
        for _ in range(args.steps):
            step()
            prof.step()

    print(f"Wrote trace to: {args.trace_dir}")

if __name__ == "__main__":
    main()