"""Normalize generated character sheets into a deterministic 8x6 runtime atlas.

The generated masters have inconsistent canvas sizes and (mostly) 6 or 7 source
columns. This pass preserves the masters and creates a fixed 256px retina cell
atlas: eight frames per state, six states, feet anchored at y=236.
"""
from pathlib import Path
import json
import numpy as np
import cv2
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "public/assets/characters"
OUT = ROOT / "public/assets/characters-normalized"
OUT.mkdir(parents=True, exist_ok=True)

SOURCES = {
    "mara": ("mara-production-sheet.png", 7, 6, 7),
    "fin": ("fin-production-sheet.png", 7, 6, 7),
    "cleo": ("cleo-production-sheet.png", 7, 6, 7),
    "toby": ("toby-production-sheet.png", 7, 6, 7),
    "june": ("june-production-sheet.png", 7, 6, 7),
    "courier": ("courier-production-sheet.png", 7, 6, 6),
    "user_male": ("user-male-production-sheet.png", 7, 6, 6),
    "user_female": ("user-female-production-sheet.png", 7, 6, 6),
}
STATES = ["walk_front", "walk_back", "idle", "work", "interaction", "attention"]
CELL = 256
PAD = 18
MAX_CONTENT = 220
FEET_Y = 236

def trim_alpha(im):
    # Remove detached generation speckles/matte fragments before cropping. Keep
    # the main silhouette plus nearby connected details (e.g. shadow/accessory).
    rgba = np.array(im)
    alpha_arr = rgba[:, :, 3]
    binary = (alpha_arr > 12).astype(np.uint8)
    count, labels, stats, _ = cv2.connectedComponentsWithStats(binary, 8)
    if count > 1:
        main = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
        x, y, w, h, _ = stats[main]
        keep = np.zeros_like(binary)
        for idx in range(1, count):
            xx, yy, ww, hh, area = stats[idx]
            near = (xx < x + w + 14 and xx + ww > x - 14 and yy < y + h + 14 and yy + hh > y - 14)
            if idx == main or (area >= 80 and near):
                keep[labels == idx] = 1
        rgba[:, :, 3] = np.where(keep, alpha_arr, 0)
        im = Image.fromarray(rgba, "RGBA")
    alpha = im.getchannel("A")
    box = alpha.getbbox()
    return im.crop(box) if box else im.crop((0, 0, 1, 1))

def fit_and_anchor(pose):
    pose = trim_alpha(pose)
    scale = min(MAX_CONTENT / pose.width, MAX_CONTENT / pose.height, 1.0)
    pose = pose.resize((max(1, round(pose.width * scale)), max(1, round(pose.height * scale))), Image.Resampling.LANCZOS)
    x = (CELL - pose.width) // 2
    y = FEET_Y - pose.height
    return pose, (x, y)

all_manifest = {"schemaVersion": "0.1.0", "cell": [CELL, CELL], "columns": 8, "states": STATES, "characters": []}
for cid, (filename, cols, rows, valid_cols) in SOURCES.items():
    source = Image.open(SRC / filename).convert("RGBA")
    atlas = Image.new("RGBA", (CELL * 8, CELL * rows), (0, 0, 0, 0))
    frames = []
    for row, state in enumerate(STATES):
        source_frames = []
        for col in range(valid_cols):
            x0 = round(col * source.width / cols)
            x1 = round((col + 1) * source.width / cols)
            y0 = round(row * source.height / rows)
            y1 = round((row + 1) * source.height / rows)
            source_frames.append(source.crop((x0, y0, x1, y1)))
        # Pad short generated rows by holding the final pose so every state has
        # the same eight-frame contract. The source remains untouched for audit.
        while len(source_frames) < 8:
            source_frames.append(source_frames[-1].copy())
        for col, raw in enumerate(source_frames[:8]):
            pose, (px, py) = fit_and_anchor(raw)
            atlas.alpha_composite(pose, (col * CELL + px, row * CELL + py))
            frames.append({
                "name": f"{state}_{col:02d}",
                "state": state,
                "frame": col,
                "rect": [col * CELL, row * CELL, CELL, CELL],
                "pivot": [0.5, FEET_Y / CELL],
                "sourceColumn": min(col, valid_cols - 1),
                "padded": col >= valid_cols
            })
    out_path = OUT / f"{cid}-normalized.png"
    atlas.save(out_path, "PNG", optimize=True)
    all_manifest["characters"].append({
        "id": cid,
        "source": f"/assets/characters/{filename}",
        "normalized": f"/assets/characters-normalized/{out_path.name}",
        "sourceGrid": {"columns": cols, "validColumns": valid_cols, "rows": rows},
        "normalizedSize": [atlas.width, atlas.height],
        "status": "normalized-padded",
        "frames": frames
    })

(OUT / "manifest.json").write_text(json.dumps(all_manifest, indent=2) + "\n")
print(f"normalized {len(all_manifest['characters'])} character sheets into {OUT}")
