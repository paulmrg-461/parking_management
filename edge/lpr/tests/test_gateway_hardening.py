import http.client
import json
import os
from pathlib import Path

import pytest

from lpr_edge.config import GatewayConfig
from lpr_edge import gateway as gw
from lpr_edge.gateway import (
    GatewayClient, GatewayState, NonRetryableError, Response, RetryableError,
    urllib_transport,
)


def cfg(tmp_path):
    key = tmp_path / "k"
    key.write_text("pkd")
    return GatewayConfig(url="https://g.example/f", api_key_file=str(key), firmware_version="t")


class Fake:
    def __init__(self, responses):
        self.responses = list(responses)
        self.calls = []

    def __call__(self, method, url, headers, body):
        self.calls.append((method, url, dict(headers), body))
        return self.responses.pop(0) if self.responses else Response(200, {})


def make(tmp_path, responses):
    state = GatewayState(tmp_path / "s.json")
    return GatewayClient(cfg(tmp_path), state, Fake(responses)), state


@pytest.mark.parametrize("status", [401, 403, 408, 429, 404, 409])
def test_auth_and_throttle_statuses_are_retryable(tmp_path, status):
    client, _ = make(tmp_path, [Response(status, {"error": "X"})])
    with pytest.raises(RetryableError):
        client.post_read({"client_ref": "r"})


@pytest.mark.parametrize("status", [400, 422])
def test_validation_statuses_drop(tmp_path, status):
    client, _ = make(tmp_path, [Response(status, {"error": "InvalidPlateError"})])
    with pytest.raises(NonRetryableError):
        client.post_read({"client_ref": "r"})


def test_retry_after_is_carried(tmp_path):
    client, _ = make(tmp_path, [Response(429, {}, retry_after=42.0)])
    with pytest.raises(RetryableError) as info:
        client.post_read({"client_ref": "r"})
    assert info.value.retry_after == 42.0


def test_backoff_exponent_is_clamped(tmp_path):
    client, _ = make(tmp_path, [])
    assert client.backoff(100000) <= 30.0


@pytest.mark.parametrize("body", [{}, {"last_seq": None}, {"last_seq": "x"},
                                  {"last_seq": 2 ** 53}, {"last_seq": -1}, {"last_seq": True}])
def test_bad_last_seq_is_rejected(tmp_path, body):
    client, state = make(tmp_path, [Response(409, {"error": "DeviceReplayError", **body})])
    before = state.boot_counter
    with pytest.raises(RetryableError):
        client.post_read({"client_ref": "r"})
    assert state.boot_counter == before


def test_adoption_never_goes_backwards(tmp_path):
    state = GatewayState(tmp_path / "s.json")
    state.boot_counter = 50
    client = GatewayClient(cfg(tmp_path), state, Fake([
        Response(409, {"error": "DeviceReplayError", "last_seq": (3 << 32) | 1}),
        Response(200, {}),
    ]))
    client.post_read({"client_ref": "r"})
    assert state.boot_counter == 50


def test_adoption_caps_the_boot_counter(tmp_path):
    client, state = make(tmp_path, [
        Response(409, {"error": "DeviceReplayError", "last_seq": (((1 << 21) - 1) << 32)}),
        Response(200, {}),
    ])
    client.post_read({"client_ref": "r"})
    assert state.boot_counter == (1 << 21) - 1


def test_corrupt_state_does_not_crash(tmp_path):
    path = tmp_path / "s.json"
    path.write_text("{not json")
    state = GatewayState(path)
    assert state.boot_counter == 1
    assert json.loads(path.read_text())["boot_counter"] == 1


@pytest.mark.parametrize("raw", ["[]", '{"boot_counter": "x"}', '{"boot_counter": -5}',
                                 '{"boot_counter": 99999999999}'])
def test_odd_state_values_fall_back(tmp_path, raw):
    path = tmp_path / "s.json"
    path.write_text(raw)
    assert 1 <= GatewayState(path).boot_counter <= (1 << 21) - 1


def test_state_save_fsyncs_the_directory(tmp_path, monkeypatch):
    synced = []
    real = os.fsync
    monkeypatch.setattr(os, "fsync", lambda fd: (synced.append(fd), real(fd))[1])
    GatewayState(tmp_path / "s.json")
    assert len(synced) >= 2


class Boom:
    def __init__(self, exc=None, raw=b"{}", status=200):
        self.exc, self.raw, self.status = exc, raw, status

    def __enter__(self):
        if self.exc:
            raise self.exc
        return self

    def __exit__(self, *a):
        return False

    def read(self):
        if isinstance(self.raw, Exception):
            raise self.raw
        return self.raw


@pytest.mark.parametrize("raw,exc", [
    (b"<html>", None), (b"[1]", None),
    (http.client.IncompleteRead(b"x"), None),
    (b"{}", ConnectionResetError()), (b"{}", http.client.BadStatusLine("x")),
])
def test_transport_maps_failures_to_retryable(monkeypatch, raw, exc):
    monkeypatch.setattr(gw.urllib.request, "urlopen", lambda *a, **k: Boom(exc, raw))
    with pytest.raises(RetryableError):
        urllib_transport()("POST", "https://x", {}, b"")


def test_post_heartbeat_wraps_status(tmp_path):
    client, _ = make(tmp_path, [Response(200, {})])
    client.post_heartbeat({"uptime_s": 1})
    method, url, _, body = client.transport.calls[0]
    assert url.endswith("/v1/heartbeat") and json.loads(body) == {"status": {"uptime_s": 1}}


def test_timestamp_uses_offset(tmp_path):
    client, _ = make(tmp_path, [])
    client._offset = 100.0
    assert client.timestamp() == int(client.wall() + 100)
