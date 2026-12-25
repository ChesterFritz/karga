#!/usr/bin/env bash
# Draws the app icons for older Android versions and for iPhone.
# Needs rsvg-convert and ffmpeg. Android 8 and newer uses the drawable in res/ instead.
set -euo pipefail
cd "$(dirname "$0")/.."
t=$(mktemp -d); trap 'rm -r "$t"' EXIT

icon() { # $1 = corner radius of the background
  cat <<S
<svg xmlns="http://www.w3.org/2000/svg" viewBox="18 18 72 72">
<rect x="18" y="18" width="72" height="72" rx="$1" fill="#00414C"/>
<g transform="translate(54 56) scale(1.12) translate(-54 -56)">
<path fill="#FFCF24" d="M37,28h34a5,5 0 0 1 5,5v32a5,5 0 0 1 -5,5H37a5,5 0 0 1 -5,-5V33a5,5 0 0 1 5,-5zM50,69h8v15h-8z"/>
<path fill="#00414C" d="M42,36h7.6v11.2L59,36h9L57.6,47.9L68.6,62h-9.3l-6.9,-9.2l-2.8,3.1V62H42z"/>
</g></svg>
S
}
icon 14 >"$t/round.svg"; icon 0 >"$t/square.svg"

for d in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  rsvg-convert -w "${d#*:}" -h "${d#*:}" "$t/round.svg" -o "android/app/src/main/res/mipmap-${d%:*}/ic_launcher.png"
done

# Apple refuses icons with a transparency channel, so these are saved without one.
for f in ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png; do
  px=$(python3 -c "import re,sys; a,b=re.search(r'-([\d.]+)x[\d.]+@(\d)x', sys.argv[1]).groups(); print(round(float(a)*int(b)))" "$f")
  rsvg-convert -w "$px" -h "$px" "$t/square.svg" -o "$t/i.png"
  ffmpeg -loglevel error -y -i "$t/i.png" -pix_fmt rgb24 "$f"
done
