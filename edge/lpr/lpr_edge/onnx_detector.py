"""ONNX Runtime plate detector adapter for the LPR edge.

The model file is pinned by SHA-256 in DetectorConfig before any runtime is
imported, so a missing/tampered artefact fails closed. Standard YOLO export
(``[1, 84, N]`` or ``[1, N, 84]`` with 4 box coords + class scores) in RGB
letterboxed to ``config.input``.
"""

from __future__ import annotations

import hashlib
import time
from collections import deque
from pathlib import Path
from typing import Callable, Protocol

import numpy as np
from numpy.typing import NDArray

from .config import ConfigError, DetectorConfig
from .tracker import Box

PROVIDERS = [
    "TensorrtExecutionProvider",
    "CUDAExecutionProvider",
    "CPUExecutionProvider",
]


class _Session(Protocol):
    def run(self, outputs: object, inputs: dict[str, object]) -> list[object]: ...


SessionFactory = Callable[[str, list[str]], _Session]


def _default_session_factory(path: str, providers: list[str]) -> _Session:
    try:
        import onnxruntime as ort  # type: ignore[import-not-found]
    except ImportError as error:  # pragma: no cover - optional extra
        raise ConfigError("onnxruntime is not installed; install the [onnx] extra") from error
    return ort.InferenceSession(path, providers=providers)


class OnnxPlateDetector:
    def __init__(
        self,
        config: DetectorConfig,
        session_factory: SessionFactory | None = None,
        providers: list[str] | None = None,
        nms_iou: float = 0.45,
        history: int = 100,
    ) -> None:
        target = Path(config.engine)
        if not target.is_file():
            raise ConfigError(f"model not found: {config.engine}")
        digest = hashlib.sha256(target.read_bytes()).hexdigest()
        if digest != config.sha256:
            raise ConfigError(f"model hash mismatch: {config.engine}")
        self._config = config
        self._providers = providers or list(PROVIDERS)
        self._session = (session_factory or _default_session_factory)(
            str(target), self._providers
        )
        self._nms_iou = nms_iou
        self._latencies: deque[float] = deque(maxlen=history)

    def p95_ms(self) -> float:
        if not self._latencies:
            return 0.0
        return float(np.percentile(np.array(self._latencies), 95))

    def detect(self, frame: NDArray[np.uint8]) -> list[Box]:
        started = time.perf_counter()
        height, width = frame.shape[:2]
        tensor, scale, pad_x, pad_y = self._preprocess(frame)
        outputs = self._session.run(None, {"images": tensor})
        boxes = self._decode(outputs[0], width, height, scale, pad_x, pad_y)
        self._latencies.append((time.perf_counter() - started) * 1000)
        return boxes

    def _preprocess(
        self, frame: NDArray[np.uint8]
    ) -> tuple[NDArray[np.float32], float, float, float]:
        from PIL import Image

        height, width = frame.shape[:2]
        size = self._config.input
        scale = min(size / width, size / height)
        new_w, new_h = max(1, round(width * scale)), max(1, round(height * scale))
        pad_x, pad_y = (size - new_w) / 2, (size - new_h) / 2
        rgb = frame[:, :, ::-1] if frame.ndim == 3 and frame.shape[2] == 3 else frame
        resized = Image.fromarray(rgb).resize((new_w, new_h))
        canvas = Image.new("RGB", (size, size), (114, 114, 114))
        canvas.paste(resized, (round(pad_x), round(pad_y)))
        array = np.asarray(canvas, dtype=np.float32) / 255.0
        tensor = np.ascontiguousarray(array.transpose(2, 0, 1)[None, ...])
        return tensor, scale, pad_x, pad_y

    def _decode(
        self, raw: object, width: int, height: int, scale: float, pad_x: float, pad_y: float
    ) -> list[Box]:
        output = np.asarray(raw, dtype=np.float32)
        if output.ndim == 3:
            output = output[0]
        if output.ndim != 2 or output.shape[0] < 5:
            return []
        if output.shape[0] > output.shape[1]:
            output = output.T
        candidates: list[Box] = []
        for row in output:
            scores = row[4:]
            score = float(scores.max()) if scores.size else 0.0
            if score < self._config.score:
                continue
            cx, cy, w, h = (float(value) for value in row[:4])
            left = (cx - w / 2 - pad_x) / scale
            top = (cy - h / 2 - pad_y) / scale
            right = (cx + w / 2 - pad_x) / scale
            bottom = (cy + h / 2 - pad_y) / scale
            left, right = max(0.0, left), min(float(width), right)
            top, bottom = max(0.0, top), min(float(height), bottom)
            if right > left and bottom > top:
                candidates.append(Box(left, top, right, bottom, score))
        return self._nms(candidates)

    def _nms(self, boxes: list[Box]) -> list[Box]:
        kept: list[Box] = []
        for box in sorted(boxes, key=lambda item: item.score, reverse=True):
            if all(box.iou(other) <= self._nms_iou for other in kept):
                kept.append(box)
        return kept
