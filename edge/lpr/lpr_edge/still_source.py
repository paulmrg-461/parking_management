"""A still image as a one-frame source (PIL, no OpenCV)."""

from __future__ import annotations

import time
from pathlib import Path

import numpy as np
from numpy.typing import NDArray

from .capture import Frame


class StillSource:
    def __init__(self, path: str | Path, repeats: int = 1) -> None:
        from PIL import Image

        with Image.open(path) as image:
            self._frame = np.array(image.convert("RGB"))
        self._remaining = max(1, repeats)

    def read(self) -> Frame | None:
        if self._remaining <= 0:
            return None
        self._remaining -= 1
        return Frame(image=self._frame, timestamp=time.monotonic())

    def close(self) -> None:
        return
