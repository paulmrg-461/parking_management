"""The long-running ``--config`` mode: capture -> service -> gateway, with systemd.

``Runner.step`` is one loop iteration (testable with fakes); ``run`` repeats it
until the stop event is set. Every iteration is wrapped log-and-continue so one
bad frame, model answer or network blip never ends the service; ``WATCHDOG=1``
is sent each iteration, so a hung loop still gets the unit restarted.
"""

from __future__ import annotations

import logging
import os
import socket
import threading
import time
from dataclasses import dataclass, field
from typing import Any

log = logging.getLogger(__name__)
IDLE_SLEEP_S = 0.02


def check_gateway_url(url: str, *, insecure_dev: bool) -> None:
    if url.startswith("https://"):
        return
    if insecure_dev and url.startswith("http://"):
        log.warning("INSECURE: gateway over plain http (--insecure-dev)")
        return
    raise ValueError("gateway URL must be https (http only with --insecure-dev)")


class Notifier:
    """sd_notify over NOTIFY_SOCKET (stdlib only); a no-op outside systemd."""

    def __init__(self, path: str | None = None) -> None:
        self._path = path if path is not None else os.environ.get("NOTIFY_SOCKET")

    def send(self, message: str) -> None:
        if not self._path:
            return
        address = "\0" + self._path[1:] if self._path.startswith("@") else self._path
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as sock:
                sock.settimeout(1.0)
                sock.connect(address)
                sock.sendall(message.encode("ascii"))
        except OSError as error:
            log.warning("sd_notify failed: %s", error)


@dataclass
class Runner:
    service: Any
    source: Any
    gateway: Any
    notifier: Notifier
    heartbeat_s: float
    prune_s: float
    max_age_s: int
    max_rows: int
    _next_heartbeat: float = field(default=0.0, init=False)
    _next_prune: float = field(default=0.0, init=False)
    _frames: int = field(default=0, init=False)
    _window_start: float | None = field(default=None, init=False)
    _fps: float = field(default=0.0, init=False)

    def step(self, mono: float, wall: float) -> bool:
        """One iteration; returns True when a frame was handled."""
        handled = False
        try:
            handled = self._frame_step(mono)
            self.service.drain(wall)
            self._maintain(mono, wall)
        except Exception:
            log.exception("loop iteration failed; continuing")
        self.notifier.send("WATCHDOG=1")
        return handled

    def _frame_step(self, mono: float) -> bool:
        frame = self.source.read()
        if frame is None:
            return False
        self._count_frame(mono)
        self.service.process(frame, mono)
        return True

    def _count_frame(self, mono: float) -> None:
        if self._window_start is None:
            self._window_start = mono
        self._frames += 1
        elapsed = mono - self._window_start
        if elapsed >= 10.0:
            self._fps = self._frames / elapsed
            self._frames, self._window_start = 0, mono

    def _maintain(self, mono: float, wall: float) -> None:
        if mono >= self._next_prune:
            self._next_prune = mono + self.prune_s
            self.service.prune(self.max_age_s, self.max_rows, wall)
        if mono >= self._next_heartbeat:
            self._next_heartbeat = mono + self.heartbeat_s
            self._beat(mono)

    def _beat(self, mono: float) -> None:
        try:
            payload = self.service.heartbeat(
                now=mono, camera_up=bool(self.source.connected), fps=self._fps)
            self.gateway.post_heartbeat(payload)
        except Exception as error:
            log.warning("heartbeat failed: %s", error)

    def run(self, stop: threading.Event) -> None:
        self.notifier.send("READY=1")
        try:
            while not stop.is_set():
                if not self.step(time.monotonic(), time.time()):
                    stop.wait(IDLE_SLEEP_S)
        finally:
            self.notifier.send("STOPPING=1")
            self.source.close()
