#!/usr/bin/env bash
set -euo pipefail

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REQUIREMENTS_FILE="$SKILL_DIR/requirements.txt"
VENV_DIR="$SKILL_DIR/.venv"
READY_FILE="$VENV_DIR/.local-background-removal-ready"
LOCK_DIR="$SKILL_DIR/.runtime-lock"
PREPARE_ONLY=0

if [[ "${1:-}" == "--prepare-runtime-only" ]]; then
  PREPARE_ONLY=1
  shift
fi

if [[ ! -f "$REQUIREMENTS_FILE" ]]; then
  echo "缺少依赖清单：$REQUIREMENTS_FILE" >&2
  exit 1
fi

requirements_digest() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$REQUIREMENTS_FILE" | awk '{print $1}'
  elif command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$REQUIREMENTS_FILE" | awk '{print $1}'
  else
    echo "未找到 shasum 或 sha256sum，无法校验运行环境。" >&2
    return 1
  fi
}

EXPECTED_DIGEST="$(requirements_digest)"

runtime_packages_are_valid() {
  [[ -x "$VENV_DIR/bin/python" ]] || return 1
  "$VENV_DIR/bin/python" -c \
    'import importlib.metadata as m; assert m.version("rembg") == "2.0.78"; assert m.version("PyYAML") == "6.0.3"' \
    >/dev/null 2>&1
}

runtime_is_ready() {
  runtime_packages_are_valid || return 1
  if [[ ! -f "$READY_FILE" ]]; then
    printf '%s\n' "$EXPECTED_DIGEST" > "$READY_FILE"
  fi
  [[ "$(tr -d '[:space:]' < "$READY_FILE")" == "$EXPECTED_DIGEST" ]]
}

find_python() {
  if [[ -n "${LOCAL_BG_PYTHON:-}" ]]; then
    if [[ ! -x "$LOCAL_BG_PYTHON" ]]; then
      echo "LOCAL_BG_PYTHON 不可执行：$LOCAL_BG_PYTHON" >&2
      return 1
    fi
    printf '%s\n' "$LOCAL_BG_PYTHON"
    return 0
  fi

  local candidate resolved
  for candidate in python3.12 python3.11 /opt/homebrew/bin/python3.12 /opt/homebrew/bin/python3.11 /usr/local/bin/python3.12 /usr/local/bin/python3.11; do
    if resolved="$(command -v "$candidate" 2>/dev/null)" && \
      "$resolved" -c 'import sys; raise SystemExit(0 if sys.version_info[:2] in ((3, 11), (3, 12)) else 1)' >/dev/null 2>&1; then
      printf '%s\n' "$resolved"
      return 0
    fi
  done

  echo "未找到 Python 3.11 或 3.12。macOS 可先运行：brew install python@3.12" >&2
  return 1
}

LOCK_HELD=0
BUILD_DIR=""
STALE_DIR=""

cleanup() {
  if [[ -n "$BUILD_DIR" && -d "$BUILD_DIR" ]]; then
    rm -rf "$BUILD_DIR"
  fi
  if [[ "$LOCK_HELD" == "1" && -d "$LOCK_DIR" ]]; then
    rm -rf "$LOCK_DIR"
  fi
}
trap cleanup EXIT INT TERM

acquire_lock() {
  local attempts=0 lock_pid=""
  while ! mkdir "$LOCK_DIR" 2>/dev/null; do
    if [[ -f "$LOCK_DIR/pid" ]]; then
      lock_pid="$(tr -cd '0-9' < "$LOCK_DIR/pid")"
      if [[ -n "$lock_pid" ]] && ! kill -0 "$lock_pid" 2>/dev/null; then
        rm -rf "$LOCK_DIR"
        continue
      fi
    fi
    attempts=$((attempts + 1))
    if [[ "$attempts" -ge 120 ]]; then
      echo "等待运行环境安装超时：$LOCK_DIR" >&2
      return 1
    fi
    sleep 1
  done
  LOCK_HELD=1
  printf '%s\n' "$$" > "$LOCK_DIR/pid"
}

prepare_runtime() {
  if runtime_is_ready; then
    return 0
  fi

  acquire_lock
  if runtime_is_ready; then
    rm -rf "$LOCK_DIR"
    LOCK_HELD=0
    return 0
  fi

  local python_bin
  python_bin="$(find_python)"
  BUILD_DIR="$SKILL_DIR/.venv.build-$$"
  STALE_DIR="$SKILL_DIR/.venv.stale-$$"

  if [[ -e "$BUILD_DIR" || -e "$STALE_DIR" ]]; then
    echo "临时运行环境路径已存在，请检查：$BUILD_DIR 或 $STALE_DIR" >&2
    return 1
  fi

  echo "首次运行：正在创建本地 Python 环境并安装固定版本依赖……" >&2
  "$python_bin" -m venv "$BUILD_DIR"
  "$BUILD_DIR/bin/python" -m pip install --upgrade pip
  "$BUILD_DIR/bin/python" -m pip install -r "$REQUIREMENTS_FILE"
  "$BUILD_DIR/bin/python" -c \
    'import importlib.metadata as m; assert m.version("rembg") == "2.0.78"; assert m.version("PyYAML") == "6.0.3"; import onnxruntime'
  printf '%s\n' "$EXPECTED_DIGEST" > "$BUILD_DIR/.local-background-removal-ready"

  if [[ -e "$VENV_DIR" ]]; then
    mv "$VENV_DIR" "$STALE_DIR"
  fi
  if ! mv "$BUILD_DIR" "$VENV_DIR"; then
    if [[ -e "$STALE_DIR" && ! -e "$VENV_DIR" ]]; then
      mv "$STALE_DIR" "$VENV_DIR"
    fi
    return 1
  fi
  BUILD_DIR=""
  if [[ -d "$STALE_DIR" ]]; then
    rm -rf "$STALE_DIR"
  fi
  STALE_DIR=""
  echo "本地运行环境准备完成。模型将在首次选择对应模式时按需下载。" >&2

  rm -rf "$LOCK_DIR"
  LOCK_HELD=0
}

prepare_runtime
mkdir -p "$SKILL_DIR/models"

if [[ "$PREPARE_ONLY" == "1" ]]; then
  exit 0
fi

exec "$VENV_DIR/bin/python" "$SKILL_DIR/scripts/remove_background.py" "$@"
