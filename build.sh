#!/bin/bash
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
out=.build/VoiceBubble.app/Contents
icons=.build/VoiceBubble.iconset
mkdir -p "$out/MacOS" "$out/Resources" "$icons"
swiftc -module-cache-path "$CLANG_MODULE_CACHE_PATH" App/Policy.swift Tests/main.swift -o .build/tests
.build/tests
swiftc -module-cache-path "$CLANG_MODULE_CACHE_PATH" -O App/*.swift -o "$out/MacOS/VoiceBubble"
for n in 16 32 128 256 512; do
  sips -z "$n" "$n" VoiceBubble.png --out "$icons/icon_${n}x$n.png" >/dev/null
  sips -z "$((2*n))" "$((2*n))" VoiceBubble.png --out "$icons/icon_${n}x${n}@2x.png" >/dev/null
done
swift -module-cache-path "$CLANG_MODULE_CACHE_PATH" Tools/Icon.swift "$icons" "$out/Resources/VoiceBubble.icns"
cp Info.plist "$out/"
# Use the same development identity for local updates so Accessibility can
# recognize the app across rebuilds. An explicit SIGN_IDENTITY overrides it.
if [ -z "${SIGN_IDENTITY:-}" ]; then
  identities=$(security find-identity -v -p codesigning | awk '/"Apple Development:/ {print $2}')
  if [ "$(echo "$identities" | grep -c .)" = 1 ]; then
    SIGN_IDENTITY="$identities"
  else
    echo "No unique Apple Development identity. Ad hoc updates may require reauthorization." >&2
    SIGN_IDENTITY=-
  fi
fi
codesign --force --sign "$SIGN_IDENTITY" .build/VoiceBubble.app
codesign --verify --strict .build/VoiceBubble.app
