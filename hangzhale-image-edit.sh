#!/bin/zsh
set -euo pipefail

# 夯炸了中转站 · Image2 参考图编辑脚本
# 用法:
#   ~/hangzhale-image-edit.sh 参考图路径 "修改要求"
#   ~/hangzhale-image-edit.sh 参考图路径 "修改要求" 输出路径.png
# 例:
#   ~/hangzhale-image-edit.sh ~/Pictures/a.png "把背景换成蓝色，保持人物不变"

# 安全说明：API Key 不写入代码，改为从环境变量读取，避免泄露被盗刷。
#   export HANGZHALE_API_KEY="你的密钥"
# 详见 README.md
: "${HANGZHALE_API_KEY:?请先设置环境变量 HANGZHALE_API_KEY，例如：export HANGZHALE_API_KEY=你的密钥}"
API_KEY="$HANGZHALE_API_KEY"
BASE_URL="${HANGZHALE_BASE_URL:-https://api.hangzhale.com/v1}"
MODEL="${HANGZHALE_MODEL:-gpt-image-2}"

if [ "$#" -lt 1 ]; then
  print -u2 "用法: $0 参考图路径 \"修改要求\" [输出路径]"
  exit 1
fi

IMG="$1"
if [ ! -f "$IMG" ]; then
  print -u2 "找不到参考图: $IMG"
  exit 1
fi

if [ "$#" -ge 2 ]; then
  PROMPT="$2"
else
  print -n "请输入修改要求: "
  read -r PROMPT
fi

OUT_DIR="$HOME/Pictures/HangzhaleImage"
mkdir -p "$OUT_DIR"
TS="$(date +%Y%m%d-%H%M%S)"
OUT="${3:-$OUT_DIR/edit-$TS.png}"
RAW="$OUT_DIR/edit-response-$TS.json"

export API_KEY BASE_URL MODEL IMG PROMPT OUT RAW

python3 <<'PY'
import os, json, base64, uuid, mimetypes, urllib.request, urllib.error

api_key = os.environ["API_KEY"]
base_url = os.environ["BASE_URL"].rstrip("/")
model = os.environ["MODEL"]
img_path = os.path.expanduser(os.environ["IMG"])
prompt = os.environ["PROMPT"]
out_path = os.path.expanduser(os.environ["OUT"])
raw_path = os.path.expanduser(os.environ["RAW"])

boundary = "----hangzhale-" + uuid.uuid4().hex

def field(name, value):
    return (
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="{name}"\r\n\r\n'
        f"{value}\r\n"
    ).encode("utf-8")

parts = []
parts.append(field("model", model))
parts.append(field("prompt", prompt))

filename = os.path.basename(img_path)
ctype = mimetypes.guess_type(img_path)[0] or "application/octet-stream"
with open(img_path, "rb") as f:
    image_data = f.read()
parts.append((
    f"--{boundary}\r\n"
    f'Content-Disposition: form-data; name="image[]"; filename="{filename}"\r\n'
    f"Content-Type: {ctype}\r\n\r\n"
).encode("utf-8") + image_data + b"\r\n")
parts.append(f"--{boundary}--\r\n".encode("utf-8"))

body = b"".join(parts)
req = urllib.request.Request(
    base_url + "/images/edits",
    data=body,
    method="POST",
    headers={
        "Authorization": "Bearer " + api_key,
        "Content-Type": "multipart/form-data; boundary=" + boundary,
    },
)

print("正在根据参考图修改，请稍候...")
try:
    with urllib.request.urlopen(req, timeout=240) as resp:
        status = resp.status
        text = resp.read().decode("utf-8", "ignore")
except urllib.error.HTTPError as e:
    text = e.read().decode("utf-8", "ignore")
    raise SystemExit(f"接口报错 HTTP {e.code}: {text[:800]}")

with open(raw_path, "w", encoding="utf-8") as f:
    f.write(text)

try:
    result = json.loads(text)
except Exception:
    raise SystemExit(f"接口返回的不是 JSON: {text[:500]}")

item = (result.get("data") or [{}])[0]
if item.get("b64_json"):
    with open(out_path, "wb") as f:
        f.write(base64.b64decode(item["b64_json"]))
elif item.get("url"):
    urllib.request.urlretrieve(item["url"], out_path)
else:
    raise SystemExit(f"响应中没有图片数据，请查看原始响应: {raw_path}")

print(f"HTTP {status}")
print("图片已保存: " + out_path)
print("原始响应: " + raw_path)
PY
