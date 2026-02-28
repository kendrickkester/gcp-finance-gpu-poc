import json
import os
import sys

def load_json(path: str):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)

def main(results_dir: str):
    files = sorted([f for f in os.listdir(results_dir) if f.endswith(".json")])
    rows = [load_json(os.path.join(results_dir, f)) for f in files]

    print()
    print("mode                 avg_ms     p50_ms     p95_ms    max_mem_mb")
    print("-----------------------------------------------------------------")
    for r in rows:
        print(f"{r['mode']:<20} {r['avg_ms']:>8.3f}  {r['p50_ms']:>8.3f}  {r['p95_ms']:>8.3f}  {r['max_mem_mb']:>10.1f}")

if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("Usage: python summarize_results.py <results_dir>")
        raise SystemExit(2)
    main(sys.argv[1])