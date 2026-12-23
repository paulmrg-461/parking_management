"""Detector latency in the heartbeat and both forms of ``Retry-After``."""

from datetime import datetime, timedelta, timezone
from email.utils import format_datetime

import numpy as np
import pytest

from lpr_edge.capture import Frame
from lpr_edge.gateway import MAX_RETRY_AFTER_S, _retry_after
from lpr_edge.health import LatencyWindow
from test_service import build

NOW = datetime(2026, 10, 21, 7, 28, tzinfo=timezone.utc)


def test_window_reports_the_nearest_rank_p95():
    window = LatencyWindow()
    for sample in range(1, 101):
        window.add(float(sample))
    assert window.p95() == 95.0


def test_empty_window_is_zero_and_old_samples_leave():
    window = LatencyWindow(maxlen=2)
    assert window.p95() == 0.0
    for sample in (900.0, 1.0, 2.0):
        window.add(sample)
    assert window.p95() == 2.0


def test_heartbeat_carries_the_measured_latency(tmp_path):
    service, _, _ = build(tmp_path, "http://127.0.0.1:1")
    ticks = iter([10.0, 10.025])
    service.monotonic = lambda: next(ticks)
    service.process(Frame(np.zeros((80, 120, 3), dtype=np.uint8), 0.0), 0.0)
    beat = service.heartbeat(now=5.0, camera_up=True, fps=1.0)
    assert beat["detector_ms_p95"] == 25.0


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        ("30", 30.0),
        (format_datetime(NOW + timedelta(seconds=90), usegmt=True), 90.0),
        (format_datetime(NOW - timedelta(seconds=90), usegmt=True), 0.0),
        (format_datetime(NOW + timedelta(days=9), usegmt=True), MAX_RETRY_AFTER_S),
        ("999999", MAX_RETRY_AFTER_S),
        ("soon", None),
        ("nan", None),
        (None, None),
    ],
)
def test_retry_after_forms(value, expected):
    headers = {} if value is None else {"Retry-After": value}
    assert _retry_after(headers, NOW) == expected


def test_no_headers_means_no_hint():
    assert _retry_after(None) is None
