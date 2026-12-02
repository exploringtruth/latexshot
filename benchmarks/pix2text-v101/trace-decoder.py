"""Measure the pinned decoder without changing preprocessing or generation."""

import argparse
from pathlib import Path
import runpy
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", type=Path)
    parser.add_argument("crops", nargs="+", type=Path)
    args = parser.parse_args()

    from PIL import Image

    worker = Path(__file__).resolve().parents[2] / "Sources/EquationRecognition/Resources/recognize.py"
    load = runpy.run_path(str(worker))["load_pix2text"]
    predict = load(args.model)

    # Call the production predictor, tracing its closed-over ONNX model in place.
    model = next(cell.cell_contents for cell in predict.__closure__ if hasattr(cell.cell_contents, "decoder"))
    generate = model.generate
    forward = model.decoder.forward
    print("decoder inputs:", [entry.name for entry in model.decoder.session.get_inputs()])
    print("decoder outputs:", [entry.name for entry in model.decoder.session.get_outputs()])
    print("cache:", model.use_cache, "cap:", model.generation_config.max_new_tokens)

    for crop in args.crops:
        prefixes = []
        sequence = []
        decoder_seconds = 0.0

        def measure_decoder(*call_args, **kwargs):
            nonlocal decoder_seconds
            prefixes.append(kwargs["input_ids"].shape[-1])
            started = time.perf_counter()
            response = forward(*call_args, **kwargs)
            decoder_seconds += time.perf_counter() - started
            return response

        def measure_generate(*call_args, **kwargs):
            response = generate(*call_args, **kwargs)
            sequence.extend(response[0].tolist())
            return response

        model.decoder.forward = measure_decoder
        model.generate = measure_generate
        timer = time.perf_counter()
        with Image.open(crop) as image:
            predict(image.convert("RGB"))
        print(
            crop.stem,
            f"steps={len(prefixes)} max_prefix={max(prefixes)} eos={sequence[-1] == model.generation_config.eos_token_id}",
            f"decoder={decoder_seconds:.3f}s total={time.perf_counter() - timer:.3f}s",
            flush=True,
        )


if __name__ == "__main__":
    main()
