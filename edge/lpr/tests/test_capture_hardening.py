import threading
import time

import numpy as np

from lpr_edge.capture import ReconnectingSource, ThreadedCapture, gstreamer_pipeline


class SlowCapture:
    """Second read blocks until released, like a dead RTSP socket."""

    def __init__(self):
        self.gate = threading.Event()
        self.calls = 0
        self.released = False

    def read(self):
        self.calls += 1
        if self.calls == 1:
            return True, np.zeros((2, 2), np.uint8)
        self.gate.wait(5)
        return False, None

    def release(self):
        self.released = True


def test_read_never_blocks_and_returns_latest_once():
    cap = SlowCapture()
    source = ThreadedCapture(cap, clock=lambda: 42.0)
    deadline = time.time() + 2
    frame = None
    while frame is None and time.time() < deadline:
        frame = source.read()
    assert frame is not None and frame.timestamp == 42.0
    start = time.time()
    assert source.read() is None  # same frame is not served twice, no blocking
    assert time.time() - start < 0.5
    source.close()
    cap.gate.set()


def test_stalled_reader_is_detected_by_the_reconnecting_wrapper():
    now = [0.0]
    caps = []

    def factory():
        cap = SlowCapture()
        caps.append(cap)
        return ThreadedCapture(cap, clock=lambda: now[0])

    source = ReconnectingSource(factory, stall_seconds=10.0, clock=lambda: now[0])
    deadline = time.time() + 2
    while source.read() is None and time.time() < deadline:
        pass
    now[0] = 20.0
    source.read()
    assert source.reconnects == 1 and not source.connected
    for cap in caps:
        cap.gate.set()


def test_backoff_exponent_is_clamped():
    source = ReconnectingSource(lambda: 1 / 0, clock=lambda: 0.0)
    source._attempt = 100000
    source.read()
    assert source._next_connect <= 30.0


def test_pipeline_drops_old_buffers_and_picks_decoder():
    nv = gstreamer_pipeline("rtsp://u:p@h/s", "nvidia")
    sw = gstreamer_pipeline("rtsp://u:p@h/s", "software")
    for text in (nv, sw):
        assert "appsink drop=true max-buffers=1" in text
    assert "nvv4l2decoder" in nv and "avdec_h264" in sw and "nvh264dec" not in nv
