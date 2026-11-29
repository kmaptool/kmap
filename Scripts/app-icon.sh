#!/bin/bash
# Rebuild every form of the app icon from its 2 drawings in Assets/app-icon:
# kmap.svg, and kmap-small.svg for 32 px and under, where the full drawing blurs.
#
# Needs rsvg-convert, ImageMagick and python3; iconutil too, for the .icns, so that
# part is skipped off a Mac.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ICONS="$ROOT/Assets/app-icon"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# The drawing that reads at this size.
drawing() {
    if [ "$1" -le 32 ]; then echo "$ICONS/kmap-small.svg"; else echo "$ICONS/kmap.svg"; fi
}

for SIZE in 16 24 32 48 64 128 256 512; do
    rsvg-convert -w "$SIZE" -h "$SIZE" "$(drawing "$SIZE")" -o "$ICONS/png/kmap-$SIZE.png"
done

# An .ico holding the PNGs as they are, which ImageMagick will not write.
python3 - "$ICONS" <<'PY'
import struct, sys
icons = sys.argv[1]
sizes = [16, 24, 32, 48, 64, 128, 256]
images = [open("%s/png/kmap-%d.png" % (icons, size), "rb").read() for size in sizes]
offset = 6 + 16 * len(sizes)
head = struct.pack("<HHH", 0, 1, len(sizes))
for size, image in zip(sizes, images):
    # A side of 256 is written as 0.
    head += struct.pack("<BBBBHHII", size % 256, size % 256, 0, 0, 1, 32, len(image), offset)
    offset += len(image)
open(icons + "/kmap.ico", "wb").write(head + b"".join(images))
PY

command -v iconutil >/dev/null || { echo "no iconutil: kmap.icns left as it is"; exit 0; }

# A Mac icon is 824 of 1024 across, with a clear margin round it.
SET="$WORK/kmap.iconset"
mkdir "$SET"
mac() {
    local size="$1" name="$2" body=$(($1 * 824 / 1024))
    rsvg-convert -w "$body" -h "$body" "$(drawing "$size")" -o "$WORK/body.png"
    magick -size "${size}x${size}" xc:none "$WORK/body.png" -gravity center -composite "$SET/$name.png"
}
for SIZE in 16 32 128 256 512; do
    mac "$SIZE" "icon_${SIZE}x${SIZE}"
    mac $((SIZE * 2)) "icon_${SIZE}x${SIZE}@2x"
done
iconutil -c icns "$SET" -o "$ICONS/kmap.icns"
