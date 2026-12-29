---
name: local-background-removal
description: Remove image backgrounds locally with rembg, using fast U2Net or high-quality BiRefNet with Apple Silicon optimization. Use for 抠图, 去背景, 透明背景, 白底图, 商品图, 人像抠图, batch background removal, or converting image folders to transparent or solid-background PNG files.
---

# 本地智能抠图

使用本 Skill 自带的启动器和隔离环境在本机处理图片。图片不得上传到云端。

## 工作流程

1. 确认输入是单张图片还是文件夹。
2. 默认输出到当前任务的 `outputs` 目录；用户指定目录时使用其目录。
3. 根据需要选择模式：
   - 日常批量、快速预览：`--mode fast`
   - 发丝、毛绒、复杂轮廓、最终成品：`--mode quality`
4. 默认输出透明 PNG。需要白底时传 `--background white`；需要纯色时传 `--background '#RRGGBB'`。
5. 运行统一启动器：

```bash
SKILL_DIR="${CODEX_HOME:-$HOME/.codex}/skills/local-background-removal"
"$SKILL_DIR/scripts/run.sh" \
  INPUT --output OUTPUT_DIR --mode quality --background transparent
```

6. 如果 Skill 由其他 Agent Skills 兼容目录链接到 Codex，优先从实际加载的 `SKILL.md` 定位相邻的 `scripts/run.sh`，不要假设固定安装路径。
7. 读取脚本输出的 JSON 摘要，报告实际模型、成功和失败数量以及输出路径。
8. 用图像查看工具检查至少一个输出；高风险或批量任务检查代表性样本。

## 首次运行

- `run.sh` 会自动寻找 Python 3.12 或 3.11，在 Skill 目录创建 `.venv`，并安装 `requirements.txt` 中固定版本的依赖。
- 首次准备运行环境和下载模型需要联网；完成后可离线处理图片。
- 在运行命令前告知用户：基础运行环境约占 454MB；U2Net 模型约 168MB；BiRefNet General 模型约 928MB，并且只下载本次选择的模型。
- 如果沙箱禁止在已安装 Skill 的实际目录中创建 `.venv` 或 `models`，向用户申请该具体目录的写权限后重试。不要使用 `sudo`，也不要把环境创建到项目源码目录。
- 未找到 Python 3.11/3.12 时停止并说明；macOS 可建议 `brew install python@3.12`，但安装 Python 前需获得用户允许。

## 参数

- `INPUT`：支持的单张图片，或包含图片的文件夹。
- `--output`：必须是与输入文件不同的位置；默认使用输入旁的 `rembg-output`。
- `--mode fast|quality`：默认 `quality`。映射固定为 `fast -> u2net`、`quality -> birefnet-general`。
- `--background transparent|white|#RRGGBB|#RRGGBBAA`：默认 `transparent`。
- `--recursive`：递归处理子文件夹，并在输出目录保持相对结构。

支持 `.png`、`.jpg`、`.jpeg`、`.webp`、`.bmp`、`.tif`、`.tiff`。

## 安全规则

- 绝不覆盖或修改源图片。
- 输出始终为 `.png`；名称冲突时自动添加序号。
- 文件夹批处理遇到单张失败时继续处理，最后完整报告失败项。
- 不调用 `withoutbg` 或其他云端模型。
- 不使用 BRIA RMBG；其权重不在本 Skill 的许可范围内。
- 不静默切换模型。指定模型不可用时直接失败并说明。
- 不使用 `sudo` 准备 Python 环境或修复 npm 缓存权限。
- 在 16GB Apple Silicon 上，快速模式使用 Core ML，完整 BiRefNet 高质量模式使用 CPU，以避免 Core ML 编译时的内存峰值。
- 需要许可证细节时读取 `references/licenses.md`。

## 结果检查

- 脚本会验证输出可读取、尺寸与原图一致。
- 透明模式会验证 RGBA/Alpha 通道存在，并报告透明像素范围。
- 纯色背景模式会输出不透明 RGBA PNG。
- 报告前确认 `failed` 数量为 0；否则列出每个失败文件及原因。
