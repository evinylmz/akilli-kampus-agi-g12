#!/usr/bin/env bash
# Gorev 6: hesap testlerini calistirir, sonra ozet tablolari ve grafikleri uretir.
# Kullanim: ./scripts/analyze.sh [analyze.py secenekleri]
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

image=akilli-kampus-analysis:1.0.0  # src/analysis/Dockerfile degisirse surumu artir
docker image inspect "$image" >/dev/null 2>&1 || docker build --quiet --tag "$image" src/analysis >/dev/null
run=(docker run --rm --network none --user "$(id -u):$(id -g)" -v "$PWD:/work" "$image")
"${run[@]}" python -m unittest discover -s scripts -p 'test_*.py'
"${run[@]}" python scripts/analyze.py "$@"
