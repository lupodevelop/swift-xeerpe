#!/bin/sh
# Renders the demo loops (recorder, pack, orb) offscreen, frame by frame,
# and encodes into out-dir (default gifs/, not tracked):
#   <scene>.gif        each loop, 800 px, 30 fps
#   xeerpe-demo.gif    all of them in a row, each after its title card and
#                      ending on its last state, on one shared palette
#   xeerpe-demo.mp4    the same reel at full resolution
# and the README copy of the reel, assets/gif/xeerpe-demo.gif (640 px,
# 20 fps). Needs ffmpeg and ImageMagick. The preview is built first; no
# window opens and the pointer is never touched.
#
# usage: Tools/demo-gifs/render.sh [out-dir] [scene ...]
set -eu
root=$(cd "$(dirname "$0")/../.." && pwd)
out=${1:-"$root/gifs"}
[ $# -gt 0 ] && shift
scenes=${*:-"recorder pack orb"}
command -v ffmpeg >/dev/null || { echo "ffmpeg not found" >&2; exit 1; }
command -v magick >/dev/null || { echo "magick (ImageMagick) not found" >&2; exit 1; }
(cd "$root" && swift build --product xeerpe-preview >/dev/null)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$out" "$work/all" "$root/assets/gif"

frames() { (cd "$root" && XEERPE_FRAMES=$1 .build/debug/xeerpe-preview "$work/$1" >/dev/null); }
gif() {
    ffmpeg -loglevel error -y -framerate 30 -i "$1/%04d.png" \
        -vf "scale=800:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=256:stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a:diff_mode=rectangle" \
        -loop 0 "$2"
    echo "$2"
}

# In the reel each demo stops before its loop turns back to the start (the
# share of it kept is below), holds its last frame for `hold` frames, and
# fades in from the backdrop and out to it over `fade` frames.
keep() { case $1 in recorder) echo 92 ;; pack) echo 92 ;; orb) echo 85 ;; *) echo 100 ;; esac; }
fade=15
hold=30
backdrop="rgb(9,9,13)"
n=0
for scene in $scenes; do
    frames "title-$scene"
    frames "$scene"
    gif "$work/$scene" "$out/$scene.gif"
    for f in "$work/title-$scene"/*.png; do
        n=$((n + 1))
        ln -s "$f" "$work/all/$(printf %04d "$n").png"
    done
    count=$(ls "$work/$scene" | wc -l)
    kept=$(( count * $(keep "$scene") / 100 ))
    total=$(( kept + hold ))
    i=0
    while [ "$i" -lt "$total" ]; do
        i=$((i + 1)); n=$((n + 1))
        f="$work/$scene/$(printf %04d $(( i <= kept ? i : kept ))).png"
        target="$work/all/$(printf %04d "$n").png"
        edge=$(( i <= total - i + 1 ? i : total - i + 1 ))
        if [ "$edge" -le "$fade" ]; then
            magick "$f" -fill "$backdrop" -colorize $(( 100 - 100 * edge / (fade + 1) )) "PNG32:$target"
        else
            ln -s "$f" "$target"
        fi
    done
done
gif "$work/all" "$out/xeerpe-demo.gif"
ffmpeg -loglevel error -y -framerate 30 -i "$work/all/%04d.png" -vf scale=1600:-2:flags=lanczos \
    -c:v libx264 -pix_fmt yuv420p -crf 16 -preset slow -movflags +faststart "$out/xeerpe-demo.mp4"
echo "$out/xeerpe-demo.mp4"

# A lighter copy of the reel for the README: 640 px, 20 fps.
ffmpeg -loglevel error -y -i "$out/xeerpe-demo.mp4" \
    -vf "fps=20,scale=640:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=192:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
    -loop 0 "$root/assets/gif/xeerpe-demo.gif"
echo "$root/assets/gif/xeerpe-demo.gif"
