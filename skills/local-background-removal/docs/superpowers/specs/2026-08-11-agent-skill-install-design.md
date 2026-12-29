# Agent Skill 安装体验改造设计

## 目标

将 `local-background-removal` 从“克隆仓库后运行安装脚本”改为标准 Agent Skills 安装体验，同时确保安装后首次抠图能够自动准备 Python 运行环境。

## 用户入口

README 同时提供两种安装方式：

1. Prompt 安装：用户复制一段结构化 Prompt 给 Codex、Claude 或其他 Agent，由 Agent 检查仓库内容、提示风险并执行安装。
2. 命令安装：用户直接运行：

   ```bash
   npx skills add andrewbaek/local-background-removal -g -y
   ```

仓库根目录的 `SKILL.md` 已被 Skills CLI 正确识别为 `local-background-removal`，因此无需在命令中额外指定 Skill 名称。

## 运行架构

新增 `scripts/run.sh` 作为统一启动入口。Agent 调用 Skill 时不再直接寻找 `.venv/bin/python`，而是执行该启动器。

启动器负责：

1. 根据脚本位置定位 Skill 根目录，避免依赖固定的用户路径。
2. 检查 Skill 目录内的 `.venv` 是否存在且依赖版本正确。
3. 首次运行时寻找 Python 3.12 或 3.11，创建独立虚拟环境并安装 `requirements.txt`。
4. 使用文件锁或原子状态文件，避免两个并发调用同时创建环境。
5. 环境准备成功后，转交全部参数给 `scripts/remove_background.py`。
6. 环境准备失败时保留清晰错误信息，不留下“看似安装成功”的状态。

模型文件不进入 Git 仓库。首次选择 `fast` 或 `quality` 模式时，继续由 rembg 下载对应模型到 Skill 的 `models` 目录；以后可离线复用。

## 兼容与权限

- 支持 macOS 与常见 Linux 环境中的 Python 3.11/3.12。
- Apple Silicon 的模型和执行后端策略保持不变。
- Agent Skills CLI 只负责安装 Skill 文件，不自动执行仓库脚本。
- 首次运行需要在已安装 Skill 目录创建 `.venv` 和 `models`；如果 Agent 沙箱限制写入，应由 Agent 向用户申请该目录的写权限后重试。
- 保留 `install.sh` 作为兼容入口，但 README 不再把它作为主要安装方式。兼容脚本调用同一套环境准备逻辑，避免两套安装实现漂移。
- README 提醒：本机 npm 缓存若存在权限问题，可指定一个用户可写的临时缓存运行 `npx`；不自动修改 npm 全局目录所有权。

## 文档变化

README 的“安装”部分改成类似 SkillsMP 的双入口：

- “使用 Agent 安装”：给出可直接复制的中文 Prompt。
- “使用命令安装”：给出单行 `npx skills add` 命令。
- “首次运行”：说明自动创建运行环境、预计磁盘占用、模型大小和联网要求。
- “手动调用”：统一改为调用 `scripts/run.sh`。

`SKILL.md` 的执行命令同步改为 `scripts/run.sh`，并要求 Agent 在首次准备运行环境前说明将下载的依赖及模型。

## 安全边界

- 图片只在本机处理，不上传云端。
- 不覆盖原图。
- 不上传 `.venv`、模型、缓存、测试图片或用户路径。
- Python 依赖继续固定版本，运行环境仅从 `requirements.txt` 安装。
- 不使用 BRIA RMBG。
- 不以 `sudo` 修复 npm 缓存或安装 Python 依赖。

## 验证与验收

1. `npx skills add ... -l` 能发现且只发现 `local-background-removal`。
2. 在隔离目录通过 Agent Skills CLI 完整安装，确认 `SKILL.md`、`scripts`、`references`、`agents` 和依赖清单完整。
3. 对 `scripts/run.sh` 执行语法检查。
4. 在没有 `.venv` 的隔离副本中模拟首次运行，确认环境可自动创建且依赖版本正确。
5. 使用现有测试图片运行一次快速抠图，检查输出透明通道、尺寸和 JSON 摘要。
6. 运行 Skill 官方 `quick_validate.py`。
7. 检查 Git 差异，确认没有虚拟环境、模型、图片或缓存进入提交。
8. 提交并推送 `main`，最后从 GitHub 远端回读提交状态。
