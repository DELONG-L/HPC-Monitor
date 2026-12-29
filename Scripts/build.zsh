#!/bin/zsh
set -eu
cd "${0:a:h:h}"
app=".build/HPC Monitor.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
/usr/bin/plutil -lint Resources/Info.plist
/usr/bin/python3 -I -B Resources/collect.py --check-profile
cp Resources/Info.plist "$app/Contents/"
cp Resources/{AppIcon.icns,collect.py,group.json} "$app/Contents/Resources/"
swiftc -swift-version 5 -target arm64-apple-macos14 -O Sources/*.swift -o "$app/Contents/MacOS/HPCMonitor"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict --verbose "$app"
