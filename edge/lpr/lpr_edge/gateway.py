"""Device-gateway client: sequence, replay, clock skew and retries.

``seq = (boot_counter << 32) | n`` with the boot counter persisted atomically
at start-up. A replay response adopts the server's ``last_seq`` (one retry), a
clock-skew response syncs with ``/v1/time`` (one retry), only 400/422 drop
a read (401/403/408/409/429 and 5xx keep it queued, honouring Retry-After) and the same ``client_ref`` is the idempotency key on every
attempt. TLS is always verified.
"""

from __future__ import annotations

import http.client
import json
import logging
import os
import urllib.error
import urllib.request
import random as random_module
import ssl
import tempfile
import time
from dataclasses import dataclass
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime
from pathlib import Path
from typing import Callable

from .config import GatewayConfig


log = logging.getLogger(__name__)

MAX_BOOT = (1 << 21) - 1  # kMaxBoot in the C++ device core
MAX_SEQ = 1 << 53  # JSON-safe integer bound
DROP_STATUSES = frozenset({400, 422})
MAX_BACKOFF_EXPONENT = 16
MAX_RETRY_AFTER_S = 3600.0


@dataclass(frozen=True)
class Response:
    status: int
    body: dict | None = None
    retry_after: float | None = None


class GatewayError(Exception):
    pass


class RetryableError(GatewayError):
    """Network error, 5xx, auth or throttle: keep the row queued and back off."""

    def __init__(
        self,
        message: str = "",
        retry_after: float | None = None,
        status: int | None = None,
    ) -> None:
        super().__init__(message)
        self.retry_after = retry_after
        # None when the gateway did not answer at all.
        self.status = status


class NonRetryableError(GatewayError):
    """The server rejected the read: drop it (no point retrying)."""


Transport = Callable[[str, str, dict[str, str], bytes | None], Response]


def _valid_boot(value: object) -> int:
    if isinstance(value, bool) or not isinstance(value, int):
        return 0
    return value if 0 <= value <= MAX_BOOT else 0


class GatewayState:
    def __init__(self, path: str | Path) -> None:
        self.path = Path(path)
        self.boot_counter = self._load()
        self.boot_counter = min(self.boot_counter + 1, MAX_BOOT)
        self.save()

    def _load(self) -> int:
        try:
            data = json.loads(self.path.read_text(encoding="utf-8"))
            return _valid_boot(data.get("boot_counter", 0))
        except FileNotFoundError:
            return 0
        except (OSError, ValueError, AttributeError):
            log.warning("state file unreadable; the server will re-sync the sequence")
            return 0

    def save(self) -> None:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        handle, temp = tempfile.mkstemp(dir=self.path.parent)
        try:
            with os.fdopen(handle, "w", encoding="utf-8") as stream:
                json.dump({"boot_counter": self.boot_counter}, stream)
                stream.flush()
                os.fsync(stream.fileno())
            os.replace(temp, self.path)
            _fsync_dir(self.path.parent)
        finally:
            if os.path.exists(temp):
                os.unlink(temp)


def _fsync_dir(directory: Path) -> None:
    descriptor = os.open(directory, os.O_RDONLY)
    try:
        os.fsync(descriptor)
    finally:
        os.close(descriptor)


