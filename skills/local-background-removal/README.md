# Local Background Removal

一个面向 Codex 的本地智能抠图 Skill。基于 [rembg](https://github.com/danielgatis/rembg)，集成 U2Net 与 BiRefNet，可以在本机处理单张图片或整个文件夹，并输出透明背景、白底或指定纯色背景 PNG。

图片不会上传到第三方网站，也不需要付费 API。

## 功能

- 人像、商品、动物及一般物体自动抠图。
- 单张图片和文件夹批量处理。
- 透明 PNG、白底图和指定纯色背景。
- 保留原图，不覆盖源文件。
- 自动验证输出尺寸和透明通道。
- 中文自然语言调用。

| 模式 | 模型 | 使用场景 |
|---|---|---|
| `fast` | U2Net | 快速预览、普通图片、批量处理 |
| `quality` | BiRefNet General | 人像、发丝、复杂轮廓和正式成品 |

快速模式会在可用时使用 Apple Core ML；高质量模式使用 CPU，以降低 16GB Apple Silicon 设备加载大模型时的内存峰值。在其他平台上会自动回退到 CPU。

## 安装

安装 Skill 有两种方式。两种方式安装的是同一套开源文件。

### 方式一：让 Agent 检查并安装

把下面整段 Prompt 复制给 Codex、Claude 或其他支持 Agent Skills 的助手：

```text
请帮我安装这个 Agent Skill。

源地址：https://github.com/andrewbaek/local-background-removal
Skill 名称：local-background-removal
推荐安装命令：npx skills add andrewbaek/local-background-removal -g -y

请先读取 SKILL.md，并检查 scripts、references、agents、requirements.txt 等配套文件；安装前说明代码、Python 依赖、模型下载和本地文件写入风险。确认来源与安装内容后，优先使用推荐命令完成安装，并检查目标 Skill 目录包含运行所需的全部文件，不要只安装 SKILL.md。

不要使用 sudo。安装 Skill 本身不应下载模型；第一次抠图时，Skill 会在本地自动创建隔离的 Python 环境，并按需下载所选模型。如果执行环境限制写入已安装的 Skill 目录，请向我申请该具体目录的写权限。
```

这种方式适合希望 Agent 先检查来源、文件和风险的用户。

### 方式二：直接运行命令

已确认来源时，可以用一条命令全局安装：

```bash
npx skills add andrewbaek/local-background-removal -g -y
```

这条命令已通过 Skills CLI 的仓库扫描验证，可以发现名为 `local-background-removal` 的 Skill。安装后请新建一个 Agent/Codex 任务，使 Skill 列表重新加载。

如果 `npx` 报错提示 npm 缓存中存在 root-owned files 或 `EPERM`，可以改用一个当前用户可写的临时缓存，不需要 `sudo`：

```bash
mkdir -p /tmp/local-background-removal-npx-cache
NPM_CONFIG_CACHE=/tmp/local-background-removal-npx-cache \
  npx skills add andrewbaek/local-background-removal -g -y
```

### 第一次抠图时会发生什么

安装 Skill 时只安装代码和说明，不包含庞大的 Python 环境和模型。第一次调用时，`scripts/run.sh` 会自动：

1. 查找 Python 3.12 或 3.11。
2. 在 Skill 目录创建独立 `.venv`。
3. 安装固定版本的 `rembg[cpu]==2.0.78` 和 `PyYAML==6.0.3`。
4. 根据本次模式下载对应模型并校验。

基础运行环境约占 454MB。模型按需下载：

- U2Net（`fast`）：约 168MB。
- BiRefNet General（`quality`）：约 928MB。

首次运行需要联网，之后可以离线处理图片。如果电脑尚未安装 Python 3.11/3.12，macOS 可先运行：

```bash
brew install python@3.12
```

安装 Python 属于系统环境变更；使用 Agent 安装时，应先获得你的允许。

安装完成并新建任务后，可以直接说：

```text
使用 $local-background-removal 把这张图片抠出来，输出透明 PNG。
```

## 使用示例

> 使用 `$local-background-removal` 把这张人像抠出来，输出透明 PNG。

> 使用 `$local-background-removal` 将这个文件夹中的商品图全部换成白底。

> 使用 `$local-background-removal` 的高质量模式处理这张照片，保留发丝边缘。

> 批量抠图并把背景改成 `#EAF4FF`。

## 手动调用

```bash
SKILL_DIR="${CODEX_HOME:-$HOME/.codex}/skills/local-background-removal"
"$SKILL_DIR/scripts/run.sh" \
  input.jpg --output ./outputs --mode quality --background transparent
```

白底：

```bash
"$SKILL_DIR/scripts/run.sh" \
  input.jpg --output ./outputs --mode fast --background white
```

批量处理：

```bash
"$SKILL_DIR/scripts/run.sh" \
  ./input-images --output ./outputs --mode fast --background transparent --recursive
```

支持 `.png`、`.jpg`、`.jpeg`、`.webp`、`.bmp`、`.tif`、`.tiff`。

## 开源许可证

- 本 Skill：MIT。
- rembg：MIT。
- U-2-Net：Apache-2.0。
- BiRefNet 官方代码与模型：MIT。

本 Skill 不使用 BRIA RMBG，因为其模型权重存在非商业使用限制。更多信息见 [references/licenses.md](references/licenses.md)。

## 注意事项

- 第一次运行需要联网下载模型，之后可以离线处理图片。
- 自动抠图无法保证所有图片都完美，请对发丝、透明物体、烟雾和相近颜色背景进行人工检查。
- 已叠加在人物或商品内部的文字、水印、二维码和画面，可能被模型视为主体的一部分并保留。
- 不要把其他电脑的 `.venv` 或模型目录提交到仓库；让首次调用在目标电脑上自动创建即可。

## 兼容安装

不支持 Agent Skills CLI 的旧环境仍可克隆仓库并运行 `./install.sh`。这是兼容入口，不是推荐安装方式；它最终使用的仍是同一个 `scripts/run.sh` 自动准备流程。
