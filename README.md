# VISION SOS-GK v4
**AI Safety Monitor — Hand Gesture + Emotion + Motion Detection + Air Drawing**
*GOWSIK © 2026*

---

## What changed in v4

### 1. Camera mirror view
`cv2.flip(frame, 1)` is applied right after capture, before any processing. Raise your right hand → it appears on the right side of the screen, like looking in a mirror. Hand tracking, motion detection, emotion, and drawing all operate on the mirrored frame consistently.

### 2. Air drawing — now a real vector drawing tool
Previously drawing was just baked pixels on a persistent canvas, which is why strokes looked like they "drifted." It's now rebuilt as proper vector strokes (`{id, points[], color}`), which makes everything below possible:

| Gesture | Mode | What it does |
|---|---|---|
| ☝ POINTING (index only) | **Draw** | Lays down new points at your fingertip, connected into a stroke |
| 🤌 PINCH (thumb+index close) | **Move** | Grabs the nearest existing stroke and drags it with your hand |
| ✊ FIST | **Erase** | Removes any stroke points within the eraser radius of your fist |

The dashboard shows which mode is active (draw/move/erase badges + highlighted legend pills) and the eraser radius is adjustable live via a slider (8–120 px) — changes are sent to `/api/eraser_size` and picked up by the camera thread within one frame.

### 3. Optional 3D extrusion view
Click **🧊 VIEW IN 3D** to open a modal that fetches your current strokes (`GET /api/strokes`, normalized 0–1 coordinates) and extrudes each closed stroke into a 3D mesh using Three.js, rendered with adjustable depth and mouse-orbit/zoom controls. This is off by default and only runs when you open it — it doesn't affect camera performance.

This is a real, working extrusion (not a placeholder): each stroke becomes its own `THREE.ExtrudeGeometry` with bevel, lit with directional + ambient lights. Strokes need at least 3 points to form a shape.

### 4. Camera stutter — fixed at the root cause
The actual cause was `DeepFace.analyze()` running **synchronously inside the camera loop** every 8th frame. DeepFace inference can take 100–400ms+ on CPU, during which capture/hand-tracking/broadcast all stalled — that's the stutter.

**Fix:** `EmotionWorker` runs DeepFace in its own background thread. The camera loop submits a frame for analysis and immediately continues — it never waits. It always reads whatever the worker's `latest` result is, which updates whenever DeepFace finishes (asynchronously). If the worker is still busy with a previous frame, new submissions are simply skipped rather than queued, so it never falls behind.

### 5. WebSocket hardening for SOS
- **Heartbeat**: server pings every 15s; dead sockets (closed tabs, dropped wifi) get cleaned up instead of silently holding stale state.
- **Non-blocking frame push**: `_push_frame()` drops the oldest queued frame instead of blocking the camera thread when a client is slow — this is what could previously cause an SOS alert frame to get delayed behind a backlog.
- **Slow-socket isolation**: each socket send has a 2s timeout in the broadcaster; a stuck client can't hold up delivery to other clients.
- **prevAlert reset**: still resets on pause/stop, so SOS always re-fires fresh after every release-then-hold cycle (unchanged from v3, re-verified here).

### 6. Screenshot/incident save — now atomic + verified
`_save_evidence_atomic()` replaces the old fire-and-forget save:
1. Writes the screenshot to disk
2. **Verifies** the file exists and is non-trivial size (catches partial/corrupt writes)
3. Inserts the incident row into SQLite
4. **Reads back** the most recent incident row and confirms it matches what was just written
5. Retries up to 2 times on any failure, with a short backoff

If all retries fail, it logs clearly and returns `None` rather than silently pretending it succeeded — so "data not found" failures are now visible in the console instead of invisible.

---

## Project structure

