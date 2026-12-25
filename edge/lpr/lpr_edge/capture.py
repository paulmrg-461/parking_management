"""Frame sources and the reconnecting wrapper.

The RTSP reader is ``cv2.VideoCapture`` (GStreamer pipeline on the Jetson) and
is imported lazily so the hardware-free tests never need OpenCV. A reader
thread keeps only the latest frame, so ``read()`` never blocks and a dead
socket cannot hide from the wrapper, which detects a stalled stream (no new
frame for ``stall_seconds``), tears it down and reconnects with exponential
backoff; the backoff resets after 30 s of healthy frames.
"""

from __future__ import annotations

import logging
import threading
import time
from dataclasses import dataclass
from typing import Callable, Protocol

import numpy as np
from numpy.typing import NDArray


log = logging.getLogger(__name__)


@dataclass(frozen=True)
class Frame:
    image: NDArray[np.uint8] | None
    timestamp: float


class FrameSource(Protocol):
    def read(self) -> Frame | None: ...

    def close(self) -> None: ...


def gstreamer_pipeline(url: str, decoder: str = "nvidia") -> str:
    """RTSP -> BGR appsink that drops stale buffers (latest frame only)."""
    if decoder == "nvidia":
        decode = "nvv4l2decoder ! nvvidconv ! video/x-raw,format=BGRx"
    else:
        decode = "avdec_h264"
    location = url.replace("\\", "\\\\").replace('"', '\\"')
    return (
        f'rtspsrc location="{location}" latency=200 ! rtph264depay ! h264parse ! '
        f"{decode} ! videoconvert ! video/x-raw,format=BGR ! "
        "appsink drop=true max-buffers=1 sync=false"
    )


class ThreadedCapture:
    """Reads a capture object on a thread and serves only the newest frame."""

    def __init__(self, capture, *, clock: Callable[[], float] = time.monotonic) -> None:
        self._capture = capture
        self._clock = clock
        self._lock = threading.Lock()
        self._latest: Frame | None = None
        self._stop = threading.Event()
        self._thread = threading.Thread(target=self._pump, daemon=True, name="rtsp-reader")
        self._thread.start()

    def _pump(self) -> None:
        try:
            while not self._stop.is_set():
                ok, image = self._capture.read()
                if not ok or image is None:
                    time.sleep(0.02)
                    continue
                frame = Frame(image=image, timestamp=self._clock())
                with self._lock:
                    self._latest = frame
        except Exception:
            pass
        finally:
            self._capture.release()

    def read(self) -> Frame | None:
        with self._lock:
            frame, self._latest = self._latest, None
        return frame

    def close(self) -> None:
        self._stop.set()
        # A read blocked in the driver cannot be interrupted; the daemon
        # thread releases the capture when it returns.
        self._thread.join(timeout=1.0)


class OpenCvSource(ThreadedCapture):
    """A file or RTSP stream through OpenCV (GStreamer on the Jetson)."""

    def __init__(
        self, target: str | int, *, gstreamer: bool = False, decoder: str = "nvidia",
    ) -> None:
        import cv2

        if isinstance(target, str) and gstreamer:
            capture = cv2.VideoCapture(gstreamer_pipeline(target, decoder), cv2.CAP_GSTREAMER)
        else:
            capture = cv2.VideoCapture(target, cv2.CAP_ANY)
        super().__init__(capture)


class FileSource(OpenCvSource):
    def __init__(self, path: str) -> None:
        super().__init__(path)


class RtspSource(OpenCvSource):
    def __init__(self, url: str, *, gstreamer: bool = True, decoder: str = "nvidia") -> None:
        super().__init__(url, gstreamer=gstreamer, decoder=decoder)


class ReconnectingSource:
    def __init__(
        self,
        factory: Callable[[], FrameSource],
        *,
        stall_seconds: float = 10.0,
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        self._factory = factory
        self._stall_seconds = stall_seconds
        self._clock = clock
        self._source: FrameSource | None = None
        self._last_frame: float | None = None
        self._connected_at: float | None = None
        self._attempt = 0
        self._got_frame = False
        self._next_connect = 0.0
        self.reconnects = 0

    @property
    def connected(self) -> bool:
        """Frames arrive: an open stream without images is a dead camera."""
        return self._source is not None and self._got_frame

    def read(self) -> Frame | None:
        now = self._clock()
        if self._source is not None and self._last_frame is not None:
            if now - self._last_frame > self._stall_seconds:
                self._teardown(now)
        if self._source is None:
            if now < self._next_connect:
                return None
            try:
                self._source = self._factory()
                self._connected_at = now
                self._last_frame = now
                self._got_frame = False
                self.reconnects += 1
            except Exception as error:
                log.warning("camera connect failed: %s", error)
                self._schedule(now)
                return None
        frame = self._source.read()
        if frame is None or frame.image is None:
            return None
        self._last_frame = now
        self._got_frame = True
        if self._connected_at is not None and now - self._connected_at >= 30:
            self._attempt = 0
        return frame

    def close(self) -> None:
        if self._source is not None:
            self._source.close()
        self._source = None

    def _teardown(self, now: float) -> None:
        if self._source is not None:
            self._source.close()
        self._source = None
        self._schedule(now)

    def _schedule(self, now: float) -> None:
        delay = min(float(2 ** min(self._attempt, 16)), 30.0)
        self._attempt += 1
        self._next_connect = now + max(0.0, delay)
