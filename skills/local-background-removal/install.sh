#!/usr/bin/env bash
set -euo pipefail

SKILL_NAME="local-background-removal"
SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CODEX_SKILLS_DIR="${CODEX_HOME:-$HOME/.codex}/skills"
TARGET_DIR="$CODEX_SKILLS_DIR/$SKILL_NAME"

if [[ -e "$TARGET_DIR" ]]; then
  echo "安装目标已经存在：$TARGET_DIR" >&2
  echo "请先备份或移走现有目录，再重新运行安装脚本。" >&2
  exit 1
fi

PYTHON_BIN=""
for candidate in python3.12 python3.11 /opt/homebrew/bin/python3.12 /opt/homebrew/bin/python3.11; do
  if command -v "$candidate" >/dev/null 2>&1; then
    PYTHON_BIN="$(command -v "$candidate")"
    break
  fi
done

if [[ -z "$PYTHON_BIN" ]]; then
  echo "未找到 Python 3.11 或 3.12。macOS 可先运行：brew install python@3.12" >&2
  exit 1
fi

mkdir -p "$TARGET_DIR/agents" "$TARGET_DIR/scripts" "$TARGET_DIR/references"
cp "$SOURCE_DIR/SKILL.md" "$TARGET_DIR/SKILL.md"
cp "$SOURCE_DIR/agents/openai.yaml" "$TARGET_DIR/agents/openai.yaml"
cp "$SOURCE_DIR/scripts/remove_background.py" "$TARGET_DIR/scripts/remove_background.py"
cp "$SOURCE_DIR/scripts/run.sh" "$TARGET_DIR/scripts/run.sh"
cp "$SOURCE_DIR/references/licenses.md" "$TARGET_DIR/references/licenses.md"
cp "$SOURCE_DIR/requirements.txt" "$TARGET_DIR/requirements.txt"
chmod +x "$TARGET_DIR/scripts/remove_background.py" "$TARGET_DIR/scripts/run.sh"

LOCAL_BG_PYTHON="$PYTHON_BIN" "$TARGET_DIR/scripts/run.sh" --prepare-runtime-only

echo
echo "安装完成：$TARGET_DIR"
echo "模型会在首次使用 fast 或 quality 模式时从 rembg 官方 GitHub Release 下载。"
echo "请新建一个 Codex 任务，然后调用：\$local-background-removal"
