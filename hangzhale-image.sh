#!/bin/zsh
set -euo pipefail

# 夯炸了中转站 · 文生图脚本（薄封装）
# 用法: ./hangzhale-image.sh "图片描述"
# 网络逻辑集中在 image_client.py，本脚本只做参数处理与日志。
#   export HANGZHALE_API_KEY="你的密钥"   # 详见 README.md

if [ "$#" -eq 0 ]; then
  print -n "请输入图片描述（提示词）: "
  read -r PROMPT
else
  PROMPT="$*"
fi

HERE="${0:A:h}"
exec python3 "$HERE/image_client.py" generate "$PROMPT"
