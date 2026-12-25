"""Plate detection and OCR through a local vision model (Ollama).

The production adapter is ONNX/TensorRT; this one speaks the OpenAI-compatible
chat API that Ollama exposes, so a single RTX can run the reference service
without shipping model weights. Detection asks for normalised boxes plus the
text; OCR re-reads the crop. Both are slow (seconds per call), which is fine
for a demo or an offline clip, not for a live lane.

    LPR_VLM_URL=http://127.0.0.1:11434/v1 LPR_VLM_MODEL=qwen2.5vl:7b
"""

from __future__ import annotations

import base64
import io
import json
import http.client
import logging
import urllib.error
import urllib.request
from dataclasses import dataclass
from typing import Callable

import numpy as np
from numpy.typing import NDArray

from .tracker import Box

Transport = Callable[[str, dict, dict], dict]

log = logging.getLogger(__name__)
FALLBACK_SCORE = 0.5


@dataclass(frozen=True)
class VlmConfig:
    base_url: str = "http://127.0.0.1:11434/v1"
    model: str = "qwen2.5vl:7b"
    timeout_s: float = 120.0
    max_tokens: int = 300
    jpeg_quality: int = 90


def urllib_transport(config: VlmConfig) -> Transport:
    def send(url: str, body: dict, headers: dict) -> dict:
        request = urllib.request.Request(
            url,
            data=json.dumps(body).encode(),
            headers=headers,
        )
        try:
            with urllib.request.urlopen(request, timeout=config.timeout_s) as response:
                return json.loads(response.read())
        except urllib.error.HTTPError as error:
            raise RuntimeError(f"VLM HTTP {error.code}") from error
        except (OSError, http.client.HTTPException, ValueError) as error:
            raise RuntimeError(f"VLM unreachable: {error}") from error

    return send


def encode_jpeg(image: NDArray[np.uint8], quality: int = 90) -> str:
    from PIL import Image

    buffer = io.BytesIO()
    Image.fromarray(image).convert("RGB").save(buffer, format="JPEG", quality=quality)
    return base64.b64encode(buffer.getvalue()).decode()


class VlmClient:
    def __init__(
        self,
        config: VlmConfig | None = None,
        transport: Transport | None = None,
        *,
        bgr: bool = False,
    ) -> None:
        self.config = config or VlmConfig()
        self._bgr = bgr  # OpenCV frames
        self._transport = transport or urllib_transport(self.config)

    def _chat(self, system: str, text: str, image: NDArray[np.uint8]) -> dict:
        if self._bgr and image.ndim == 3:
            image = image[:, :, ::-1]
        data_url = "data:image/jpeg;base64," + encode_jpeg(
            image, self.config.jpeg_quality)
        body = {
            "model": self.config.model,
            "messages": [
                {"role": "system", "content": system},
                {
                    "role": "user",
                    "content": [
                        {"type": "text", "text": text},
                        {
                            "type": "image_url",
                            "image_url": {"url": data_url, "detail": "high"},
                        },
                    ],
                },
            ],
            "max_tokens": self.config.max_tokens,
            "response_format": {"type": "json_object"},
        }
        try:
            response = self._transport(
                f"{self.config.base_url.rstrip('/')}/chat/completions",
                body,
                {"Content-Type": "application/json"},
            )
            return _parse_answer(response)
        except Exception as error:  # adapters are total: a bad answer is "nothing"
            log.warning("vision model call failed: %s", error)
            return {}


def _parse_answer(response: object) -> dict:
    content = response["choices"][0]["message"].get("content") or "{}"  # type: ignore[index]
    try:
        parsed = json.loads(content)
    except (json.JSONDecodeError, TypeError):
        return {}
    return parsed if isinstance(parsed, dict) else {}


def _number(value: object, default: float) -> float:
    try:
        result = float(value)  # type: ignore[arg-type]
    except (TypeError, ValueError):
        return default
    return result if result == result else default  # NaN


