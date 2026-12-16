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
track=("$venv/bin/python" -B facetracker.py -c "${VTRACK_CAM:-0}" -W 1280 -H 720 -F 30 -i 127.0.0.1 -p 11573)
if [[ ${1:-} != cam ]]; then
  exec "${track[@]}" "$@"
fi
shift

# vtrack cam: tracking + the VTube Studio window as webcam "VTube Cam", no OBS needed
export DISPLAY="${DISPLAY:-:0}"
dev=""
for d in /sys/class/video4linux/video*; do
  [[ $(cat "$d/name" 2>/dev/null) == "VTube Cam" ]] && dev=/dev/${d##*/} && break
done
if [[ -z $dev ]]; then
  echo "!! no camera called \"VTube Cam\". Set it up once with v4l2loopback:" >&2
  echo "   options v4l2loopback video_nr=10 card_label=\"VTube Cam\" exclusive_caps=1" >&2
  exit 1
fi
for c in ffmpeg xprop; do
  command -v $c >/dev/null || { echo "!! $c is missing: sudo pacman -S ffmpeg xorg-xprop" >&2; exit 1; }
done
find_window() {
  local id
  for id in $(xprop -root _NET_CLIENT_LIST 2>/dev/null | grep -o '0x[0-9a-f]*'); do
    if xprop -id "$id" _NET_WM_NAME WM_NAME 2>/dev/null | grep -qF "\"${VTRACK_WIN:-VTube Studio}\""; then
      echo "$id"; return
    fi
  done
}
"${track[@]}" "$@" & tpid=$!
fpid=""
trap 'kill $tpid $fpid 2>/dev/null; wait 2>/dev/null' EXIT
trap 'exit 130' INT TERM
said=0
while kill -0 $tpid 2>/dev/null; do
  win=$(find_window || true)
  if [[ -z $win ]]; then
    (( said )) || echo ":: waiting for the VTube Studio window ..."
    said=1; sleep 2; continue
  fi
  said=0
  echo ":: VTube Cam is live ($dev), Ctrl+C to stop"
  ffmpeg -nostdin -hide_banner -loglevel error -f x11grab -draw_mouse 0 -framerate 30 -window_id "$win" -i "$DISPLAY" \
    -vf 'scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:(ow-iw)/2:(oh-ih)/2,format=yuv420p' \
    -f v4l2 "$dev" & fpid=$!
  while kill -0 $fpid 2>/dev/null && kill -0 $tpid 2>/dev/null; do sleep 1; done
  kill $fpid 2>/dev/null || true
  wait $fpid 2>/dev/null || true
  fpid=""; sleep 1
done
