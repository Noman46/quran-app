# Tajweed checker

The web service behind the Quran app's **Check my tajweed** button (Practise sheet). It runs
[Tajweed v2](https://huggingface.co/Hisnlabs/tajweed-v2) (Apache-2.0) on a recording of one verse and returns
per-word remarks from the model's rule engine: red (*jali*, a clear mistake: another letter, vowel or sound) and
amber (*khafi*, a finer point such as the length of a madd).

The model only hears *how* the verse was recited; the app says which verse it is. It is a practice aid: by its own
model card it puts a remark on about 4–9% of words that were recited correctly, and it is not a teacher's judgement.

Recordings are processed in memory and not stored. Uploads are limited to 5 MB and 30 seconds of audio.

## Online: Render (free)

[![Deploy to Render](https://render.com/images/deploy-to-render-button.svg)](https://render.com/deploy?repo=https://github.com/Noman46/tajweed-checker)

`render.yaml` describes one free web service built from the `Dockerfile`. On the free plan the service sleeps after
about 15 minutes without requests; the first check after that waits roughly a minute while it starts.

## On your computer

Needs [uv](https://docs.astral.sh/uv/) and ffmpeg (`brew install ffmpeg`).

    ./fetch_model.sh                       # the model (23 MB), pinned to one revision
    uv venv --python 3.12 .venv
    uv pip install --python .venv/bin/python -r requirements.txt
    .venv/bin/uvicorn server:app --host 0.0.0.0 --port 8765

Or with Docker: `docker build -t tajweed-checker . && docker run -p 8765:8765 tajweed-checker`.

Check it: `curl localhost:8765/health`. In the app, Practise → Check my tajweed → **Checker address** points the app
at it, e.g. `192.168.0.103:8765` for a computer on the same Wi-Fi (`ipconfig getifaddr en0` on a Mac). The Android
emulator reaches the computer as `10.0.2.2:8765`, the iOS simulator as `localhost:8765`.

## API

    POST /check   multipart: audio (any format ffmpeg reads), surah, ayah (0 = the Bismillah), lang (en | ar)
    GET  /health

## Credits

Tajweed v2 by HisnLabs (Apache-2.0), built on tarteel-ai/whisper-base-ar-quran (Apache-2.0). Verse text from
`quran-transcript` (Tanzil Quran Text, CC BY 3.0, unmodified).
