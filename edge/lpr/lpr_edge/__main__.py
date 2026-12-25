"""Run the reference LPR edge service.

    # one still, local vision model, no gateway (prints the plate)
    python -m lpr_edge --image /tmp/plate.png --repeat 1 --dry-run

    # a still posted to the device gateway as a camera device
    python -m lpr_edge --image plate.png --gateway-url http://localhost:8017/functions/v1/device-gateway --insecure-dev \
        --api-key-file /tmp/camera.key --state-file /tmp/lpr-state.json --outbox /tmp/lpr-outbox.db

    # the systemd service: everything comes from lpr.yaml
    python -m lpr_edge --config /etc/lpr-edge/lpr.yaml
"""

from __future__ import annotations

import argparse
import io
import json
import logging
import os
import signal
import sys
import threading
import time

import numpy as np

from .capture import ReconnectingSource, RtspSource
from .config import Config, ConfigError, GatewayConfig, load_config
from .gateway import GatewayClient, GatewayState, urllib_transport
from .logs import configure_logging
from .onnx_detector import OnnxPlateDetector
from .outbox import Outbox
from .postprocess import PlateRules
from .runner import Notifier, Runner, check_gateway_url
from .sampler import Sampler, SamplingConfig
from .service import Service
from .still_source import StillSource
from .tracker import Tracker, TrackerConfig
from .vlm import VlmClient, VlmConfig, VlmPlateDetector, VlmPlateOcr

log = logging.getLogger(__name__)


def encode_jpeg(image: np.ndarray) -> bytes:
    from PIL import Image

    buffer = io.BytesIO()
    Image.fromarray(image).convert("RGB").save(buffer, format="JPEG", quality=85)
    return buffer.getvalue()


def encode_bgr_jpeg(image: np.ndarray) -> bytes:
    """The camera path: OpenCV frames are BGR, a JPEG is RGB."""
    return encode_jpeg(image[:, :, ::-1] if image.ndim == 3 else image)


def build_service(
    *,
    vlm_url: str,
    vlm_model: str,
    outbox: Outbox,
    gateway: GatewayClient | None,
) -> Service:
    client = VlmClient(VlmConfig(base_url=vlm_url, model=vlm_model))
    return Service(
        sampler=Sampler(SamplingConfig(idle_fps=1, active_fps=1, active_hold_s=0)),
        tracker=Tracker(),
        detector=VlmPlateDetector(client, fallback_full_frame=True),
        ocr=VlmPlateOcr(client),
        rules=PlateRules(),
        outbox=outbox,
        gateway=gateway,  # type: ignore[arg-type]
        encoder=encode_jpeg,
        wall=time.time,
    )


def _vlm_client() -> VlmClient:
    return VlmClient(VlmConfig(
        base_url=os.environ.get("LPR_VLM_URL", VlmConfig.base_url),
        model=os.environ.get("LPR_VLM_MODEL", VlmConfig.model),
    ), bgr=True)



def _detector(config: Config, vlm: VlmClient):
    if config.models.detector.engine.endswith('.onnx'):
        return OnnxPlateDetector(config.models.detector)
    return VlmPlateDetector(vlm)


def build_runner(config: Config) -> Runner:
    """Wire the long-running service from a validated ``lpr.yaml``."""
    gateway_config = GatewayConfig(
        url=config.device.url,
        api_key_file=config.device.api_key_file,
        firmware_version=config.device.firmware_version,
        ca_file=config.device.ca_file,
    )
    client = GatewayClient(gateway_config, GatewayState(config.state.path), urllib_transport())
    client.transport = urllib_transport(context=client.tls_context())
    outbox = Outbox(config.queue.path)
    vlm = _vlm_client()
    sampling = config.sampling
    tracking = config.tracking
    service = Service(
        sampler=Sampler(SamplingConfig(
            idle_fps=sampling.idle_fps, active_fps=sampling.active_fps,
            active_hold_s=sampling.active_hold_s,
            motion_threshold=sampling.motion_threshold, roi=sampling.roi,
        )),
        tracker=Tracker(TrackerConfig(
            iou_threshold=tracking.iou_threshold, max_age_frames=tracking.max_age_frames,
            read_interval_ms=tracking.read_interval_ms,
            max_reads_per_track=tracking.max_reads_per_track,
        )),
        detector=_detector(config, vlm),
        ocr=VlmPlateOcr(vlm),
        rules=PlateRules(
            patterns=config.plate.patterns,
            fold_confusables=config.plate.fold_confusables,
            accept_unmatched=config.plate.accept_unmatched,
        ),
        outbox=outbox, gateway=client, encoder=encode_bgr_jpeg, wall=time.time,
    )
    return Runner(
        service=service, source=_rtsp_source(config), gateway=client,
        notifier=Notifier(), heartbeat_s=config.heartbeat_interval_s, prune_s=30.0,
        max_age_s=config.queue.max_age_s, max_rows=config.queue.max_rows,
    )


