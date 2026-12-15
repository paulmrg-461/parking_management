import pytest
from lpr_edge.__main__ import main


def test_requires_image_or_config(capsys):
    with pytest.raises(SystemExit) as e:
        main([])
    assert e.value.code == 2


def test_http_gateway_rejected_without_insecure_flag(tmp_path):
    key = tmp_path / "k"
    key.write_text("x")
    with pytest.raises(SystemExit):
        main(["--image", "x.png", "--gateway-url", "http://h/f", "--api-key-file", str(key)])
