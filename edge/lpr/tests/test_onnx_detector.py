import hashlib
from pathlib import Path
import numpy as np
import pytest
from lpr_edge.config import ConfigError, DetectorConfig
from lpr_edge.onnx_detector import OnnxPlateDetector


class _Session:
    def __init__(self, output):
        self.output = output
        self.calls = 0
    def run(self, _outputs, inputs):
        self.calls += 1
        assert inputs["images"].shape == (1, 3, 64, 64)
        return [self.output]


def _config(tmp_path, data=b"model", sha=None, score=0.4):
    path = tmp_path / "detector.onnx"
    path.write_bytes(data)
    return DetectorConfig(
        engine=str(path),
        sha256=sha or hashlib.sha256(data).hexdigest(),
        input=64,
        score=score,
    )


def test_letterbox_nms_and_threshold(tmp_path):
    rows = np.zeros((1, 84, 2), dtype=np.float32)
    rows[0, :4, 0] = [32, 32, 16, 8]
    rows[0, 4, 0] = 0.9
    rows[0, :4, 1] = [32, 32, 16, 8]
    rows[0, 4, 1] = 0.8
    session = _Session(rows)
    det = OnnxPlateDetector(_config(tmp_path), session_factory=lambda *_: session)
    boxes = det.detect(np.zeros((64, 128, 3), dtype=np.uint8))
    assert len(boxes) == 1
    assert boxes[0].score == pytest.approx(0.9)
    assert boxes[0].x2 > boxes[0].x1 and boxes[0].y2 > boxes[0].y1
    assert det.p95_ms() >= 0


def test_wrong_hash_refuses_and_empty_returns_none(tmp_path):
    with pytest.raises(ConfigError, match="hash mismatch"):
        OnnxPlateDetector(_config(tmp_path, sha="0" * 64))
    session = _Session(np.zeros((1, 84, 0), dtype=np.float32))
    det = OnnxPlateDetector(_config(tmp_path), session_factory=lambda *_: session)
    assert det.detect(np.zeros((64, 64, 3), dtype=np.uint8)) == []
