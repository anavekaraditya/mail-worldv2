from pathlib import Path
from PIL import Image, ImageDraw

root = Path(__file__).resolve().parents[1]
out = root / "public/assets/tiles"
out.mkdir(parents=True, exist_ok=True)
img = Image.new("RGBA", (128, 104), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
top = [(64, 6), (122, 43), (64, 80), (6, 43)]
left = [(6, 43), (64, 80), (64, 98), (6, 61)]
right = [(64, 80), (122, 43), (122, 61), (64, 98)]
d.polygon(left, fill=(104, 132, 74, 255))
d.polygon(right, fill=(78, 104, 58, 255))
d.polygon(top, fill=(231, 177, 83, 255), outline=(183, 119, 51, 255))
d.line([(17, 43), (64, 73), (111, 43)], fill=(198, 137, 61, 255), width=2)
d.line([(29, 35), (64, 58), (99, 35)], fill=(198, 137, 61, 255), width=2)
d.line([(41, 27), (64, 42), (87, 27)], fill=(198, 137, 61, 255), width=2)
d.line([(17, 49), (64, 79)], fill=(126, 93, 48, 170), width=1)
d.line([(111, 49), (64, 79)], fill=(126, 93, 48, 150), width=1)
img.save(out / "wood-floor-tile.png", "PNG", optimize=True)
top_img = Image.new("RGBA", (128, 84), (0, 0, 0, 0))
td = ImageDraw.Draw(top_img)
top_poly = [(64, 3), (125, 42), (64, 81), (3, 42)]
td.polygon(top_poly, fill=(232, 179, 86, 255), outline=(183, 119, 51, 255))
td.line([(16, 42), (64, 72), (112, 42)], fill=(202, 141, 62, 220), width=2)
td.line([(29, 34), (64, 56), (99, 34)], fill=(202, 141, 62, 180), width=2)
td.line([(42, 26), (64, 40), (86, 26)], fill=(202, 141, 62, 160), width=2)
top_img.save(out / "wood-floor-top-tile.png", "PNG", optimize=True)
print(out / "wood-floor-tile.png")
