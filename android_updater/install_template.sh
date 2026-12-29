#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT/game/android/build"

mkdir -p "$BUILD_DIR/src/main/java/com/stefanensko/fondo"
cp "$ROOT/android_updater/src/com/stefanensko/fondo/"*.java "$BUILD_DIR/src/main/java/com/stefanensko/fondo/"

MANIFEST="$BUILD_DIR/src/main/AndroidManifest.xml"
python3 - "$MANIFEST" <<'PY'
import sys
path = sys.argv[1]
s = open(path, "r", encoding="utf-8").read()

perm_block = """    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES" />
    <uses-permission android:name="android.permission.VIBRATE" />
"""
if "REQUEST_INSTALL_PACKAGES" not in s:
    s = s.replace("<supports-screens", perm_block + "\n    <supports-screens", 1)

provider_block = """        <provider
            android:name="com.stefanensko.fondo.ApkProvider"
            android:authorities="${applicationId}.apkprovider"
            android:exported="false"
            android:grantUriPermissions="true" />
"""
if "com.stefanensko.fondo.ApkProvider" not in s:
    s = s.replace("</application>", provider_block + "\n    </application>", 1)

open(path, "w", encoding="utf-8").write(s)
PY

PROGUARD="$BUILD_DIR/proguard-rules.pro"
if ! grep -q "com.stefanensko.fondo" "$PROGUARD" 2>/dev/null; then
    printf "\n-keep class com.stefanensko.fondo.** { *; }\n" >> "$PROGUARD"
fi
echo "Installed FONDO Android updater into $BUILD_DIR"
