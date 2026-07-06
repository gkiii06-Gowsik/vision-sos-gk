@echo off
title VISION SOS-GK v3.0 - GOWSIK
echo ============================================================
echo   VISION SOS-GK v3 — GOWSIK 2026
echo ============================================================
cd /d "%~dp0"
pip install -r requirements.txt -q
python -m uvicorn backend.main:app --host 0.0.0.0 --port 8000 --reload
pause
