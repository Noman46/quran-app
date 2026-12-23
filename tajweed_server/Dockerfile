# The tajweed checker as a container: Render (render.yaml) or anywhere Docker runs.
FROM python:3.12-slim

RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg curl \
    && rm -rf /var/lib/apt/lists/*

RUN useradd -m -u 1000 user
USER user
ENV PATH=/home/user/.local/bin:$PATH PYTHONUNBUFFERED=1
WORKDIR /home/user/app

COPY --chown=user requirements.txt .
RUN pip install --no-cache-dir --user -r requirements.txt

COPY --chown=user fetch_model.sh .
RUN sh fetch_model.sh

COPY --chown=user server.py .

# Render sets PORT; elsewhere it defaults to 8765.
ENV PORT=8765
EXPOSE 8765
CMD uvicorn server:app --host 0.0.0.0 --port $PORT
