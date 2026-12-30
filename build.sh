#!/bin/sh
set -e

GODOT="${GODOT:-.tools/bin/godot}"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"

cd "$PROJECT_DIR"
mkdir -p build

"$GODOT" --headless --export-release "macOS" "build/Pitch Please.zip"
"$GODOT" --headless --export-release "Windows Desktop" "build/Pitch Please.exe"

cd build
rm -f "Pitch Please Windows.zip"
zip -q "Pitch Please Windows.zip" \
    "Pitch Please.exe" \
    libgodotsteam.windows.template_release.x86_64.dll \
    steam_api64.dll
cd ..

echo "Builds created in:"
echo "  $PROJECT_DIR/build/Pitch Please.zip"
echo "  $PROJECT_DIR/build/Pitch Please Windows.zip"
