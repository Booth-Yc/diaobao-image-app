"""
图像生成 API 调用层 —— 从 shell heredoc 中抽出的可测试 Python 模块。

工程实践要点：
- shell 只负责参数解析与环境变量，网络逻辑集中在这里，可独立测试
- 请求构造、响应解析、错误处理分层，便于 mock 与替换
- 带指数退避重试、超时控制、结构化日志——真实网络调用必备
- 密钥只从环境变量读取，任何日志/异常都不打印密钥
- 纯标准库实现
"""

import base64
import json
import logging
import mimetypes
import os
import time
import urllib.error
import urllib.request
import uuid
from dataclasses import dataclass

logger = logging.getLogger("image_client")


@dataclass(frozen=True)
class ApiConfig:
    """API 配置。frozen 防止运行时被意外修改。"""
    api_key: str
    base_url: str = "https://api.hangzhale.com/v1"
    model: str = "gpt-image-2"
    timeout: int = 240
    max_retries: int = 3
    retry_backoff: float = 2.0

    def __post_init__(self):
        if not self.api_key or not self.api_key.strip():
            raise ValueError("api_key 不能为空")
        if not self.base_url.startswith(("http://", "https://")):
            raise ValueError(f"base_url 必须以 http:// 或 https:// 开头：{self.base_url}")
        if self.max_retries < 0:
            raise ValueError("max_retries 不能为负")
        if self.timeout <= 0:
            raise ValueError("timeout 必须为正数")

    @classmethod
    def from_env(cls):
        """从环境变量构造配置，密钥缺失时给出明确指引。"""
        key = os.getenv("HANGZHALE_API_KEY")
        if not key:
            raise ValueError("请先设置环境变量 HANGZHALE_API_KEY（export HANGZHALE_API_KEY=你的密钥）")
        return cls(
            api_key=key,
            base_url=os.getenv("HANGZHALE_BASE_URL", "https://api.hangzhale.com/v1"),
            model=os.getenv("HANGZHALE_MODEL", "gpt-image-2"),
        )


def _build_json_payload(model, prompt):
    return json.dumps({"model": model, "prompt": prompt}).encode("utf-8")


def _build_multipart(model, prompt, image_path):
    """构造 /images/edits 的 multipart 请求体。"""
    boundary = "----hangzhale-" + uuid.uuid4().hex

    def field(name, value):
        return (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="{name}"\r\n\r\n'
            f"{value}\r\n"
        ).encode("utf-8")

    parts = [field("model", model), field("prompt", prompt)]
    filename = os.path.basename(image_path)
    ctype = mimetypes.guess_type(image_path)[0] or "application/octet-stream"
    with open(image_path, "rb") as f:
        image_data = f.read()
    parts.append((
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="image[]"; filename="{filename}"\r\n'
        f"Content-Type: {ctype}\r\n\r\n"
    ).encode("utf-8") + image_data + b"\r\n")
    parts.append(f"--{boundary}--\r\n".encode("utf-8"))
    return b"".join(parts), boundary


def _request_json(req, config):
    """带指数退避重试的 HTTP 请求。仅对可重试错误重试。"""
    last_error = None
    for attempt in range(1, config.max_retries + 1):
        try:
            with urllib.request.urlopen(req, timeout=config.timeout) as resp:
                return resp.read().decode("utf-8", "ignore"), resp.status
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", "ignore")
            # 4xx 是客户端错误（如参数错误），重试无意义；5xx/429 可重试
            if exc.code < 500 and exc.code != 429:
                raise RuntimeError(f"接口报错 HTTP {exc.code}: {body[:500]}") from None
            last_error = f"HTTP {exc.code}: {body[:200]}"
        except (urllib.error.URLError, TimeoutError) as exc:
            last_error = f"网络错误: {exc}"
        if attempt < config.max_retries:
            wait = config.retry_backoff ** (attempt - 1)
            logger.warning("请求失败（%s），第 %d 次重试，等待 %.1fs", last_error, attempt, wait)
            time.sleep(wait)
    raise RuntimeError(f"重试 {config.max_retries} 次后仍失败：{last_error}")


