"""Tajweed check service for the Quran app.

The app sends a recording of one verse; this runs Tajweed v2 (Hisnlabs/tajweed-v2, Apache-2.0) on it and returns
per-word remarks from the model's rule engine (imam.py). The model only hears *how* the verse was recited: the verse
itself comes from the request.

  ./fetch_model.sh
  uv venv --python 3.12 .venv && uv pip install --python .venv/bin/python -r requirements.txt
  .venv/bin/uvicorn server:app --host 0.0.0.0 --port 8765

Online it runs on Render's free plan: see Dockerfile and render.yaml.

Needs ffmpeg on the PATH, to read the recordings.

POST /check   multipart: audio (any format ffmpeg can read), surah, ayah, lang (en | ar)
GET  /health
"""
import json
import os
import subprocess
import sys
import tempfile

import numpy as np
import onnxruntime as ort
from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from faster_whisper.feature_extractor import FeatureExtractor

MODEL_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'model')
sys.path.insert(0, MODEL_DIR)
import imam  # noqa: E402  (the model's rule engine, fetched with the model)
from quran_transcript import Aya  # noqa: E402

RATE = 16000
LEAD = int(RATE * 0.4)  # the training clips start and end with silence
MAX_SECONDS = 30  # the model hears one verse or phrase at a time
MAX_BYTES = 5 * 1024 * 1024  # a 30-second recording is well under 1 MB

_meta = json.load(open(os.path.join(MODEL_DIR, 'config.json')))
_session = ort.InferenceSession(os.path.join(MODEL_DIR, 'onnx', 'model-int8.onnx'), providers=['CPUExecutionProvider'])
_features = FeatureExtractor(feature_size=80)

app = FastAPI(title='Quran tajweed check')


def decode(path: str) -> np.ndarray:
    """The recording as 16 kHz mono float samples."""
    pcm = subprocess.run(['ffmpeg', '-nostdin', '-loglevel', 'error', '-i', path, '-f', 's16le', '-ac', '1',
                          '-ar', str(RATE), '-'], capture_output=True, check=True, timeout=30).stdout
    return np.frombuffer(pcm, '<i2').astype(np.float32) / 32768


def hear(audio: np.ndarray, riwaya: str = 'hafs'):
    """The model's best reading of the audio, in the Quran phonetic script, with each symbol's probability and time.
    The same steps as the model's inference.py, with the session loaded once."""
    audio = np.concatenate([np.zeros(LEAD, np.float32), audio.astype(np.float32), np.zeros(LEAD, np.float32)])
    mel = _features(audio, padding=0)
    mel = mel[:, : min(3000, mel.shape[1] // 2 * 2)]
    lp = _session.run(None, {'mel': mel[None].astype(np.float32),
                             'riwaya': np.array([_meta['riwayat'].index(riwaya)], np.int64)})[0][0]
    ids, step = lp.argmax(-1), len(audio) / RATE / lp.shape[0]
    out, probs, times, prev = [], [], [], 0
    for t, i in enumerate(ids):  # CTC best path: blank = 0, repeats collapsed
        if i != prev and i != 0:
            out.append(_meta['phonemes'][i - 1])
            probs.append(float(np.exp(lp[t, i])))
            times.append((t + 0.5) * step - LEAD / RATE)
        prev = i
    last = [t for t, i in enumerate(ids) if i != 0]
    times.append(((last[-1] + 1) * step - LEAD / RATE) if last else 0.0)
    return ''.join(out), probs, times


@app.get('/health')
def health():
    return {'ok': True, 'model': 'Hisnlabs/tajweed-v2', 'riwayat': _meta['riwayat']}


@app.post('/check')
async def check(audio: UploadFile = File(...), surah: int = Form(...), ayah: int = Form(...), lang: str = Form('en')):
    if not 1 <= surah <= 114 or ayah < 0:
        raise HTTPException(400, 'Unknown verse.')
    if lang not in ('en', 'ar'):
        lang = 'en'
    # The app's verse 0 is the Bismillah before a surah: the same words as 1:1.
    if ayah == 0:
        surah, ayah = 1, 1
    try:
        words = Aya(surah, ayah).get().uthmani.split(' ')
    except Exception:
        raise HTTPException(400, 'Unknown verse.')

    data = await audio.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise HTTPException(413, f'Recite one verse at a time: at most {MAX_SECONDS} seconds.')
    with tempfile.NamedTemporaryFile(suffix=os.path.splitext(audio.filename or '')[1] or '.wav') as f:
        f.write(data)
        f.flush()
        try:
            samples = decode(f.name)
        except Exception:
            raise HTTPException(400, 'Could not read the recording.')
    seconds = len(samples) / RATE
    if seconds < 0.5:
        raise HTTPException(400, 'The recording is too short.')
    if seconds > MAX_SECONDS:
        raise HTTPException(400, f'Recite one verse at a time: at most {MAX_SECONDS} seconds.')

    heard, probs, times = hear(samples)
    if not heard:
        return {'heard': '', 'words': [], 'silent': True}
    ref = imam.recited(words, heard)
    result = imam.listen(ref, heard, heard_probs=probs, min_prob=0.3, min_prob_jali=0.7, langs=(lang,),
                         heard_times=times)
    return {
        'heard': heard,
        'seconds': round(seconds, 1),
        'words': [
            {
                'word': w['word'],
                'ok': w['ok'],
                'notes': [{'severity': n['severity'], 'rule': n['rule'], 'message': n['msg'][lang]} for n in w['notes']],
                'madd': [{'name': m['name'][lang], 'counts': m['heard']} for m in w['madd']],
            }
            for w in result
        ],
    }