```
vision_sos_gk/
├── backend/
│   ├── __init__.py
│   ├── main.py            ← FastAPI server + camera loop + EmotionWorker
│   ├── hand_tracker.py    ← MediaPipe gestures + vector drawing engine
│   ├── database.py        ← SQLite incidents + CSV export
│   ├── emotion.py         ← DeepFace wrapper (sync function, called by worker)
│   ├── decision_engine.py ← Threat level logic
│   └── utils.py           ← Screenshots, uptime, b64
├── dashboard.html         ← Frontend (Three.js loaded via CDN for 3D view)
├── requirements.txt
├── run.bat                ← Windows launcher
└── run.sh                 ← Mac/Linux launcher
```

---

## Running it

```bash
# 1. Install dependencies
pip install -r requirements.txt

# 2. Start the server — from the vision_sos_gk/ folder
python -m uvicorn backend.main:app --host 0.0.0.0 --port 8000 --reload

# Or just run the launcher:
#   Windows: run.bat
#   Mac/Linux: ./run.sh

# 3. Open the dashboard
# http://localhost:8000
```

---

## Gestures

### Single hand
| Gesture | Sign | Trigger |
|---------|------|---------|
| HI! | 🖐 | All 4 fingers up |
| FIST | ✊ | All fingers closed — also the ERASE gesture during drawing |
| THUMBS UP / DOWN | 👍 👎 | Only thumb extended |
| POINTING | ☝ | Only index up — also the DRAW gesture |
| PEACE | ✌ | Index + middle |
| ROCK ON | 🤟 | Index + pinky |
| OK SIGN / PINCH | 👌 🤌 | Thumb+index tips close — also the MOVE/GRAB gesture |
| CALL ME | 🤙 | Thumb + pinky |
| **SOS (THREE)** | 3️⃣ | **3 fingers held for 5 seconds → EMERGENCY** |

### Dual hand
| Gesture | Sign | Trigger |
|---------|------|---------|
| HEART | ❤️ | Both thumb+index tips brought together across hands |
| FRAME | 🖼️ | Both HI! hands spread wide apart |
| CLAP | 👏 | Both fists brought together |
| NAMASTE | 🙏 | Both fists close together near center |
| STOP | 🛑 | One open hand + one fist |
| X-CROSS | ❌ | Both ROCK ON hands crossing |

### Air drawing controls
1. **Draw**: point with index finger — a line follows your fingertip
2. **Move**: pinch thumb+index — grabs the nearest stroke and drags it as you move your hand; release the pinch to drop it
3. **Erase**: make a fist near any stroke — removes points within the eraser radius
4. Adjust eraser size with the slider in the dashboard (8–120 px)
5. **Clear Draw** button wipes everything
6. **View in 3D** opens an extruded 3D model of your current sketch

### SOS usage
1. Hold up exactly 3 fingers
2. Keep them up — the red progress bar fills over 5 seconds
3. At 100% → SOS CONFIRMED → red alert + toast notification + screenshot saved + CSV recorded
4. Lower your hand to reset — then you can trigger again

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| Camera feels laggy/stuttery | DeepFace blocking camera thread | ✅ Fixed — runs in background `EmotionWorker` thread |
| Drawing looks like it's drifting | Old canvas was baked pixels, no anchor | ✅ Fixed — vector strokes with stable point lists |
| SOS toast stuck after first trigger | `prevAlert` never reset | ✅ Fixed in v3, re-verified in v4 with heartbeat |
| Screenshots/CSV occasionally missing | Save wasn't verified, silent failures | ✅ Fixed — atomic save with read-back verification + retry |
| Eraser too big/small | No size control existed | ✅ Fixed — slider, 8–120px, live update |
| 3D view shows nothing | No strokes drawn yet, or strokes have <3 points | Draw a closed-ish shape first, then open 3D view |
| `ModuleNotFoundError: backend.database` | Missing modules | ✅ All modules included |
| Camera freezes on Mac/Linux | CAP_DSHOW is Windows-only | ✅ Platform auto-detect |