def _extract_image(result):
    """从 API 响应中提取图片字节。支持 b64_json 与 url 两种返回。"""
    item = (result.get("data") or [{}])[0]
    if item.get("b64_json"):
        return base64.b64decode(item["b64_json"])
    if item.get("url"):
        with urllib.request.urlopen(item["url"], timeout=60) as resp:
            return resp.read()
    raise ValueError("响应中没有 b64_json 或 url，请查看原始响应")


def generate_image(prompt, config, raw_path=None):
    """文生图。返回输出图片字节。"""
    if not prompt or not prompt.strip():
        raise ValueError("提示词不能为空")
    endpoint = config.base_url.rstrip("/") + "/images/generations"
    req = urllib.request.Request(
        endpoint,
        data=_build_json_payload(config.model, prompt),
        headers={"Authorization": "Bearer " + config.api_key,
                 "Content-Type": "application/json"},
    )
    logger.info("调用文生图接口：%s", endpoint)
    text, status = _request_json(req, config)
    if raw_path:
        _save_raw(text, raw_path)
    try:
        result = json.loads(text)
    except json.JSONDecodeError:
        raise ValueError(f"接口返回的不是 JSON: {text[:300]}") from None
    logger.info("文生图成功，HTTP %d", status)
    return _extract_image(result)


def edit_image(image_path, prompt, config, raw_path=None):
    """参考图编辑。返回输出图片字节。"""
    if not os.path.isfile(image_path):
        raise ValueError(f"参考图不存在：{image_path}")
    if not prompt or not prompt.strip():
        raise ValueError("修改要求不能为空")
    endpoint = config.base_url.rstrip("/") + "/images/edits"
    body, boundary = _build_multipart(config.model, prompt, image_path)
    req = urllib.request.Request(
        endpoint,
        data=body,
        method="POST",
        headers={"Authorization": "Bearer " + config.api_key,
                 "Content-Type": "multipart/form-data; boundary=" + boundary},
    )
    logger.info("调用参考图编辑接口：%s", endpoint)
    text, status = _request_json(req, config)
    if raw_path:
        _save_raw(text, raw_path)
    try:
        result = json.loads(text)
    except json.JSONDecodeError:
        raise ValueError(f"接口返回的不是 JSON: {text[:300]}") from None
    logger.info("参考图编辑成功，HTTP %d", status)
    return _extract_image(result)


def _save_raw(text, path):
    """保存原始响应，便于排障。"""
    parent = os.path.dirname(os.path.abspath(path))
    os.makedirs(parent, exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def save_image(image_bytes, path):
    """原子写入图片：先写临时文件再重命名，避免中途失败留下半个文件。"""
    parent = os.path.dirname(os.path.abspath(path))
    os.makedirs(parent, exist_ok=True)
    tmp = path + ".partial"
    try:
        with open(tmp, "wb") as f:
            f.write(image_bytes)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)
    return path


def _cli(argv=None):
    """CLI 入口：供 shell 脚本调用。"""
    import argparse
    import datetime

    logging.basicConfig(level=logging.INFO, format="[%(levelname)s] %(message)s")
    parser = argparse.ArgumentParser(description="图像生成 API 调用层")
    sub = parser.add_subparsers(dest="action", required=True)

    gen = sub.add_parser("generate", help="文生图")
    gen.add_argument("prompt")

    edt = sub.add_parser("edit", help="参考图编辑")
    edt.add_argument("image")
    edt.add_argument("prompt")
    edt.add_argument("output", nargs="?")

    args = parser.parse_args(argv)
    try:
        config = ApiConfig.from_env()
        out_dir = os.path.join(os.path.expanduser("~"), "Pictures", "HangzhaleImage")
        ts = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")

        if args.action == "generate":
            raw = os.path.join(out_dir, f"response-{ts}.json")
            out = os.path.join(out_dir, f"image-{ts}.png")
            data = generate_image(args.prompt, config, raw_path=raw)
        else:
            out = args.output or os.path.join(out_dir, f"edit-{ts}.png")
            raw = os.path.join(out_dir, f"edit-response-{ts}.json")
            data = edit_image(args.image, args.prompt, config, raw_path=raw)

        save_image(data, out)
        print(f"图片已保存: {out}")
        print(f"原始响应: {raw}")
        return 0
    except (ValueError, RuntimeError, OSError) as exc:
        logger.error("生成失败: %s", exc)
        return 1


if __name__ == "__main__":
    import sys
    sys.exit(_cli())
