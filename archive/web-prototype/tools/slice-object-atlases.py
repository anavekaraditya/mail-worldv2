"""Extract isolated transparent object slices from generated room atlases."""
from pathlib import Path
import json
import numpy as np
import cv2
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "public/assets"
OUT = ASSETS / "slices"
OUT.mkdir(parents=True, exist_ok=True)

SOURCES = {
    "room-kit": ("mailroom-room-kit-atlas.png", 5000),
    "furniture-kit": ("mailroom-furniture-kit-atlas.png", 5000),
    "mail-states": ("mailroom-mail-states-atlas.png", 5000),
}

for group, (filename, min_area) in SOURCES.items():
    source = Image.open(ASSETS / filename).convert("RGBA")
    rgba = np.array(source)
    alpha = rgba[:, :, 3]
    binary = (alpha > 12).astype(np.uint8)
    count, labels, stats, _ = cv2.connectedComponentsWithStats(binary, 8)
    candidates = []
    for idx in range(1, count):
        x, y, w, h, area = stats[idx]
        if area >= min_area:
            candidates.append((y, x, idx, w, h, area))
    candidates.sort()
    group_out = OUT / group
    group_out.mkdir(parents=True, exist_ok=True)
    records = []
    for order, (_, _, idx, w, h, area) in enumerate(candidates, 1):
        x, y = int(stats[idx, 0]), int(stats[idx, 1])
        pad = 12
        x0, y0 = int(max(0, x - pad)), int(max(0, y - pad))
        x1, y1 = int(min(source.width, x + w + pad)), int(min(source.height, y + h + pad))
        crop = rgba[y0:y1, x0:x1].copy()
        crop[:, :, 3] = np.where(labels[y0:y1, x0:x1] == idx, crop[:, :, 3], 0)
        out_name = f"{group}-{order:02d}.png"
        Image.fromarray(crop, "RGBA").save(group_out / out_name, "PNG", optimize=True)
        records.append({
            "id": f"{group}_{order:02d}",
            "source": f"/assets/{filename}",
            "slice": f"/assets/slices/{group}/{out_name}",
            "sourceRect": [x0, y0, x1 - x0, y1 - y0],
            "trimmedSize": [x1 - x0, y1 - y0],
            "sourceComponentArea": int(area),
            "pivot": [0.5, 1.0],
            "collision": "needs-authoring",
            "occludes": "needs-authoring"
        })
    (group_out / "manifest.json").write_text(json.dumps({
        "schemaVersion": "0.1.0",
        "group": group,
        "source": f"/assets/{filename}",
        "extraction": "connected-component-alpha",
        "slices": records
    }, indent=2) + "\n")
    print(f"{group}: {len(records)} slices")
