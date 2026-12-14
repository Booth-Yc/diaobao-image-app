"""
单元测试 —— 用 mock 拦截 HTTP，无需真实密钥或网络即可测试全部逻辑。

运行：python3 -m unittest discover -s tests -v
"""

import base64
import io
import json
import os
import tempfile
import unittest
from unittest import mock

from image_client import (
    ApiConfig, generate_image, edit_image, save_image,
    _extract_image, _build_multipart,
)


class FakeResponse(io.BytesIO):
    def __init__(self, payload, status=200):
        super().__init__(payload)
        self.status = status

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False


class TestConfig(unittest.TestCase):
    def test_valid(self):
        c = ApiConfig(api_key="test-key")
        self.assertEqual(c.model, "gpt-image-2")

    def test_empty_key_rejected(self):
        with self.assertRaises(ValueError):
            ApiConfig(api_key="")

    def test_bad_url_rejected(self):
        with self.assertRaises(ValueError):
            ApiConfig(api_key="k", base_url="ftp://bad")

    def test_negative_retries_rejected(self):
        with self.assertRaises(ValueError):
            ApiConfig(api_key="k", max_retries=-1)


class TestGenerate(unittest.TestCase):
    def setUp(self):
        self.config = ApiConfig(api_key="test-key", max_retries=1)

    def test_generate_with_b64(self):
        img = b"\x89PNG fake image"
        payload = json.dumps({"data": [{"b64_json": base64.b64encode(img).decode()}]}).encode()
        with mock.patch("image_client.urllib.request.urlopen", return_value=FakeResponse(payload)):
            result = generate_image("一只猫", self.config)
        self.assertEqual(result, img)

    def test_generate_empty_prompt(self):
        with self.assertRaises(ValueError):
            generate_image("  ", self.config)

    def test_invalid_json(self):
        with mock.patch("image_client.urllib.request.urlopen", return_value=FakeResponse(b"not json")):
            with self.assertRaises(ValueError):
                generate_image("一只猫", self.config)

    def test_missing_image_data(self):
        payload = json.dumps({"data": [{}]}).encode()
        with mock.patch("image_client.urllib.request.urlopen", return_value=FakeResponse(payload)):
            with self.assertRaises(ValueError):
                generate_image("一只猫", self.config)


class TestEdit(unittest.TestCase):
    def test_multipart_contains_image(self):
        with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as f:
            f.write(b"fakeimg")
            path = f.name
        try:
            body, boundary = _build_multipart("m", "改背景", path)
            self.assertIn(b"fakeimg", body)
            self.assertIn(b"image[]", body)
            self.assertIn(boundary.encode(), body)
        finally:
            os.unlink(path)

    def test_edit_missing_file(self):
        config = ApiConfig(api_key="k")
        with self.assertRaises(ValueError):
            edit_image("/no/such/image.png", "改背景", config)


class TestExtractImage(unittest.TestCase):
    def test_b64(self):
        img = b"abc"
        out = _extract_image({"data": [{"b64_json": base64.b64encode(img).decode()}]})
        self.assertEqual(out, img)

    def test_url(self):
        with mock.patch("image_client.urllib.request.urlopen", return_value=FakeResponse(b"from-url")):
            out = _extract_image({"data": [{"url": "https://example.com/x.png"}]})
        self.assertEqual(out, b"from-url")


class TestSave(unittest.TestCase):
    def test_atomic_save(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "out.png")
            save_image(b"data", path)
            with open(path, "rb") as f:
                self.assertEqual(f.read(), b"data")
            self.assertFalse(os.path.exists(path + ".partial"))


if __name__ == "__main__":
    unittest.main()
