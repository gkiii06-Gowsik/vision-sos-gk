#!/bin/bash
echo "============================================================"
echo "  VISION SOS-GK v3 — GOWSIK 2026"
echo "============================================================"
cd "$(dirname "$0")"
python -m uvicorn backend.main:app --host 0.0.0.0 --port 8000 --reload
