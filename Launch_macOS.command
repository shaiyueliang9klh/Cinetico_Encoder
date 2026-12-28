#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

if [ ! -d ".venv" ]; then
    echo "[Cinético Encoder] Creating local virtual environment (.venv)..."
    python3 -m venv .venv
fi

if ! .venv/bin/python -c "import customtkinter, PIL, psutil, packaging, darkdetect" >/dev/null 2>&1; then
    echo "[Cinético Encoder] Installing dependencies from requirements.txt..."
    .venv/bin/pip install -r requirements.txt
fi

exec .venv/bin/python Cinetico_Encoder.py
