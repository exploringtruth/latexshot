# Pix2Text qualification for v1.0.1

The pinned Pix2Text-MFR 1.5 candidate fails qualification on the Apple M5
development Mac. The tested source is main at
`77edda7f32ea7b2a0c845ad2b9c3b00bce8a8938` (Fix capture selection on external
displays), the worktree base and `origin/main` at the time of dispatch.

## Frozen printed accuracy

The locked ONNX CPU runtime ran offline on the same 60 website and six PDF
crops at model revision `1cef9f0bdcd6a4c63df7de1311fb0894593340cc`. Both
manifest digests and every crop digest matched the freeze. The production
worker validated its eight model files before inference. The macOS sandbox
denied network access, confirmed separately with a loopback bind canary that
failed with `EPERM`.

All 66 raw protocol responses matched the archived run exactly, with zero
worker errors. The linked structural review therefore still applies.
**60/66 (90.9%)** are correct, below the minimum **63/66**. The six failures
occur in the worker's LaTeX before Swift parsing or clipboard handling.
The frozen rerun measured 18.321 s from worker spawn through the first
response and 6.080 s warm p95 for the pipe requests.
[Frozen rerun](frozen-results.json) · [Archived structural review](../pix2text-v1/printed-review.json)

| Frozen case | Error in the model output |
| --- | --- |
| `fractions-01` | Division becomes addition in the first quotient. |
| `fractions-08` | Cancellation numerals become calligraphic letters. |
| `roots-10` | `11` in the first radical becomes `T1`. |
| `aligned-08` | A closing evaluation bracket and its limits move into the integral and the next row. |
| `aligned-10` | The first integral loses the second derivative of `f`. |
| `hefferon-04` | Two equations lose their equals signs and right-hand sides. |

Decoder tracing found that all six misses emitted an end-of-sequence token
after 68–258 decoder steps, below the 1,024-token cap. The ONNX decoder
exposes only token IDs and encoder states as inputs and logits as output.
Each generation step feeds the full growing token prefix. On `fractions-01`,
the decoder took 6.208 s of the 6.462 s prediction. The pinned graph has no
cache interface to enable with a runtime flag.
[Decoder trace](decoder-trace.txt) · [Upstream ONNX implementation](https://github.com/breezedeus/Pix2Text/blob/v1.1.4/pix2text/latex_ocr.py#L107-L189)

## Native capture timing

On macOS 27.2.1 (26B131), a separate fixture window displayed the frozen
images on the development Mac's secondary 2× display. A temporary SwiftPM
test target drove the unchanged `AppRuntime`, including its startup task,
selection overlay, ScreenCaptureKit, PNG encoding, persistent worker, formula
validation, and AppKit pasteboard write. It delivered synthetic AppKit events
directly to the real selection view and timed each release event through the
first observed successful clipboard read. Observation polled a private
`NSPasteboard` every 2 ms, leaving the user's clipboard alone and including
polling and scheduling delay in the result. The run measures the native app
runtime inside the development test host with programmatic mouse events.

The first mouse-up was **0.304 s** after starting the app runtime and
**10.512 s** before startup completed. Model readiness followed successful
completion of the app's real warmup request, **10.817 s** after app runtime
launch. The first clipboard write was observed at **10.976 s** after mouse-up.

Warm p95 was **6.209 s** across 66 attempts, using nearest rank. The app
logged incomplete LaTeX for the two captures that did not reach the clipboard,
`roots-10` and `hefferon-04`. Each remained uncopied at the 25 s test timeout
and ranks after all successful copies. In total 48 of 66 warm captures missed
the 0.8 s gate, including the two unsuccessful captures.
[Timing samples](capture-results.csv)

The release needs a fresh offline candidate. The frozen output errors cover
unrelated operator, glyph, and structure mistakes, so the existing evidence
does not support a deterministic recovery of the intended math. The live timing
also shows that readiness consumes more than the entire first-capture budget
and that a warm worker still misses the latency gate.

## Reproduce

Use the pinned runtime and model from the v1.0.0 distribution, or the assembly
in [the runtime instructions](../../docs/runtime/pix2text.md). In the checkout:

```sh
export LATEXSHOT_RECOGNITION_PYTHON=/Applications/LaTeXShot.app/Contents/Resources/RecognitionRuntime/bin/python3
export LATEXSHOT_MODEL_DIRECTORY=/Applications/LaTeXShot.app/Contents/Resources/RecognitionModel
"$LATEXSHOT_RECOGNITION_PYTHON" -I -B benchmarks/pix2text-v101/run-frozen.py \
  --model "$LATEXSHOT_MODEL_DIRECTORY" --output /tmp/pix2text-v101-frozen.json
bash benchmarks/pix2text-v101/run-timing.sh > /tmp/pix2text-v101-timing.log 2>&1
/usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' \
  "$LATEXSHOT_RECOGNITION_PYTHON" -I -B benchmarks/pix2text-v101/trace-decoder.py \
  "$LATEXSHOT_MODEL_DIRECTORY" benchmarks/held-out/crops/{fractions-01,fractions-08,roots-10,aligned-08,aligned-10,small-type-02}.png \
  benchmarks/held-out/pdf/crops/hefferon-04.png
```

The timing driver builds a scratch copy of the repository's app and tests.
It requires Screen Recording permission, an unlocked desktop with room for
the fixture sheet, and an unobstructed fixture window during the run. The
driver exits nonzero if a capture does not produce a clipboard write.
