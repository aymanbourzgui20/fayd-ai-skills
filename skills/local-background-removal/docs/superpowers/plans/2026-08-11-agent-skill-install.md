# Agent Skill Installation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make `local-background-removal` installable with one Agent Skills command or a copyable Agent Prompt, then bootstrap its pinned Python runtime automatically on first use.

**Architecture:** Keep Agent Skills CLI responsible only for copying the repository Skill files. Route every image-processing invocation through `scripts/run.sh`, which locates the Skill directory, prepares an isolated `.venv` once, validates pinned packages, and delegates all arguments to `remove_background.py`; rembg continues to download models on demand.

**Tech Stack:** Bash 3.2+, Python 3.11/3.12, Python `venv`, pip, `rembg[cpu]==2.0.78`, `PyYAML==6.0.3`, Agent Skills CLI.

## Global Constraints

- Install with `npx skills add andrewbaek/local-background-removal -g -y`.
- Do not commit `.venv`, models, caches, images, outputs, or user-specific paths.
- Do not use `sudo` or mutate npm's global cache ownership.
- Keep all image processing local and never overwrite source images.
- Keep `fast -> u2net` and `quality -> birefnet-general`; do not use BRIA RMBG.
- Support Python 3.11 and 3.12 on macOS and common Linux systems.

---

### Task 1: First-run runtime bootstrap

**Files:**
- Create: `scripts/run.sh`
- Create: `tests/test_run_sh.sh`
- Modify: `.gitignore`

**Interfaces:**
- Consumes: positional and option arguments accepted by `scripts/remove_background.py`.
- Produces: executable `scripts/run.sh [remove_background.py arguments...]`; `.venv/.local-background-removal-ready` containing the SHA-256 digest of `requirements.txt`.

- [ ] **Step 1: Write a shell integration test**

Create `tests/test_run_sh.sh` that copies the Skill into a temporary directory, injects a fake Python executable through `LOCAL_BG_PYTHON`, runs `scripts/run.sh --help` twice, and asserts that the fake environment is created only once, the requirements digest is stored, and all arguments reach the delegated script.

- [ ] **Step 2: Run the test and verify it fails**

Run: `bash tests/test_run_sh.sh`

Expected: FAIL because `scripts/run.sh` does not exist.

- [ ] **Step 3: Implement the bootstrap launcher**

Create `scripts/run.sh` with `set -euo pipefail`, script-relative Skill discovery, `LOCAL_BG_PYTHON` as a test/advanced override, Python 3.12 then 3.11 discovery, an atomic lock directory, temporary virtual-environment construction, pinned requirements installation, digest state file, stale environment replacement, cleanup traps, and `exec` delegation to `remove_background.py`.

- [ ] **Step 4: Verify syntax and behavior**

Run:

```bash
bash -n scripts/run.sh
bash tests/test_run_sh.sh
```

Expected: both commands exit 0; the test reports a single bootstrap and two delegated runs.

- [ ] **Step 5: Commit the launcher**

```bash
git add scripts/run.sh tests/test_run_sh.sh .gitignore
git commit -m "feat: bootstrap runtime on first skill use"
```

### Task 2: Agent-facing workflow and installation documentation

**Files:**
- Modify: `SKILL.md`
- Modify: `README.md`
- Modify: `install.sh`

**Interfaces:**
- Consumes: `scripts/run.sh` from Task 1.
- Produces: copyable Agent Prompt, verified one-line Skills CLI command, and consistent manual invocations through the launcher.

- [ ] **Step 1: Record current documentation failures**

Run:

```bash
rg -n 'git clone|\.venv/bin/python' README.md SKILL.md
```

Expected: matches show the old multi-command installation and direct Python invocation.

- [ ] **Step 2: Update Agent instructions**

Change `SKILL.md` to call `"$SKILL_DIR/scripts/run.sh"`, explain the first-use bootstrap/network requirement, and instruct the Agent to request write permission for the installed Skill directory only if its sandbox blocks setup.

- [ ] **Step 3: Add Prompt and command installation paths**

Change README so the primary section contains a copyable Chinese Agent Prompt and:

```bash
npx skills add andrewbaek/local-background-removal -g -y
```

Document first-run dependency/model downloads and the temporary npm-cache workaround for `EPERM`, without suggesting `sudo`.

- [ ] **Step 4: Make legacy installer use the shared launcher**

Keep `install.sh` only as a compatibility path: copy the complete Skill file set, including `requirements.txt` and `scripts/run.sh`, then invoke the launcher's environment-preparation path instead of duplicating pip logic.

- [ ] **Step 5: Verify old primary paths are gone**

Run:

```bash
rg -n 'git clone|\.venv/bin/python' README.md SKILL.md
rg -n 'npx skills add andrewbaek/local-background-removal -g -y|scripts/run\.sh' README.md SKILL.md
```

Expected: the first command has no matches; the second finds both installation and runtime instructions.

- [ ] **Step 6: Commit documentation and compatibility changes**

```bash
git add README.md SKILL.md install.sh
git commit -m "docs: add agent skill installation options"
```

### Task 3: Isolated installation and real-image acceptance

**Files:**
- Validate: repository root and installed Skill copy
- Generate outside Git: temporary install/runtime/output directories

**Interfaces:**
- Consumes: public GitHub repository and the Skill launch interface.
- Produces: validation logs, an actual transparent PNG, and confirmed remote commit state.

- [ ] **Step 1: Run static validations**

Run:

```bash
bash -n scripts/run.sh install.sh tests/test_run_sh.sh
python3 "${CODEX_HOME:-$HOME/.codex}/skills/.system/skill-creator/scripts/quick_validate.py" .
git diff --check
```

Expected: all commands exit 0.

- [ ] **Step 2: Test Agent Skills discovery**

Run with a writable task-specific npm cache:

```bash
NPM_CONFIG_CACHE=/private/tmp/local-background-removal-npx-cache \
  npx -y skills add andrewbaek/local-background-removal -l
```

Expected: exactly one discovered Skill named `local-background-removal`.

- [ ] **Step 3: Push implementation commits**

Run:

```bash
git push origin main
git ls-remote origin refs/heads/main
```

Expected: remote `main` resolves to the local `HEAD` commit.

- [ ] **Step 4: Install the public source into an isolated project**

Create a temporary Git project and run the public installation without `-g`, selecting Codex and copy mode. Confirm the installed directory includes `SKILL.md`, `requirements.txt`, `scripts/run.sh`, `scripts/remove_background.py`, `agents/openai.yaml`, and `references/licenses.md`.

- [ ] **Step 5: Exercise a clean first run**

Run the isolated Skill launcher's `--help` path with no `.venv`. Confirm the environment is created, `rembg` is `2.0.78`, `PyYAML` is `6.0.3`, and the ready digest matches `requirements.txt`.

- [ ] **Step 6: Process a real image**

Run fast mode against the existing test image into a temporary output directory. Confirm the JSON summary reports `failed: 0`, the PNG dimensions match the input, and an alpha channel exists.

- [ ] **Step 7: Sync the user's installed Skill**

After obtaining write permission for `${CODEX_HOME:-$HOME/.codex}/skills/local-background-removal`, copy the verified repository Skill files without replacing its existing `.venv` or models, then run `quick_validate.py` on the installed copy.

- [ ] **Step 8: Final repository audit**

Run:

```bash
git status --short
git ls-files | rg '(^|/)(\.venv|models|outputs|__pycache__)(/|$)|\.(png|jpe?g|webp)$'
```

Expected: status is clean and the forbidden-artifact search has no matches.
