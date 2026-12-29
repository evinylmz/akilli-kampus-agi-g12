#!/usr/bin/env bash
# Gorev 10 / Bolum 5: BA_2026_2027_grup12.zip Teslim Paketi Olusturucu ve Gizli Veri Denetleyicisi
# Kullanim: ./scripts/build_submission_zip.sh [--dry-run]
# Sorumlu: evin_yilmaz
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

MODE="${1:-build}"
OUT_ZIP="${2:-BA_2026_2027_grup12.zip}"

python3 - "$MODE" "$OUT_ZIP" << 'PYEOF'
import fnmatch
import os
import sys
import zipfile
from pathlib import Path

mode = sys.argv[1]
out_zip = Path(sys.argv[2])
root = Path(".").resolve()

FORBIDDEN_DIRS = {".git", "__pycache__", ".venv", ".vscode", "trial"}
FORBIDDEN_PATTERNS = [
    ".env",
    "*.key",
    "*.pem",
    "*.crt",
    "passwd",
    "*.vdi",
    "*.vmdk",
    "*.ova",
    "*.tar",
    "*.zip",
    ".DS_Store",
]

REQUIRED_PATHS = [
    "README.md",
    "compose.yaml",
    ".env.example",
    "contributions.md",
    "config",
    "src",
    "scripts",
    "results",
    "evidence",
]

for req in REQUIRED_PATHS:
    if not (root / req).exists():
        print(f"[HATA] Zorunlu teslim dosya/klasoru eksik: {req}", file=sys.stderr)
        sys.exit(1)

included: list[Path] = []
skipped_secrets: list[str] = []

for dirpath, dirnames, filenames in os.walk(root):
    dirnames[:] = sorted(d for d in dirnames if d not in FORBIDDEN_DIRS)
    rel_dir = Path(dirpath).relative_to(root)
    for fname in sorted(filenames):
        rel_path = rel_dir / fname if str(rel_dir) != "." else Path(fname)
        rel_str = rel_path.as_posix()
        if any(fnmatch.fnmatch(fname, pat) or fnmatch.fnmatch(rel_str, pat) for pat in FORBIDDEN_PATTERNS):
            skipped_secrets.append(rel_str)
            continue
        included.append(rel_path)

print(f"[build_submission_zip] Taranan uygun dosya sayisi: {len(included)}")
print(f"[build_submission_zip] Guvenlik filtresiyle dislanan yerel/gizli dosyalar ({len(skipped_secrets)}): {skipped_secrets}")

if mode == "--dry-run":
    print("[build_submission_zip] Dry-run tamamlandi; arsiv yazilmadi.")
    sys.exit(0)

with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    for rel_path in included:
        zf.write(root / rel_path, arcname=rel_path.as_posix())

with zipfile.ZipFile(out_zip, "r") as zf:
    for name in zf.namelist():
        base = os.path.basename(name)
        if any(fnmatch.fnmatch(base, pat) for pat in [".env", "*.key", "*.pem", "*.crt", "passwd", "*.vdi", "*.tar"]):
            out_zip.unlink(missing_ok=True)
            print(f"[KRITIK HATA] Arsiv icinde yasakli dosya tespit edildi ve silindi: {name}", file=sys.stderr)
            sys.exit(1)

size_kb = out_zip.stat().st_size / 1024
print(f"[BASARILI] Teslim paketi hazir ve denetlendi: {out_zip} ({size_kb:.1f} KB)")
PYEOF
