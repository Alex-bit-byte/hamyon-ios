#!/bin/sh
# Puts captions on the pictures from StoreShots: sh docs/store/make.sh <folder with the pictures> iphone|ipad
set -e
here=$(cd "$(dirname "$0")" && pwd); font="$here/../../Hamyon/Fonts/manrope.ttf"
shots=$(cd "$1" && pwd); out="$here/$2"; tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
case "$2" in
  iphone) w=1320; h=2868; shot=1090; top=400; text=100; round=150; frame=16;;
  ipad) w=2064; h=2752; shot=1760; top=320; text=112; round=64; frame=18;;
  *) echo "iphone or ipad"; exit 1;;
esac
mkdir -p "$out"; rm -f "$out"/*.jpg
picture() { # number, picture, caption, colours of the backdrop
  [ -f "$shots/$2.png" ] || { echo "no picture: $2"; return 0; }
  cat > "$tmp/$1.html" <<HTML
<!doctype html><meta charset="utf-8"><style>
@font-face { font-family: Manrope; src: url("file://$font"); font-weight: 200 800; }
body { margin: 0; width: ${w}px; height: ${h}px; overflow: hidden; background: linear-gradient(160deg, $4); font-family: Manrope; }
h1 { margin: 0; height: ${top}px; display: flex; align-items: center; justify-content: center; text-align: center; color: #fff;
     font-size: ${text}px; line-height: 1.15; font-weight: 700; padding: 0 70px; box-sizing: border-box; text-wrap: balance; }
img { display: block; margin: 0 auto; width: ${shot}px; border-radius: ${round}px; border: ${frame}px solid #0b1512; box-shadow: 0 40px 90px rgba(0, 0, 0, .35); }
</style><h1>$3</h1><img src="file://$shots/$2.png">
HTML
  "$chrome" --headless=new --user-data-dir="$tmp/$1" --allow-file-access-from-files --hide-scrollbars --force-device-scale-factor=1 \
    --window-size=$w,$h --screenshot="$tmp/$1.png" "file://$tmp/$1.html" 2>/dev/null
  # JPEG: Apple does not take pictures with transparency.
  sips -s format jpeg -s formatOptions 90 "$tmp/$1.png" --out "$out/$1-$2.jpg" >/dev/null
}
teal="#0a5a52, #1fa396"; night="#0d1a1c, #17443f"
picture 1 home "Все деньги на одном экране" "$teal"
picture 2 record "Сумма, категория, готово" "$teal"
picture 3 statistics "Видно, куда уходят деньги" "$teal"
picture 4 budget "Сколько осталось до конца месяца" "$teal"
picture 5 loan "Кредит с графиком и переплатой" "$teal"
picture 6 dark "Светлая и тёмная темы" "$night"
sips -g pixelWidth -g pixelHeight -g hasAlpha "$out"/*.jpg | grep -c "pixelWidth: $w" 
