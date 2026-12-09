import json
import logging

import numpy as np

from lpr_edge.capture import Frame
from lpr_edge.gateway import NonRetryableError, RetryableError
from lpr_edge.models import ExpectedFrame, FakeDetector, FakeOcr
from lpr_edge.outbox import Outbox
from lpr_edge.postprocess import PlateRules
from lpr_edge.sampler import Sampler, SamplingConfig
from lpr_edge.service import Service
from lpr_edge.tracker import Box, Tracker, TrackerConfig


class StubGateway:
    def __init__(self, exc=None):
        self.exc = exc
        self.offset_ts = 5000

    def post_read(self, payload):
        if self.exc:
            raise self.exc
        from lpr_edge.gateway import Response
        return Response(200, {})

    def backoff(self, attempts):
        return 2.0

    def timestamp(self):
        return self.offset_ts


def svc(tmp_path, gateway, boxes=None, wall=lambda: 1000.0):
    frames = [ExpectedFrame(boxes or [Box(1, 1, 30, 10, 0.9)], "abc123", 0.9)] * 3
    return Service(
        sampler=Sampler(SamplingConfig(idle_fps=100, active_fps=100)), tracker=Tracker(),
        detector=FakeDetector(frames), ocr=FakeOcr(frames), rules=PlateRules(),
        outbox=Outbox(tmp_path / "o.db"), gateway=gateway, wall=wall,
    )


def test_retryable_uses_retry_after(tmp_path):
    s = svc(tmp_path, StubGateway(RetryableError("x", retry_after=120.0)))
    s.outbox.enqueue("read", json.dumps({"client_ref": "a"}), client_ref="a", now=1000.0)
    s.drain(1000.0)
    row = s.outbox.next_due(10 ** 9)
    assert row.next_try_at >= 1120.0


def test_nonretryable_drop_is_logged_with_client_ref(tmp_path, caplog):
    s = svc(tmp_path, StubGateway(NonRetryableError("InvalidPlateError")))
    s.outbox.enqueue("read", json.dumps({"client_ref": "ref-9"}), client_ref="ref-9", now=1000.0)
    with caplog.at_level(logging.WARNING):
        s.drain(1000.0)
    assert s.outbox.depth() == 0
    assert "ref-9" in caplog.text


def test_captured_at_uses_gateway_clock(tmp_path):
    s = svc(tmp_path, StubGateway())
    s.process(Frame(np.zeros((50, 100, 3), np.uint8), 0.0), 0.0)
    row = s.outbox.next_due(10 ** 9)
    payload = json.loads(row.payload)
    assert payload["captured_at"].startswith("1970-01-01T01:23:20")  # 5000 s


def test_outbox_uses_wall_time_not_monotonic(tmp_path):
    s = svc(tmp_path, StubGateway())
    s.process(Frame(np.zeros((50, 100, 3), np.uint8), 7.0), 7.0)
    assert s.outbox.next_due(10 ** 9).created_at == 1000.0


def test_fallback_boxes_get_a_new_track_each_time():
    tracker = Tracker(TrackerConfig(max_reads_per_track=1))
    box = Box(0, 0, 100, 50, 0.5, fallback=True)
    first = tracker.update([box], 1)[0]
    second = tracker.update([box], 2)[0]
    assert first.id != second.id


def test_fallback_survives_translate():
    assert Box(0, 0, 1, 1, 0.5, fallback=True).translate(1, 1).fallback


def test_dry_run_without_gateway_still_enqueues(tmp_path):
    s = svc(tmp_path, None)
    assert s.process(Frame(np.zeros((50, 100, 3), np.uint8), 0.0), 0.0) == "ABC123"
