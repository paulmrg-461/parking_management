"""Run the reference LPR edge service.

    # one still, local vision model, no gateway (prints the plate)
    python -m lpr_edge --image /tmp/plate.png --repeat 1 --dry-run

    # a still posted to the device gateway as a camera device
    python -m lpr_edge --image plate.png --gateway-url http://localhost:8017/functions/v1/device-gateway \
        --api-key-file /tmp/camera.key --state-file /tmp/lpr-state.json --outbox /tmp/lpr-outbox.db
"""

from __future__ import annotations

import argparse
import io
import json
import sys
import time
from pathlib import Path

import numpy as np

from .capture import Frame
from .config import GatewayConfig
from .gateway import GatewayClient, GatewayState, urllib_transport
from .outbox import Outbox
from .postprocess import PlateRules
from .sampler import Sampler, SamplingConfig
from .service import Service
from .still_source import StillSource
from .tracker import Tracker
from .vlm import VlmClient, VlmConfig, VlmPlateDetector, VlmPlateOcr


def encode_jpeg(image: np.ndarray) -> bytes:
    from PIL import Image

    buffer = io.BytesIO()
    Image.fromarray(image).convert("RGB").save(buffer, format="JPEG", quality=85)
    return buffer.getvalue()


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


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--image", required=True, help="still image (PNG/JPEG)")
    parser.add_argument("--repeat", type=int, default=1, help="frames to process")
    parser.add_argument("--vlm-url", default="http://127.0.0.1:11434/v1")
    parser.add_argument("--vlm-model", default="qwen2.5vl:7b")
    parser.add_argument("--dry-run", action="store_true", help="do not send reads")
    parser.add_argument("--gateway-url")
    parser.add_argument("--api-key-file")
    parser.add_argument("--state-file", default="/tmp/lpr-state.json")
    parser.add_argument("--outbox", default="/tmp/lpr-outbox.db")
    parser.add_argument("--firmware", default="lpr-1.0.0")
    parser.add_argument("--verbose", action="store_true", help="log boxes and OCR")
    args = parser.parse_args(argv)

    outbox = Outbox(args.outbox)
    gateway: GatewayClient | None = None
    if not args.dry_run:
        if not args.gateway_url or not args.api_key_file:
            parser.error("--gateway-url and --api-key-file are required unless --dry-run")
        gateway = GatewayClient(
            GatewayConfig(
                url=args.gateway_url,
                api_key_file=args.api_key_file,
                firmware_version=args.firmware,
            ),
            GatewayState(args.state_file),
            urllib_transport(),
        )
    service = build_service(
        vlm_url=args.vlm_url,
        vlm_model=args.vlm_model,
        outbox=outbox,
        gateway=gateway,
    )
    source = StillSource(args.image, repeats=max(1, args.repeat))
    plates: list[str] = []
    try:
        for index in range(max(1, args.repeat)):
            frame = source.read()
            if frame is None:
                break
            # Real clock: the sampler and the tracker age frames and reads by
            # wall time, so a synthetic offset would mark later stills stale.
            now = time.monotonic()
            if args.verbose:
                boxes = service.detector.detect(service.sampler.crop(frame.image))
                print(
                    "boxes " + str([
                        (round(b.x1), round(b.y1), round(b.x2), round(b.y2), b.score)
                        for b in boxes
                    ]),
                    flush=True,
                )
            plate = service.process(frame, now)
            if plate:
                plates.append(plate)
                print(f"plate {plate}", flush=True)
            if gateway is not None:
                sent = service.drain(now)
                print(f"drained {sent}", flush=True)
    finally:
        source.close()
        outbox.close()
    print(json.dumps({"plates": plates, "sensors": False}), flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
