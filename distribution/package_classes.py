"""Build the two public WoW Forever class packs from their shipping directories."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parent
PACKS = {
    "Druid": (1840654, "Restoration Druid", "DruidRestoration"),
    "Mage": (1840658, "Arcane Mage", "Arcane"),
}
ARCANE_LIMIT = 200_000_000


def toc_version(path):
    lines = path.read_text(encoding="utf-8-sig").splitlines()
    return next(line.split(":", 1)[1].strip() for line in lines if line.startswith("## Version:")), lines


def build(class_name, tag, out):
    version = tag.removeprefix("v")
    if not re.fullmatch(r"v\d+\.\d+\.\d+(?:-(?:alpha|beta|rc)\.\d+)?", tag):
        raise ValueError(f"Unexpected release tag {tag!r}")
    project, title, crest = PACKS[class_name]
    folder = ROOT / f"Epicast_{class_name}"
    class_version, lines = toc_version(folder / f"{folder.name}.toc")
    core_version, _ = toc_version(ROOT / "Epicast" / "Epicast.toc")
    if class_version != version or core_version != version:
        raise ValueError("Update the shipping Core and class TOCs to match the release tag.")
    if "## Dependencies: Epicast" not in lines or "## Interface: 16001" not in lines:
        raise ValueError("Expected the WoW Forever 1.60.1 interface and the Epicast dependency.")
    if [line.removeprefix("# Epicast Studio Crest: ") for line in lines if line.startswith("# Epicast Studio Crest: ")] != [crest]:
        raise ValueError(f"Expected exactly one playable crest: {crest}")
    if f'"{version}"' not in (folder / "ClassPack.lua").read_text(encoding="utf-8"):
        raise ValueError("Class registration build differs from the tag.")
    for line in lines:
        if line.strip() and not line.startswith("#") and not (folder / line.replace("\\", "/")).is_file():
            raise ValueError(f"Missing TOC entry {line}")

    out.mkdir(parents=True, exist_ok=True)
    archive = out / f"{folder.name}-{version}.zip"
    total = 0
    with ZipFile(archive, "w") as zipped:
        for source in sorted(folder.rglob("*")):
            if source.is_symlink():
                raise ValueError(f"Unexpected symbolic link: {source}")
            if source.is_dir():
                continue
            name = source.relative_to(ROOT).as_posix()
            data = source.read_bytes()
            if data.startswith(b"version https://git-lfs.github.com/spec/v1"):
                raise ValueError(f"Missing Git LFS content: {name}")
            if source.suffix.lower() == ".png" and not data.startswith(b"\x89PNG\r\n\x1a\n"):
                raise ValueError(f"Invalid PNG: {name}")
            total += len(data)
            entry = ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            zipped.writestr(entry, data, compress_type=ZIP_STORED if source.suffix.lower() == ".png" else ZIP_DEFLATED)
    if class_name == "Mage" and max(total, archive.stat().st_size) >= ARCANE_LIMIT:
        raise ValueError("Arcane exceeds the 200 MB download or unpacked size limit.")
    metadata = {
        "displayName": f"EpiCrest - {title} {version}",
        "releaseType": "alpha" if "-alpha." in version else "beta" if "-" in version else "release",
        "gameVersionNames": ["1.60.1"],
        "changelog": f"{title} for WoW Forever. Install EpiCrest Core {version}.\n\n[Release notes](https://github.com/Sovcat0608/EpiCrest/releases/tag/{tag})",
        "changelogType": "markdown",
        "relations": {"projects": [{"slug": "epicrest", "projectID": "1806184", "type": "requiredDependency"}]},
    }
    (out / "metadata.json").write_text(json.dumps(metadata, indent=2), encoding="utf-8")
    print(f"{archive.name}: {archive.stat().st_size:,} bytes ZIP, {total:,} unpacked; CurseForge project {project}")
    with archive.open("rb") as file:
        print("SHA-256:", hashlib.file_digest(file, "sha256").hexdigest())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("class_name", choices=PACKS)
    parser.add_argument("tag")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    build(args.class_name, args.tag, args.output)
