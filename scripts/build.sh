#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SOURCES_DIR="$PROJECT_DIR/Sources"
RESOURCES_DIR="$PROJECT_DIR/Resources"
APP_BUNDLE="$PROJECT_DIR/quantum.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
APP_RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "1) Generando ícono pixel art AppIcon.icns..."
python3 "$PROJECT_DIR/scripts/generate_icon.py"

echo "2) Preparando bundle quantum.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$APP_RESOURCES_DIR"

echo "3) Compilando binario nativo arm64 (-O) con swiftc..."
SDK_PATH="$(xcrun --show-sdk-path)"
swiftc \
    -target arm64-apple-macosx13.0 \
    -sdk "$SDK_PATH" \
    -swift-version 5 \
    -O \
    -framework AppKit \
    -framework Foundation \
    "$SOURCES_DIR"/*.swift \
    -o "$MACOS_DIR/quantum"

echo "4) Copiando Info.plist, AppIcon.icns y recursos localizados..."
cp "$RESOURCES_DIR/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$RESOURCES_DIR/AppIcon.icns" "$APP_RESOURCES_DIR/AppIcon.icns"
cp -R "$RESOURCES_DIR/en.lproj" "$APP_RESOURCES_DIR/en.lproj"
cp -R "$RESOURCES_DIR/es.lproj" "$APP_RESOURCES_DIR/es.lproj"

echo "5) Limpiando atributos extendidos y firmando en modo ad-hoc..."
xattr -cr "$APP_BUNDLE" || true
codesign --force --deep --sign - "$APP_BUNDLE"

echo "6) Verificación:"
file "$MACOS_DIR/quantum"
codesign --verify --verbose "$APP_BUNDLE"
echo "Listo: $APP_BUNDLE"
