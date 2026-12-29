#!/usr/bin/env python3
"""Safely remove image backgrounds with the skill's local rembg runtime."""

from __future__ import annotations

import argparse
import json
import os
import sys
import tempfile
from pathlib import Path
from typing import Iterable

# Keep Numba's generated cache outside the installed Skill. Codex sandboxes
# commonly allow temporary writes even when the global Skill directory is
# read-only during a task.
os.environ.setdefault(
    "NUMBA_CACHE_DIR", str(Path(tempfile.gettempdir()) / "local-background-removal-numba-cache")
)

from PIL import Image, UnidentifiedImageError
from rembg import new_session, remove


SUPPORTED = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".tif", ".tiff"}
MODEL_BY_MODE = {"fast": "u2net", "quality": "birefnet-general"}
SKILL_DIR = Path(__file__).resolve().parents[1]
MODEL_DIR = SKILL_DIR / "models"


def parse_background(value: str) -> tuple[int, int, int, int] | None:
    normalized = value.strip().lower()
    if normalized == "transparent":
        return None
    if normalized == "white":
        return (255, 255, 255, 255)
    if not normalized.startswith("#") or len(normalized) not in (7, 9):
        raise argparse.ArgumentTypeError(
            "background must be transparent, white, #RRGGBB, or #RRGGBBAA"
        )
    try:
        raw = bytes.fromhex(normalized[1:])
    except ValueError as exc:
        raise argparse.ArgumentTypeError("background contains invalid hex digits") from exc
    return tuple(raw) + ((255,) if len(raw) == 3 else ())


def input_files(source: Path, recursive: bool) -> list[Path]:
    if source.is_file():
        if source.suffix.lower() not in SUPPORTED:
            raise ValueError(f"unsupported input type: {source.suffix or '(none)'}")
        return [source]
    if not source.is_dir():
        raise FileNotFoundError(f"input does not exist: {source}")
    iterator: Iterable[Path] = source.rglob("*") if recursive else source.iterdir()
    files = sorted(p for p in iterator if p.is_file() and p.suffix.lower() in SUPPORTED)
    if not files:
        raise ValueError(f"no supported images found in: {source}")
    return files


def unique_output_path(output_dir: Path, relative: Path) -> Path:
    candidate = output_dir / relative.with_suffix(".png")
    candidate.parent.mkdir(parents=True, exist_ok=True)
    if not candidate.exists():
        return candidate
    for index in range(1, 10_000):
        numbered = candidate.with_name(f"{candidate.stem}-{index}{candidate.suffix}")
        if not numbered.exists():
            return numbered
    raise RuntimeError(f"cannot allocate a unique output name for: {candidate}")


def validate_paths(source: Path, output: Path) -> None:
    source_resolved = source.resolve()
    output_resolved = output.resolve()
    if source.is_file() and output_resolved == source_resolved:
        raise ValueError("output directory cannot be the source file")
    if source.is_dir():
        try:
            output_resolved.relative_to(source_resolved)
        except ValueError:
            return
        raise ValueError("output directory cannot be inside the input directory")


def composite_background(image: Image.Image, color: tuple[int, int, int, int]) -> Image.Image:
    rgba = image.convert("RGBA")
    background = Image.new("RGBA", rgba.size, color)
    background.alpha_composite(rgba)
    return background


def verify_output(path: Path, expected_size: tuple[int, int], transparent: bool) -> dict:
    with Image.open(path) as checked:
        checked.load()
        if checked.size != expected_size:
            raise RuntimeError(f"output size {checked.size} differs from source {expected_size}")
        bands = checked.getbands()
        if transparent and "A" not in bands:
            raise RuntimeError("transparent output has no alpha channel")
        alpha_range = None
        if "A" in bands:
            alpha = checked.getchannel("A")
            alpha_range = list(alpha.getextrema())
        return {"size": list(checked.size), "mode": checked.mode, "alpha_range": alpha_range}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--mode", choices=sorted(MODEL_BY_MODE), default="quality")
    parser.add_argument("--background", type=parse_background, default=None)
    parser.add_argument("--recursive", action="store_true")
    args = parser.parse_args()

    source = args.input.expanduser()
    output = (args.output or source.parent / "rembg-output").expanduser()
    validate_paths(source, output)
    files = input_files(source, args.recursive)
    output.mkdir(parents=True, exist_ok=True)

    os.environ["U2NET_HOME"] = str(MODEL_DIR)
    os.environ.setdefault("OMP_NUM_THREADS", str(min(8, os.cpu_count() or 4)))
    model = MODEL_BY_MODE[args.mode]
    # The full BiRefNet graph can cause a large Core ML compilation peak on a
    # 16 GB Mac. Keep quality mode on the predictable CPU backend; U2Net is
    # small enough to benefit from Core ML without that pressure.
    import onnxruntime as ort

    available = ort.get_available_providers()
    providers = (
        ["CoreMLExecutionProvider", "CPUExecutionProvider"]
        if args.mode == "fast" and "CoreMLExecutionProvider" in available
        else ["CPUExecutionProvider"]
    )
    session = new_session(model, providers=providers)

    results: list[dict] = []
    failures: list[dict] = []
    base = source if source.is_dir() else source.parent
    for item in files:
        relative = item.relative_to(base)
        destination = unique_output_path(output, relative)
        try:
            with Image.open(item) as original:
                original.load()
                size = original.size
                cutout = remove(original.convert("RGB"), session=session)
            final = cutout.convert("RGBA")
            if args.background is not None:
                final = composite_background(final, args.background)
            final.save(destination, format="PNG")
            inspection = verify_output(destination, size, args.background is None)
            results.append({"input": str(item.resolve()), "output": str(destination.resolve()), **inspection})
        except (OSError, RuntimeError, UnidentifiedImageError, ValueError) as exc:
            failures.append({"input": str(item.resolve()), "error": str(exc)})

    summary = {
        "model": model,
        "mode": args.mode,
        "background": "transparent" if args.background is None else list(args.background),
        "output_directory": str(output.resolve()),
        "succeeded": len(results),
        "failed": len(failures),
        "results": results,
        "failures": failures,
    }
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