DETECT_SYSTEM = "You find vehicle licence plates in images. Reply with JSON only."
DETECT_PROMPT = (
    "List every vehicle licence plate visible in the image. Reply with "
    '{"plates":[{"x1":0.1,"y1":0.2,"x2":0.4,"y2":0.3,"text":"ABC123",'
    '"confidence":0.9}]}. Coordinates are fractions of the image width and '
    "height (0..1), boxes tight around the plate. Use an empty list when none."
)
OCR_SYSTEM = "You read vehicle licence plates. Reply with JSON only."
OCR_PROMPT = (
    "Read the licence plate in this crop. Reply with "
    '{"plate":"ABC123","confidence":0.95}. Uppercase letters and digits only; '
    "use an empty string when the plate is not readable."
)


def _plausible(x1: float, y1: float, x2: float, y2: float,
               width: int, height: int) -> bool:
    """Reject boxes outside the frame or with a shape no plate can have."""
    if x1 < -1 or y1 < -1 or x2 > width + 1 or y2 > height + 1:
        return False
    box_width, box_height = x2 - x1, y2 - y1
    if box_width < 8 or box_height < 4:
        return False
    ratio = box_width / box_height
    if not 1.2 <= ratio <= 10.0:
        return False
    area = box_width * box_height
    return 0.0005 <= area / (width * height) <= 0.8


def box_from_item(item: dict, width: int, height: int) -> Box | None:
    """Turn one model answer into a frame box.

    Vision models answer either fractions (0..1, what the prompt asks for) or
    pixels of the image they saw. Both are tried and only a plate-shaped box
    inside the frame is accepted, so a confused answer yields nothing instead
    of a wrong crop.
    """
    try:
        values = [float(item[key]) for key in ("x1", "y1", "x2", "y2")]
    except (KeyError, TypeError, ValueError):
        return None
    x1, y1, x2, y2 = values
    x1, x2 = sorted((x1, x2))
    y1, y2 = sorted((y1, y2))
    score = max(0.0, min(_number(item.get("confidence", 0.9), 0.9), 1.0))
    candidates = [
        (x1 * width, y1 * height, x2 * width, y2 * height),
        (x1, y1, x2, y2),
    ]
    for left, top, right, bottom in candidates:
        if _plausible(left, top, right, bottom, width, height):
            return Box(left, top, right, bottom, score)
    return None


class VlmPlateDetector:
    def __init__(
        self, client: VlmClient, fallback_full_frame: bool = False,
    ) -> None:
        self._client = client
        self._fallback_full_frame = fallback_full_frame

    def detect(self, frame: NDArray[np.uint8]) -> list[Box]:
        answer = self._client._chat(DETECT_SYSTEM, DETECT_PROMPT, frame)
        height, width = frame.shape[:2]
        boxes: list[Box] = []
        plates = answer.get("plates")
        for item in (plates if isinstance(plates, list) else [])[:8]:
            if not isinstance(item, dict):
                continue
            box = box_from_item(item, width, height)
            if box is not None:
                boxes.append(box)
        if not boxes and self._fallback_full_frame:
            # One vehicle in the frame: read the whole image instead of
            # dropping the frame. The box is a guess: it is flagged so the
            # tracker never merges it (IoU would be 1 forever) and its
            # confidence is capped.
            return [Box(0.0, 0.0, float(width), float(height),
                        FALLBACK_SCORE, fallback=True)]
        return boxes


class VlmPlateOcr:
    def __init__(self, client: VlmClient) -> None:
        self._client = client

    def read(self, crop: NDArray[np.uint8]) -> tuple[str, float]:
        answer = self._client._chat(OCR_SYSTEM, OCR_PROMPT, crop)
        plate = answer.get("plate", "")
        text = plate if isinstance(plate, str) else ""
        confidence = _number(answer.get("confidence", 0.0), 0.0)
        return text, max(0.0, min(confidence, 1.0))
