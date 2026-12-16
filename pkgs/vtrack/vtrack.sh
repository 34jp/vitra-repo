#!/usr/bin/env bash
# vtrack - OpenSeeFace face tracking for VTube Studio
set -e
venv="${XDG_DATA_HOME:-$HOME/.local/share}/vtrack/venv"
if [[ ! -f $venv/.ready ]]; then
  echo ":: first run, installing python dependencies into $venv"
  uv venv --clear -p 3.12 "$venv"
  uv pip install -p "$venv/bin/python" 'numpy<2' onnxruntime 'opencv-python-headless<4.12' pillow
  touch "$venv/.ready"
fi
cd /usr/share/vtrack
exec "$venv/bin/python" -B facetracker.py -c "${VTRACK_CAM:-0}" -W 1280 -H 720 -F 30 -i 127.0.0.1 -p 11573 "$@"
