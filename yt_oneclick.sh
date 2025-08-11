#!/usr/bin/env bash
set -euo pipefail

# ---------- Defaults ----------
URL_DEFAULT="https://www.youtube.com/watch?v=_UdV3I6u0yI"
OUT_DIR_DEFAULT="$HOME/Desktop/yt_project"
FPS_DEFAULT=25
IMG_EXT_DEFAULT="png"
START_DEFAULT=""
END_DEFAULT=""

# ---------- Help ----------
usage() {
  cat <<EOF
Usage: $(basename "$0") [-u <url>] [-o <out_dir>] [-f <fps>] [-x <img_ext>] [-s <start_sec>] [-e <end_sec>]

Options:
  -u  YouTube URL (default: $URL_DEFAULT)
  -o  Output folder (default: $OUT_DIR_DEFAULT)
  -f  Frames per second (default: $FPS_DEFAULT)
  -x  Image extension: png|jpg|jpeg|webp (default: $IMG_EXT_DEFAULT)
  -s  Start time in seconds (optional)
  -e  End time in seconds (optional)

Examples:
  $(basename "$0")
  $(basename "$0") -u "https://www.youtube.com/watch?v=dQw4w9WgXcQ" -f 25 -x png
  $(basename "$0") -s 10 -e 25
EOF
}

# ---------- Parse args ----------
URL="$URL_DEFAULT"
OUT_DIR="$OUT_DIR_DEFAULT"
FPS="$FPS_DEFAULT"
IMG_EXT="$IMG_EXT_DEFAULT"
START="$START_DEFAULT"
END="$END_DEFAULT"

while getopts ":u:o:f:x:s:e:h" opt; do
  case $opt in
    u) URL="$OPTARG" ;;
    o) OUT_DIR="$OPTARG" ;;
    f) FPS="$OPTARG" ;;
    x) IMG_EXT="$OPTARG" ;;
    s) START="$OPTARG" ;;
    e) END="$OPTARG" ;;
    h) usage; exit 0 ;;
    \?) echo "Unknown option: -$OPTARG"; usage; exit 2 ;;
    :) echo "Option -$OPTARG requires an argument."; usage; exit 2 ;;
  esac
done

# ---------- Checks ----------
command -v ffmpeg >/dev/null 2>&1 || { echo "❌ ffmpeg not found. Install with Homebrew: brew install ffmpeg"; exit 1; }
command -v yt-dlp >/dev/null 2>&1 || { echo "❌ yt-dlp not found. Install with: pip install yt-dlp (or brew install yt-dlp)"; exit 1; }

mkdir -p "$OUT_DIR"
cd "$OUT_DIR"

# Optional: Python venv (skip if not needed)
if [ ! -d "venv" ]; then
  if command -v python3 >/dev/null 2>&1; then
    python3 -m venv venv || true
  fi
fi
if [ -d "venv" ]; then
  # shellcheck disable=SC1091
  source "venv/bin/activate"
  python -m pip -q install --upgrade pip >/dev/null 2>&1 || true
  python -m pip -q install yt-dlp pytube >/dev/null 2>&1 || true
fi

echo "📁 Working in: $OUT_DIR"
echo "▶️  URL: $URL"
echo "🎯 FPS: $FPS | Ext: .$IMG_EXT"
[ -n "$START" ] && echo "⏱️  Start: $START sec"
[ -n "$END" ] && echo "⏱️  End:   $END sec"

# ---------- 1) Download ----------
# Save with safe title; fallback to 'video'
DL_NAME="%(title).200s.%(ext)s"
echo "⬇️  Downloading with yt-dlp..."
yt-dlp -f "bestvideo+bestaudio/best" -o "$DL_NAME" --merge-output-format mp4 "$URL"

# Resolve downloaded filename (prefer mp4)
VIDEO_FILE="$(ls -1 *.mp4 2>/dev/null | head -n 1 || true)"
if [ -z "${VIDEO_FILE}" ]; then
  # Fallback to any file
  VIDEO_FILE="$(ls -1 *.* 2>/dev/null | head -n 1 || true)"
fi
if [ -z "${VIDEO_FILE}" ]; then
  echo "❌ Downloaded file not found."
  exit 1
fi
echo "✅ Downloaded: ${VIDEO_FILE}"

# ---------- 2) Normalize to MP4 (H.264/AAC) ----------
BASE_NAME="${VIDEO_FILE%.*}"
MP4_DIR="mp4"
mkdir -p "$MP4_DIR"
MP4_PATH="$MP4_DIR/${BASE_NAME}.mp4"

echo "🎞️  Normalizing to MP4 (H.264/AAC)..."
ffmpeg -y -i "$VIDEO_FILE" -c:v libx264 -preset veryfast -crf 20 -c:a aac -b:a 160k -movflags +faststart "$MP4_PATH" >/dev/null 2>&1
echo "✅ MP4 ready: $MP4_PATH"

# ---------- 3) Extract frames at FPS ----------
FRAMES_DIR="frames/${BASE_NAME}"
mkdir -p "$FRAMES_DIR"

echo "🖼️  Exporting frames @ ${FPS} fps → $FRAMES_DIR"
FFMPEG_CMD=(ffmpeg -y)
# Put -ss/-to before -i for faster seeking (good enough for most cases)
[ -n "$START" ] && FFMPEG_CMD+=(-ss "$START")
[ -n "$END" ] && FFMPEG_CMD+=(-to "$END")
FFMPEG_CMD+=(-i "$MP4_PATH" -vf "fps=${FPS}" -start_number 0 "${FRAMES_DIR}/frame_%06d.${IMG_EXT}")

# Run extraction
"${FFMPEG_CMD[@]}" >/dev/null 2>&1
COUNT=$(ls -1 "$FRAMES_DIR"/*."$IMG_EXT" 2>/dev/null | wc -l | tr -d ' ')
echo "✅ Frames exported: ${COUNT}"

echo
echo "📦 Done!"
echo " MP4:    $MP4_PATH"
echo " Frames: $FRAMES_DIR"