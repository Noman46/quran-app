# Tajweed checker — the current solution

Status (2026-12-23): working online. The checker runs on Render's free plan at
**https://tajweed-checker.onrender.com**; the app (1.3.0) uses it by default,
from anywhere with internet. The Mac is no longer needed.

## How it fits together

```
 Phone (Quran app)                          Render free web service (Docker)
 ─────────────────                          ────────────────────────────────
 Practise sheet                             FastAPI service (tajweed_server/)
  1. record the verse (m4a)                  3. ffmpeg: audio → 16 kHz mono
  2. "Check my tajweed" ── HTTPS POST ──▶    4. Tajweed v2 model (ONNX, 23 MB)
     audio + surah + verse     /check            hears the sounds recited
                                             5. rule engine (imam.py) compares them
                                                with the verse's expected sounds
  7. shows each word:   ◀── JSON ─────────   6. per-word remarks
     green / red / amber
```

- The app says which verse it is; the model only judges *how* it was recited.
- **Red (jali):** a clear mistake — another letter, vowel or sound
  (e.g. "pronounced ل instead of ن").
- **Amber (khafi):** a finer point of tajweed, such as the length of a madd.
- **Green:** the word sounds right.
- Madd length is judged against the reciter's own pace, so reciting fast is
  not counted as a mistake.
- It is a practice aid. By its model card it marks about 4–9% of correctly
  recited words; the teacher has the final word. The app says so under the
  results.
- Recordings are processed in memory and not stored. Uploads are capped at
  5 MB and 30 seconds.

## Hosting

| | |
|---|---|
| Live address | https://tajweed-checker.onrender.com (`/health`, `/check`) |
| Host | Render, free plan — workspace "My Workspace", blueprint `tajweed-checker.` |
| Code it builds from | public GitHub repo https://github.com/Noman46/tajweed-checker (`main`) |
| Build | `Dockerfile` + `render.yaml` (one free web service) |
| Memory | ~180 MB of the free 512 MB |
| Speed | ~5–7 s per check (small free CPU); under 1 s on the Mac |
| Sleep | after ~15 min unused; the first check then waits ~1 min. The app shows "Waking up the checker…" after 15 s and waits up to 150 s. |

**Updating the online checker:** the GitHub repo is a copy of `tajweed_server/`
(without `.venv/` and `model/`). Change the files here, copy them into the repo,
commit and push to `main`; Render rebuilds automatically.

Why Render: Hugging Face Spaces now need PRO ($9/month) for Docker apps; Render's
free web service runs the same container with no card.

## Where things are

| Part | Location |
|---|---|
| Server | `tajweed_server/server.py` (FastAPI) |
| Container | `tajweed_server/Dockerfile`, `tajweed_server/render.yaml` |
| Model download | `tajweed_server/fetch_model.sh` (pinned revision; `model/` not in git) |
| Packages | `tajweed_server/requirements.txt` (pinned to tested versions) |
| How to run | `tajweed_server/README.md` |
| App: talking to the server, default address | `lib/features/practice/tajweed_check.dart` |
| App: button, wake-up message, results | `lib/features/practice/practice_sheet.dart` |
| App: saved server address | `LocalStore.tajweedServer` in `lib/data/local_store.dart` |

## Using it from the phone

1. Install `build/app/outputs/flutter-apk/quran-1.3.0-online-checker.apk`.
2. Open a verse → **Practise** → record → **Check my tajweed**.
3. If a Mac address (`192.168.0.103:8765`) was saved in the 1.2.0 app: open
   **Checker address**, clear the field, Save — that goes back to the online
   checker.

## Running it on the Mac instead (optional)

Still possible, e.g. for faster checks at home:

```
cd /Users/cefalo/Documents/WORK/my-pet-project/quran/tajweed_server
.venv/bin/uvicorn server:app --host 0.0.0.0 --port 8765
```

Then set **Checker address** in the app to the Mac's Wi-Fi address
(`ipconfig getifaddr en0`, e.g. `192.168.0.103:8765`). For this the app keeps
the plain-HTTP permissions for the local network (Android
`usesCleartextTraffic`, iOS `NSAllowsLocalNetworking`); remove them if this
option is never used.

## Tested

- Online (Render): Alafasy recitations of 112:1, 1:3 and 1:4 all green; 1:4
  checked as 1:3 marked both words — the same results as on the Mac.
- On the Mac: seen end to end in the app on the iOS simulator.
- Not yet tested: the 1.3.0 app against the online checker on a real phone,
  and the user's own voice.

## Decided against (for now)

- Running the checker inside the phone: needs the phonetizer (~9,500 lines of
  Python) rewritten or pre-computed — weeks of work.
- Hugging Face Spaces: Docker apps need PRO ($9/month).
- Tailscale with the Mac as server: free, but the Mac must stay on.

## Credits

Tajweed v2 by HisnLabs (Apache-2.0), on tarteel-ai/whisper-base-ar-quran
(Apache-2.0). Verse text via `quran-transcript` (Tanzil Quran Text, CC BY 3.0).