def _rtsp_source(config: Config) -> ReconnectingSource:
    from pathlib import Path

    url = Path(config.capture.rtsp_url_file).read_text(encoding="utf-8").strip()
    decoder = config.capture.decoder
    return ReconnectingSource(
        lambda: RtspSource(url, decoder=decoder),
        stall_seconds=float(config.capture.stall_seconds),
    )


def run_config(path: str) -> int:
    try:
        config = load_config(path)
    except (ConfigError, OSError) as error:
        sys.stderr.write(f"config error: {error}\n")
        return 78  # EX_CONFIG
    configure_logging(config.log_level)
    runner = build_runner(config)
    stop = threading.Event()
    for name in (signal.SIGTERM, signal.SIGINT):
        signal.signal(name, lambda *_: stop.set())
    log.info("lpr-edge started")
    runner.run(stop)
    runner.service.outbox.close()
    return 0


def _build_gateway(args: argparse.Namespace) -> GatewayClient:
    client = GatewayClient(
        GatewayConfig(
            url=args.gateway_url, api_key_file=args.api_key_file,
            firmware_version=args.firmware,
        ),
        GatewayState(args.state_file),
        urllib_transport(),
    )
    client.transport = urllib_transport(context=client.tls_context())
    return client


def _log_boxes(service: Service, frame) -> None:
    boxes = service.detector.detect(service.sampler.crop(frame.image))
    log.debug("boxes %s", [
        (round(b.x1), round(b.y1), round(b.x2), round(b.y2), b.score) for b in boxes
    ])


def run_image(args: argparse.Namespace) -> int:
    outbox = Outbox(args.outbox)
    gateway = None if args.dry_run else _build_gateway(args)
    service = build_service(
        vlm_url=args.vlm_url, vlm_model=args.vlm_model, outbox=outbox, gateway=gateway)
    source = StillSource(args.image, repeats=max(1, args.repeat))
    plates: list[str] = []
    try:
        for _ in range(max(1, args.repeat)):
            frame = source.read()
            if frame is None:
                break
            # Monotonic for sampler/tracker, wall for the outbox.
            if args.verbose:
                _log_boxes(service, frame)
            plate = service.process(frame, time.monotonic())
            if plate:
                plates.append(plate)
                log.info("plate %s", plate)
            if gateway is not None:
                log.info("drained %d", service.drain(time.time()))
    finally:
        source.close()
        outbox.close()
    sys.stdout.write(json.dumps({"plates": plates, "sensors": False}) + "\n")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--config", help="lpr.yaml: run the camera service")
    mode.add_argument("--image", help="still image (PNG/JPEG), dev mode")
    parser.add_argument("--repeat", type=int, default=1, help="frames to process")
    parser.add_argument("--vlm-url", default="http://127.0.0.1:11434/v1")
    parser.add_argument("--vlm-model", default="qwen2.5vl:7b")
    parser.add_argument("--dry-run", action="store_true", help="do not send reads")
    parser.add_argument("--gateway-url")
    parser.add_argument("--api-key-file")
    parser.add_argument("--insecure-dev", action="store_true",
                        help="allow an http:// gateway (development only)")
    parser.add_argument("--state-file", default="/tmp/lpr-state.json")
    parser.add_argument("--outbox", default="/tmp/lpr-outbox.db")
    parser.add_argument("--firmware", default="lpr-1.0.0")
    parser.add_argument("--verbose", action="store_true", help="log boxes and OCR")
    args = parser.parse_args(argv)

    if args.config:
        return run_config(args.config)
    configure_logging("debug" if args.verbose else "info")
    if not args.dry_run:
        if not args.gateway_url or not args.api_key_file:
            parser.error("--gateway-url and --api-key-file are required unless --dry-run")
        try:
            check_gateway_url(args.gateway_url, insecure_dev=args.insecure_dev)
        except ValueError as error:
            parser.error(str(error))
    return run_image(args)


if __name__ == "__main__":
    sys.exit(main())
