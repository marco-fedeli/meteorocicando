#!/bin/zsh
# Compila MeteoRocicando.app (servono macOS 13+ e i Command Line Tools: xcode-select --install)
set -e
cd "$(dirname "$0")"
APP=MeteoRocicando.app
rm -rf "$APP" build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build

# Universale (Apple Silicon e Intel), da macOS 13 in su
for a in arm64 x86_64; do swiftc -O -target $a-apple-macos13.0 main.swift -o build/bin-$a; done
lipo -create build/bin-arm64 build/bin-x86_64 -output "$APP/Contents/MacOS/MeteoRocicando"

# Icona (nuvola con sole su sfondo blu)
swiftc tools/make_icon.swift -o build/make_icon
build/make_icon build/base.png
mkdir build/I.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s build/base.png --out build/I.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) build/base.png --out build/I.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns build/I.iconset -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>MeteoRocicando</string>
<key>CFBundleExecutable</key><string>MeteoRocicando</string>
<key>CFBundleIdentifier</key><string>local.meteorocicando</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

codesign --force --sign - "$APP"
ditto -c -k --keepParent "$APP" build/MeteoRocicando.zip
echo "Fatto: $APP (pacchetto da distribuire: build/MeteoRocicando.zip)"
echo "Per l'avvio al login copiala in /Applications."