class GatewayClient:
    def __init__(
        self,
        config: GatewayConfig,
        state: GatewayState,
        transport: Transport,
        *,
        api_key: str | None = None,
        wall: Callable[[], float] = time.time,
        jitter: Callable[[], float] = random_module.random,
    ) -> None:
        self.config = config
        self.state = state
        self.transport = transport
        self.wall = wall
        self.jitter = jitter
        self._api_key = api_key
        self._counter = 0
        self._offset = 0.0

    @property
    def api_key(self) -> str:
        if self._api_key is None:
            self._api_key = Path(self.config.api_key_file).read_text(encoding="utf-8").strip()
        return self._api_key

    def next_seq(self) -> int:
        self._counter += 1
        return (self.state.boot_counter << 32) | self._counter

    def timestamp(self) -> int:
        return int(self.wall() + self._offset)

    def headers(self, client_ref: str) -> dict[str, str]:
        return {
            "X-Device-Key": self.api_key,
            "X-Device-Seq": str(self.next_seq()),
            "X-Device-Timestamp": str(self.timestamp()),
            "X-Device-Firmware": self.config.firmware_version,
            "Idempotency-Key": client_ref,
            "Content-Type": "application/json",
        }

    def _request(
        self,
        method: str,
        path: str,
        headers: Callable[[], dict[str, str]],
        body: bytes,
    ) -> Response:
        """One request, with one recovery from a replay or a wrong clock."""
        url = f"{self.config.url}{path}"
        response = self.transport(method, url, headers(), body)
        error = _error(response)
        if response.status >= 300 and error == "DeviceReplayError":
            self._adopt_last_seq(response.body or {})
        elif response.status >= 300 and error == "DeviceClockSkewError":
            self._sync_clock()
        else:
            return response
        return self.transport(method, url, headers(), body)

    def post_read(self, payload: dict) -> Response:
        reference = str(payload.get("client_ref", ""))
        body = json.dumps(payload).encode("utf-8")
        response = self._request(
            "POST", "/v1/lpr/reads", lambda: self.headers(reference), body)
        if 200 <= response.status < 300:
            return response
        raise _classify(response, _error(response))

    def put_snapshot(self, event_id: int, jpeg: bytes) -> Response:
        response = self._request(
            "PUT",
            f"/v1/lpr/events/{event_id}/snapshot",
            lambda: self._signed("image/jpeg"),
            jpeg,
        )
        if 200 <= response.status < 300:
            return response
        error = _error(response)
        if error == "SnapshotAlreadyAttachedError":
            return response
        raise _classify(response, error)

    def post_heartbeat(self, status: dict) -> Response:
        response = self._request(
            "POST",
            "/v1/heartbeat",
            lambda: self._signed("application/json"),
            json.dumps({"status": status}).encode("utf-8"),
        )
        if 200 <= response.status < 300:
            return response
        raise _classify(response, _error(response))

    def _signed(self, content_type: str) -> dict[str, str]:
        return {
            "X-Device-Key": self.api_key,
            "X-Device-Seq": str(self.next_seq()),
            "X-Device-Timestamp": str(self.timestamp()),
            "X-Device-Firmware": self.config.firmware_version,
            "Content-Type": content_type,
        }

    def backoff(self, attempt: int) -> float:
        base = min(float(2 ** min(max(attempt, 0), MAX_BACKOFF_EXPONENT)), 30.0)
        return min(30.0, base * (0.8 + 0.4 * self.jitter()))

    def tls_context(self) -> ssl.SSLContext:
        context = ssl.create_default_context(cafile=self.config.ca_file)
        context.check_hostname = True
        context.verify_mode = ssl.CERT_REQUIRED
        return context

    def _adopt_last_seq(self, body: dict) -> None:
        last_seq = body.get("last_seq")
        if isinstance(last_seq, bool) or not isinstance(last_seq, int) \
                or not 0 <= last_seq < MAX_SEQ:
            raise RetryableError("replay response without a usable last_seq")
        self.state.boot_counter = min(
            max(self.state.boot_counter, (last_seq >> 32) + 1), MAX_BOOT)
        self.state.save()
        self._counter = 0

    def _sync_clock(self) -> None:
        response = self.transport("GET", f"{self.config.url}/v1/time", {}, None)
        if response.status != 200 or not isinstance(response.body, dict):
            raise RetryableError("clock sync failed")
        server_time = response.body.get("server_time")
        if not isinstance(server_time, str):
            raise RetryableError("clock sync failed")
        moment = datetime.fromisoformat(server_time.replace("Z", "+00:00"))
        self._offset = moment.timestamp() - self.wall()


def urllib_transport(
    *,
    timeout: float = 15.0,
    context: ssl.SSLContext | None = None,
) -> Transport:
    """Production transport with TLS verification (system CA or pinned file)."""

    def send(method: str, url: str, headers: dict[str, str], body: bytes | None) -> Response:
        request = urllib.request.Request(url, data=body, headers=headers, method=method)
        try:
            with urllib.request.urlopen(
                request, timeout=timeout, context=context
            ) as response:
                return Response(response.status, _json_object(response.read(), strict=True))
        except urllib.error.HTTPError as error:
            return _http_error(error)
        except (OSError, http.client.HTTPException, ValueError) as error:
            raise RetryableError(str(error)) from error

    return send


def _http_error(error: urllib.error.HTTPError) -> Response:
    try:
        parsed = _json_object(error.read(), strict=False)
    except (OSError, http.client.HTTPException):
        parsed = {}
    return Response(error.code, parsed, _retry_after(error.headers))


def _json_object(raw: bytes, *, strict: bool) -> dict:
    if not raw:
        return {}
    try:
        parsed = json.loads(raw)
    except ValueError:
        if strict:
            raise
        return {}
    if isinstance(parsed, dict):
        return parsed
    if strict:
        raise ValueError("response body is not a JSON object")
    return {}


def _retry_after(headers: object, now: datetime | None = None) -> float | None:
    """Seconds to wait, from either form of the header (RFC 9110 10.2.3)."""
    value = headers.get("Retry-After") if headers is not None else None  # type: ignore[attr-defined]
    if value is None:
        return None
    try:
        seconds = float(value)
    except ValueError:
        try:
            moment = parsedate_to_datetime(value)
        except (TypeError, ValueError):
            return None
        if moment.tzinfo is None:
            moment = moment.replace(tzinfo=timezone.utc)
        seconds = (moment - (now or datetime.now(timezone.utc))).total_seconds()
    return min(max(seconds, 0.0), MAX_RETRY_AFTER_S) if seconds == seconds else None


def _classify(response: Response, error: str) -> GatewayError:
    reason = error or f"HTTP {response.status}"
    if response.status in DROP_STATUSES:
        return NonRetryableError(reason)
    return RetryableError(
        reason, retry_after=response.retry_after, status=response.status)


def _error(response: Response) -> str:
    body = response.body
    if isinstance(body, dict):
        for key in ("error", "message"):
            value = body.get(key)
            if isinstance(value, str):
                return value
    return ""
