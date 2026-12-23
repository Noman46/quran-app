#!/bin/sh
# Downloads Tajweed v2 (Apache-2.0, https://huggingface.co/Hisnlabs/tajweed-v2), pinned to one revision so its
# remarks don't change under us. The model is 23 MB (int8 ONNX); the rule engine is imam.py and warsh.py.
set -e
REV=b3b0503d32b4d9a8a0447880b4564fd3e9d69c15
DIR="$(dirname "$0")/model"
mkdir -p "$DIR/onnx"
for f in config.json imam.py warsh.py inference.py README.md onnx/model-int8.onnx; do
  [ -f "$DIR/$f" ] || curl -fL --retry 3 -o "$DIR/$f" "https://huggingface.co/Hisnlabs/tajweed-v2/resolve/$REV/$f"
done
echo "Model in $DIR"
