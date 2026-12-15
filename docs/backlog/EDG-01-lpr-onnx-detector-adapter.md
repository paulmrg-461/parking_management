# EDG-01: ONNX/TensorRT plate detector adapter for the LPR edge

Priority P3 | Size L (split: detector, OCR, packaging) | Depends on: none | Status: todo

## Goal
A real-time plate detector adapter (ONNX Runtime, optionally TensorRT) that
replaces the VLM (about 20 s per read) for live lanes.

## Context
`edge/lpr/lpr_edge/vlm.py` docstring: "The production adapter is ONNX/TensorRT;
this one speaks the OpenAI-compatible chat API ... slow (seconds per call), fine
for a demo, not for a live lane." Ports and fakes live in
`edge/lpr/lpr_edge/models.py` ("Detector and OCR ports plus deterministic
fakes"). `config.py` already has `DetectorConfig(engine, sha256, input=640,
score=0.40)` (model file path + SHA-256 pin) and an `OcrConfig`. The service
wiring is in `__main__.py` (`VlmPlateDetector`, `VlmPlateOcr`). Target
hardware: Jetson Orin (YOLO).

## Scope
Touch: new `edge/lpr/lpr_edge/onnx_detector.py` (+ optional
`onnx_ocr.py`), `__main__.py` wiring behind config (`engine = "onnx"`),
`pyproject.toml` optional extra `[onnx]`, tests, `docs/lpr-gate.md`.
Out of scope: training models, shipping weights, changing the gateway.

## Steps
1. Read `models.py` for the exact `Detector` port (method names, box type,
   normalized coordinates) and `vlm.py` `VlmPlateDetector` as the reference
   implementation.
2. Tests first (`edge/lpr/tests/test_onnx_detector.py`): with a tiny fake ONNX
   session injected (constructor takes a `session_factory`), letterbox +
   NMS produce expected boxes; wrong SHA-256 refuses to load
   (`ConfigError`); score threshold applied; no boxes -> empty list.
3. Implement preprocessing (letterbox to `input`, BGR->RGB, float32 /255),
   inference via `onnxruntime.InferenceSession` with providers
   `["TensorrtExecutionProvider","CUDAExecutionProvider","CPUExecutionProvider"]`
   in that order, NMS, un-letterbox to normalized boxes.
4. Verify the model file SHA-256 against `DetectorConfig.sha256` BEFORE loading.
5. Wire it in `__main__.py` by `DetectorConfig.engine` (`vlm` default keeps
   working).
6. Record latency per call in a ring buffer exposing `p95_ms()` (consumed by
   EDG-02).
7. Make `onnxruntime` an optional import: tests must pass without it.

## Acceptance criteria
- [ ] `pytest` green without `onnxruntime` installed.
- [ ] Default (VLM) path unchanged.
- [ ] Docs: how to export YOLO to ONNX and set `sha256`.

## Tests to add
Tests listed in step 2 (success, bad hash, threshold, empty).

## Commands to verify
```bash
cd edge/lpr && python -m pytest -q
```

## Pitfalls
- Never load an unpinned model file; fail closed.
- Keep threads bounded (the service already uses threaded capture).
- Do not add numpy-heavy work to the capture thread.
