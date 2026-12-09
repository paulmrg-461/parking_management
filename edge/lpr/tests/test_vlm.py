import base64
import io

import numpy as np
import pytest

from lpr_edge.still_source import StillSource
from lpr_edge.vlm import VlmClient, VlmConfig, VlmPlateDetector, VlmPlateOcr


def frame(width=100, height=50):
    return np.full((height, width, 3), 200, dtype=np.uint8)


def client(answer: dict, calls: list | None = None) -> VlmClient:
    def transport(url, body, headers):
        if calls is not None:
            calls.append((url, body))
        return {"choices": [{"message": {"content": __import__("json").dumps(answer)}}]}

    return VlmClient(VlmConfig(), transport)


def test_detector_maps_normalised_boxes():
    detector = VlmPlateDetector(client({
        "plates": [
            {"x1": 0.1, "y1": 0.2, "x2": 0.5, "y2": 0.6, "confidence": 0.93},
            {"x1": 0.0, "y1": 0.0, "x2": 0.01, "y2": 0.01},
            {"x1": "bad"},
        ],
    }))
    boxes = detector.detect(frame(100, 50))
    assert len(boxes) == 1
    assert boxes[0].x1 == pytest.approx(10)
    assert boxes[0].x2 == pytest.approx(50)
    assert boxes[0].score == pytest.approx(0.93)


def test_ocr_parses_plate_and_confidence():
    ocr = VlmPlateOcr(client({"plate": "ABC123", "confidence": 0.95}))
    assert ocr.read(frame()) == ("ABC123", 0.95)
    assert VlmPlateOcr(client({})).read(frame()) == ("", 0.0)


def test_the_request_uses_the_openai_vision_shape():
    calls = []
    detector = VlmPlateDetector(client({"plates": []}, calls))
    detector.detect(frame())
    url, body = calls[0]
    assert url.endswith("/v1/chat/completions")
    assert body["model"] == "qwen2.5vl:7b"
    assert body["response_format"] == {"type": "json_object"}
    content = body["messages"][1]["content"]
    assert content[0]["type"] == "text"
    assert content[1]["image_url"]["url"].startswith("data:image/jpeg;base64,")
    raw = base64.b64decode(content[1]["image_url"]["url"].split(",", 1)[1])
    assert raw[:2] == b"\xff\xd8"


def test_still_source_repeats_then_ends(tmp_path):
    from PIL import Image

    path = tmp_path / "plate.png"
    Image.new("RGB", (10, 10), (255, 255, 255)).save(path)
    source = StillSource(path, repeats=2)
    assert source.read() is not None
    assert source.read() is not None
    assert source.read() is None
    source.close()


def test_pixel_boxes_are_accepted_when_they_fit_the_frame():
    from lpr_edge.vlm import box_from_item

    box = box_from_item({"x1": 10, "y1": 10, "x2": 60, "y2": 30}, 100, 50)
    assert box is not None
    assert (box.x1, box.x2) == (10, 60)


def test_boxes_outside_the_frame_are_rejected():
    from lpr_edge.vlm import box_from_item

    assert box_from_item({"x1": 0.1, "y1": 0.2, "x2": 2.2, "y2": 0.3}, 640, 220) is None
    assert box_from_item({"x1": 87, "y1": 177, "x2": 1434, "y2": 420}, 640, 220) is None


def test_a_square_box_is_not_a_plate():
    from lpr_edge.vlm import box_from_item

    assert box_from_item({"x1": 0.2, "y1": 0.2, "x2": 0.5, "y2": 0.5}, 100, 100) is None


def test_the_full_frame_fallback_only_when_nothing_is_usable():
    client_empty = client({"plates": [{"x1": 0.1, "x2": 9.0, "y1": 0, "y2": 0}]})
    assert VlmPlateDetector(client_empty).detect(frame()) == []
    boxes = VlmPlateDetector(client_empty, fallback_full_frame=True).detect(frame())
    assert len(boxes) == 1
    assert (boxes[0].x1, boxes[0].y1, boxes[0].x2, boxes[0].y2) == (0, 0, 100, 50)
    assert boxes[0].score == 0.5  # a guess is capped and flagged
    assert boxes[0].fallback


def test_vlm_adapters_are_total():
    import numpy as np
    from lpr_edge.vlm import VlmClient, VlmPlateDetector, VlmPlateOcr
    img = np.zeros((100, 200, 3), dtype=np.uint8)
    bad = [
        {}, {"choices": []}, {"choices": [{"message": {"content": "[1,2]"}}]},
        {"choices": [{"message": {"content": '{"plates": "x", "plate": 5, "confidence": "high"}'}}]},
        {"choices": [{"message": {"content": '{"plates": [{"x1":0.1,"y1":0.1,"x2":0.5,"y2":0.2,"confidence":"high"}]}'}}]},
    ]
    for response in bad:
        client = VlmClient(transport=lambda u, b, h, r=response: r)
        VlmPlateDetector(client).detect(img)
        text, conf = VlmPlateOcr(client).read(img)
        assert isinstance(text, str) and 0.0 <= conf <= 1.0

    def raising(url, body, headers):
        raise ConnectionResetError()
    client = VlmClient(transport=raising)
    assert VlmPlateDetector(client).detect(img) == []
    assert VlmPlateOcr(client).read(img) == ("", 0.0)


def test_fallback_box_is_capped_and_marked():
    import numpy as np
    from lpr_edge.vlm import VlmClient, VlmPlateDetector
    client = VlmClient(transport=lambda u, b, h: {"choices": [{"message": {"content": "{}"}}]})
    box = VlmPlateDetector(client, fallback_full_frame=True).detect(
        np.zeros((100, 200, 3), dtype=np.uint8))[0]
    assert box.score <= 0.5 and box.fallback
