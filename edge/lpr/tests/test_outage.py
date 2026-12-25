"""Outages, wrong clocks and colours: what a camera meets in the field."""

import io
import json

import numpy as np
import pytest
from PIL import Image

from lpr_edge import __main__ as cli
from lpr_edge.capture import ReconnectingSource
from lpr_edge.gateway import GatewayClient, GatewayState, Response, RetryableError
from lpr_edge.vlm import VlmClient, VlmPlateOcr
from test_capture import Clock, FakeSource
from test_gateway import FakeTransport, client, config
from test_service_hardening import svc


class Link:
    """A gateway client whose network can be cut."""

    def __init__(self, response=None, cost_s=0.0):
        self.error, self.snapshot_error = None, None
        self.response = response or Response(200, {})
        self.reads, self.snapshots = [], []
        self.clock, self.cost_s = 0.0, cost_s

    def post_read(self, payload):
        self.reads.append(payload["client_ref"])
        self.clock += self.cost_s
        if self.error:
            raise self.error
        return self.response

    def put_snapshot(self, event_id, jpeg):
        self.snapshots.append(event_id)
        if self.snapshot_error:
            raise self.snapshot_error

    def backoff(self, attempts):
        return 2.0

    def timestamp(self):
        return 5000


def fill(service, count, snapshot=None):
    for index in range(count):
        service.outbox.enqueue(
            "read", json.dumps({"client_ref": f"r{index}"}),
            snapshot=snapshot, client_ref=f"r{index}", now=1000.0)


def test_an_outage_costs_one_attempt_per_backoff_not_one_per_row(tmp_path):
    link = Link()
    link.error = RetryableError("timed out")
    service = svc(tmp_path, link)
    fill(service, 5)
    for _ in range(5):
        service.drain(1000.0)
    assert link.reads == ["r0"]
    link.error = None
    assert service.drain(1002.0) == 5


def test_a_row_the_server_refuses_does_not_hold_the_others(tmp_path):
    link = Link()
    link.error = RetryableError("HTTP 502", status=502)
    service = svc(tmp_path, link)
    fill(service, 2)
    service.drain(1000.0)
    service.drain(1000.0)
    assert link.reads == ["r0", "r1"]


def test_a_slow_link_leaves_time_for_the_watchdog(tmp_path):
    link = Link(cost_s=7.0)
    service = svc(tmp_path, link)
    service.monotonic = lambda: link.clock
    fill(service, 20)
    service.drain(1000.0)
    assert link.clock <= 21.0
    assert service.outbox.depth() >= 17


def test_a_snapshot_lost_on_the_way_is_sent_again(tmp_path):
    link = Link(Response(200, {"event": {"id": 7}, "snapshot_wanted": True}))
    link.snapshot_error = RetryableError("reset")
    service = svc(tmp_path, link)
    fill(service, 1, snapshot=b"\xff\xd8\xff")
    assert service.drain(1000.0) == 0
    assert service.outbox.depth() == 1
    link.snapshot_error = None
    assert service.drain(1002.0) == 1
    assert link.snapshots == [7, 7]


@pytest.mark.parametrize("status", [404, 413])
def test_a_refused_snapshot_does_not_block_the_queue(tmp_path, status):
    link = Link(Response(200, {"event": {"id": 7}, "snapshot_wanted": True}))
    link.snapshot_error = RetryableError("no", status=status)
    service = svc(tmp_path, link)
    fill(service, 1, snapshot=b"\xff\xd8\xff")
    assert service.drain(1000.0) == 1
    assert service.outbox.depth() == 0


def test_a_snapshot_that_never_works_is_given_up(tmp_path):
    link = Link(Response(200, {"event": {"id": 7}, "snapshot_wanted": True}))
    link.snapshot_error = RetryableError("HTTP 502", status=502)
    service = svc(tmp_path, link)
    fill(service, 1, snapshot=b"\xff\xd8\xff")
    for step in range(20):
        service.drain(1000.0 + 10 * step)
    assert service.outbox.depth() == 0
    assert len(link.snapshots) <= 6


@pytest.mark.parametrize("call", [
    lambda g: g.post_heartbeat({"uptime_s": 1}),
    lambda g: g.put_snapshot(4, b"\xff\xd8\xff"),
])
def test_every_request_recovers_from_a_replay_and_a_wrong_clock(tmp_path, call):
    replay = FakeTransport([
        Response(409, {"error": "DeviceReplayError", "last_seq": (7 << 32) | 9}),
        Response(200, {}),
    ])
    gateway = GatewayClient(config(tmp_path), GatewayState(tmp_path / "s1.json"), replay)
    assert call(gateway).status == 200
    assert int(replay.calls[-1][2]["X-Device-Seq"]) >> 32 == 8

    skew = FakeTransport([
        Response(400, {"error": "DeviceClockSkewError"}),
        Response(200, {"server_time": "1970-01-01T00:18:20+00:00"}),
        Response(200, {}),
    ])
    gateway = client(tmp_path, [])
    gateway.transport = skew
    assert call(gateway).status == 200
    assert int(skew.calls[-1][2]["X-Device-Timestamp"]) == 1100


def test_a_camera_that_never_sent_a_frame_is_not_connected():
    source = ReconnectingSource(lambda: FakeSource([]), clock=Clock())
    source.read()
    assert source.connected is False


def _pixel(jpeg):
    return Image.open(io.BytesIO(jpeg)).convert("RGB").getpixel((8, 8))


def test_camera_frames_keep_their_colours_in_the_evidence():
    blue_bgr = np.zeros((16, 16, 3), np.uint8)
    blue_bgr[:, :, 0] = 255
    red, _, blue = _pixel(cli.encode_bgr_jpeg(blue_bgr))
    assert blue > 200 and red < 60


def test_the_vision_model_gets_the_real_colours():
    sent = []
    vlm = VlmClient(transport=lambda u, body, h: sent.append(body) or {}, bgr=True)
    blue_bgr = np.zeros((16, 16, 3), np.uint8)
    blue_bgr[:, :, 0] = 255
    VlmPlateOcr(vlm).read(blue_bgr)
    import base64
    url = sent[0]["messages"][1]["content"][1]["image_url"]["url"]
    red, _, blue = _pixel(base64.b64decode(url.split(",", 1)[1]))
    assert blue > 200 and red < 60
