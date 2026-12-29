import json
import sys
from pathlib import Path

from PIL import Image

shots, images = Path(sys.argv[1]), Path(sys.argv[2])
index_file = images / "index.json"
index = {entry["file"]: entry for entry in json.loads(index_file.read_text())} if index_file.exists() else {}

for source in sorted(shots.rglob("*.png")):
    entry = json.loads(source.with_suffix(".json").read_text())
    target = images / (entry["file"] + ".webp")
    target.parent.mkdir(parents=True, exist_ok=True)
    picture = Image.open(source).convert("RGB")
    height = round(picture.height * 603 / picture.width)
    picture.resize((603, height), Image.LANCZOS).save(target, "WEBP", quality=82, method=6)
    entry["file"] += ".webp"
    index[entry["file"]] = entry

kept = [index[name] for name in sorted(index) if (images / name).exists()]
index_file.write_text(json.dumps(kept, indent=2, ensure_ascii=False) + "\n")
print(len(kept), "pictures")
