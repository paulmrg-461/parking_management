import logging
import os
import socket
import threading

import numpy as np
import pytest

from lpr_edge.capture import Frame
from lpr_edge.logs import redact
from lpr_edge.runner import Notifier, Runner, check_gateway_url


def test_redact_rtsp_credentials():
    assert "secret" not in redact("open rtsp://admin:secret@10.0.0.2:554/s failed")
    assert redact("rtsps://a@h/x") == "rtsps://***@h/x"


def test_https_required_unless_insecure():
    check_gateway_url("https://g/x", insecure_dev=False)
    with pytest.raises(ValueError):
        check_gateway_url("http://g/x", insecure_dev=False)
    check_gateway_url("http://g/x", insecure_dev=True)


def test_notifier_sends_to_socket(tmp_path):
    path = str(tmp_path / "n.sock")
    server = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    server.bind(path)
    server.settimeout(2)
    Notifier(path).send("READY=1")
    assert server.recv(64) == b"READY=1"
    server.close()


def test_notifier_without_socket_is_a_noop():
    Notifier(None).send("READY=1")


class FakeService:
    def __init__(self, fail=False):
        self.calls = []
        self.fail = fail

    def process(self, frame, now):
        if self.fail:
            raise RuntimeError("boom")
        self.calls.append("process")

    def drain(self, now):
        self.calls.append("drain")
        return 0

    def prune(self, a, b, now):
        self.calls.append("prune")

    def heartbeat(self, *, now, camera_up, fps):
        self.calls.append("hb")
        return {"uptime_s": 1}


class FakeSource:
    connected = True

    def read(self):
        return Frame(np.zeros((2, 2), np.uint8), 0.0)

    def close(self):
        pass


class FakeGateway:
    def __init__(self):
        self.beats = []

    def post_heartbeat(self, payload):
        self.beats.append(payload)


class Sent:
    def __init__(self):
        self.msgs = []

    def send(self, m):
        self.msgs.append(m)


def runner(service, notifier, gateway):
    return Runner(service=service, source=FakeSource(), gateway=gateway, notifier=notifier,
                  heartbeat_s=60, prune_s=30, max_age_s=900, max_rows=10)


def test_step_runs_cadence_and_notifies():
    svc, note, gw = FakeService(), Sent(), FakeGateway()
    r = runner(svc, note, gw)
    r.step(mono=0.0, wall=1000.0)
    assert "hb" in svc.calls and "prune" in svc.calls and gw.beats
    assert "WATCHDOG=1" in note.msgs
    svc.calls.clear()
    r.step(mono=1.0, wall=1001.0)
    assert "hb" not in svc.calls


def test_iteration_errors_are_logged_and_the_loop_continues(caplog):
    svc, note, gw = FakeService(fail=True), Sent(), FakeGateway()
    r = runner(svc, note, gw)
    with caplog.at_level(logging.ERROR):
        r.step(mono=0.0, wall=1000.0)
    assert "boom" in caplog.text or "iteration" in caplog.text
    assert "WATCHDOG=1" in note.msgs


def test_run_sends_ready_then_stops():
    svc, note, gw = FakeService(), Sent(), FakeGateway()
    r = runner(svc, note, gw)
    stop = threading.Event()
    stop.set()
    r.run(stop)
    assert note.msgs[0] == "READY=1" and note.msgs[-1] == "STOPPING=1"


def test_heartbeat_failure_does_not_raise():
    class Bad(FakeGateway):
        def post_heartbeat(self, payload):
            raise RuntimeError("down")
    r = runner(FakeService(), Sent(), Bad())
    r.step(mono=0.0, wall=1000.0)
