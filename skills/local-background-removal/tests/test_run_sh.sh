#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/local-background-removal-test.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT

SKILL_DIR="$TEST_DIR/local-background-removal"
mkdir -p "$SKILL_DIR/scripts"
cp "$REPO_DIR/requirements.txt" "$SKILL_DIR/requirements.txt"
cp "$REPO_DIR/scripts/run.sh" "$SKILL_DIR/scripts/run.sh"
cp "$REPO_DIR/scripts/remove_background.py" "$SKILL_DIR/scripts/remove_background.py"

EVENT_LOG="$TEST_DIR/events.log"
FAKE_PYTHON="$TEST_DIR/fake-python"

cat > "$FAKE_PYTHON" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' "$*" >> "$LOCAL_BG_TEST_LOG"

if [[ "${1:-}" == "-m" && "${2:-}" == "venv" ]]; then
  target="$3"
  mkdir -p "$target/bin"
  cp "$0" "$target/bin/python"
  chmod +x "$target/bin/python"
  exit 0
fi

if [[ "${1:-}" == "-c" ]]; then
  exit 0
fi

if [[ "${1:-}" == "-m" && "${2:-}" == "pip" ]]; then
  exit 0
fi

if [[ "${1:-}" == *"remove_background.py" ]]; then
  exit 0
fi

echo "Unexpected fake Python invocation: $*" >&2
exit 2
FAKE
chmod +x "$FAKE_PYTHON"

export LOCAL_BG_TEST_LOG="$EVENT_LOG"
export LOCAL_BG_PYTHON="$FAKE_PYTHON"

"$SKILL_DIR/scripts/run.sh" sample.jpg --output output-one --mode fast
"$SKILL_DIR/scripts/run.sh" sample-two.jpg --output output-two --mode quality
rm "$SKILL_DIR/.venv/.local-background-removal-ready"
"$SKILL_DIR/scripts/run.sh" sample-three.jpg --output output-three --mode fast

venv_count="$(grep -c -- '-m venv' "$EVENT_LOG")"
pip_install_count="$(grep -c -- '-m pip install -r' "$EVENT_LOG")"
delegated_count="$(grep -c -- 'remove_background.py' "$EVENT_LOG")"

[[ "$venv_count" == "1" ]] || { echo "Expected one venv creation, got $venv_count" >&2; exit 1; }
[[ "$pip_install_count" == "1" ]] || { echo "Expected one requirements install, got $pip_install_count" >&2; exit 1; }
[[ "$delegated_count" == "3" ]] || { echo "Expected three delegated runs, got $delegated_count" >&2; exit 1; }

expected_digest="$(shasum -a 256 "$SKILL_DIR/requirements.txt" | awk '{print $1}')"
actual_digest="$(tr -d '[:space:]' < "$SKILL_DIR/.venv/.local-background-removal-ready")"
[[ "$actual_digest" == "$expected_digest" ]] || {
  echo "Ready digest does not match requirements.txt" >&2
  exit 1
}

grep -Fq 'remove_background.py sample.jpg --output output-one --mode fast' "$EVENT_LOG"
grep -Fq 'remove_background.py sample-two.jpg --output output-two --mode quality' "$EVENT_LOG"
grep -Fq 'remove_background.py sample-three.jpg --output output-three --mode fast' "$EVENT_LOG"

echo "run.sh bootstrap test passed"
