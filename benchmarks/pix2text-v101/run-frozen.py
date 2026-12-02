"""Reproduce the network-denied Pix2Text run against the archived 66 predictions."""

import argparse
from datetime import datetime, timezone
from importlib.metadata import version
import json
from pathlib import Path
import platform
import runpy
import subprocess
import sys
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    benchmarks = Path(__file__).resolve().parents[1]
    suite = runpy.run_path(str(benchmarks / "plus-m-trial/run.py"))
    worker = suite["WORKER"]
    profile = suite["NETWORK_PROFILE"]
    archived_path = benchmarks / "pix2text-v1/printed-results.json"
    archived = json.loads(archived_path.read_text())
    review = json.loads((archived_path.parent / "printed-review.json").read_text())
    if suite["sha256"](archived_path) != review["prediction_sha256"]:
        raise ValueError("The archived structural review does not match its predictions")

    hashes, frozen = suite["frozen_inputs"]()
    hashes.pop("repeat-root")
    cases = [item for item in frozen if item[0]["suite"] in hashes]
    if hashes != archived["manifest_sha256"]:
        raise ValueError("Manifest hashes differ from the archived Pix2Text benchmark")
    if [{**case, "size_px": list(case["size_px"])} for case, _ in cases] != [
        {key: value for key, value in row.items() if key not in ("response", "warm_worker_seconds")}
        for row in archived["results"]
    ]:
        raise ValueError("Frozen inputs differ from the archived Pix2Text benchmark")

    evidence = {
        "model": archived["model"],
        "revision": archived["revision"],
        "worker_sha256": suite["sha256"](worker),
        "model_lock_sha256": suite["sha256"](worker.with_name("pix2text-model-lock.json")),
        "manifest_sha256": hashes,
        "runtime": {"python": platform.python_version(), **{
            name: version(name) for name in ("onnxruntime", "optimum", "transformers", "pillow", "torch")
        }},
        "started_utc": datetime.now(timezone.utc).isoformat(),
        "network_profile": profile,
        "timing_scope": "Worker-only. Excludes app capture, Swift PNG encoding, and pasteboard.",
        "results": [],
    }
    predictor = suite["predict"]
    start = time.perf_counter()
    with subprocess.Popen(
        ["/usr/bin/sandbox-exec", "-p", profile, sys.executable, "-I", "-B", str(worker),
         str(args.model.resolve()), "pix2text"],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE,
    ) as process:
        try:
            first, payload = cases[0]
            response, _ = predictor(process, payload, 60)
            evidence["cold_first_response"] = {
                "id": first["id"], "seconds": time.perf_counter() - start, "response": response,
            }
            for case, payload in cases:
                response, elapsed = predictor(process, payload, 60)
                evidence["results"].append({**case, "response": response, "warm_worker_seconds": elapsed})
                print(f'{case["id"]} {elapsed:.3f}s', flush=True)
        finally:
            process.stdin.close()
            if process.wait(timeout=10):
                raise RuntimeError(f"Worker exited with status {process.returncode}")
    evidence["warm"] = suite["timing_summary"](evidence["results"])
    changed = [
        row["id"] for row, prior in zip(evidence["results"], archived["results"], strict=True)
        if row["response"] != prior["response"]
    ]
    evidence["comparison"] = {
        "archived_prediction_sha256": review["prediction_sha256"],
        "changed_ids": changed,
        "structurally_correct": None if changed else review["correct"],
        "required_correct": review["required_correct"],
    }
    with args.output.open("x") as output:
        json.dump(evidence, output, indent=2, ensure_ascii=False)
        output.write("\n")
    print(evidence["comparison"])
    print(evidence["warm"])


if __name__ == "__main__":
    main()
