#!/bin/sh
# Downloads the fonts (Google Fonts, OFL) and copies the pictures the concept
# screens use. Run from this folder.
set -e
mkdir -p assets && cd assets
get() {
  url=$(curl -sS "https://fonts.googleapis.com/css2?family=$1:wght@$2" | grep -o 'https://[^)]*\.ttf' | head -1)
  curl -sS -o "$3.ttf" "$url"
}
for w in 400 500 700 800; do
  get Alegreya $w Alegreya$w
  get Alegreya+Sans $w AlegreyaSans$w
  get Barlow $w Barlow$w
  get Barlow+Condensed $w BarlowC$w
  get Manrope $w Manrope$w
  get Bricolage+Grotesque $w Brico$w
done
app=../../..
unzip -oq "$app/assets/worlds/aegis-en/aegis-act1-en.zip" -d tmp
m=tmp/aegis-act1-en/media
cp $m/Aegis-Banner.webp .
for n in Elymsyr-Panorama Votumar-Panorama Lucid-Triton-Panorama Gelgit-Gecesi \
  Kaptan-Caelynn Merla-Tealeaf Alton-Leagallow Halim Milo-Goodbarrel; do
  cp "$m/Artwork/$n.webp" .
done
rm -rf tmp
cp $app/assets/app_icon_transparent.png logo.png
# The SRD pack's Aboleth picture.
cp $app/assets/art/srd/fe103f1c-e583-5cfe-a38c-68f3ad47f9e7.webp aboleth.webp
