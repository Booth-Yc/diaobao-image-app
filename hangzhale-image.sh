#!/bin/zsh
set -euo pipefail

# 夯炸了中转站 · Image2 生图脚本
# 安全说明：API Key 不写入代码，改为从环境变量读取，避免泄露被盗刷。
#   export HANGZHALE_API_KEY="你的密钥"
# 详见 README.md
: "${HANGZHALE_API_KEY:?请先设置环境变量 HANGZHALE_API_KEY，例如：export HANGZHALE_API_KEY=你的密钥}"
API_KEY="$HANGZHALE_API_KEY"
BASE_URL="${HANGZHALE_BASE_URL:-https://api.hangzhale.com/v1}"
MODEL="${HANGZHALE_MODEL:-gpt-image-2}"

if [ "$#" -eq 0 ]; then
  print -n "请输入图片描述（提示词）: "
  read -r PROMPT
else
  PROMPT="$*"
fi

OUT_DIR="$HOME/Pictures/HangzhaleImage"
mkdir -p "$OUT_DIR"
TS="$(date +%Y%m%d-%H%M%S)"
RAW_FILE="$OUT_DIR/response-$TS.json"
IMG_FILE="$OUT_DIR/image-$TS.png"

print "正在生成图片，请稍候..."

python3 - "$API_KEY" "$BASE_URL" "$MODEL" "$PROMPT" "$RAW_FILE" "$IMG_FILE" <<'PY'
import sys, json, base64, urllib.request

api_key, base_url, model, prompt, raw_file, img_file = sys.argv[1:]
endpoint = base_url.rstrip("/") + "/images/generations"
payload = json.dumps({"model": model, "prompt": prompt}).encode("utf-8")

req = urllib.request.Request(
    endpoint,
    data=payload,
    headers={
        "Authorization": "Bearer " + api_key,
        "Content-Type": "application/json",
    },
)

with urllib.request.urlopen(req, timeout=180) as resp:
    result = json.loads(resp.read().decode("utf-8"))

with open(raw_file, "w", encoding="utf-8") as f:
    json.dump(result, f, ensure_ascii=False, indent=2)

item = (result.get("data") or [{}])[0]
if item.get("b64_json"):
    with open(img_file, "wb") as f:
        f.write(base64.b64decode(item["b64_json"]))
elif item.get("url"):
    urllib.request.urlretrieve(item["url"], img_file)
else:
    raise SystemExit("响应中没有 b64_json 或 url，请查看原始响应: " + raw_file)

print("图片已保存: " + img_file)
print("原始响应: " + raw_file)
PY
