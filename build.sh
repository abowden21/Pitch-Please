#!/bin/sh
set -e

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"

cd "$PROJECT_DIR"
if [ -z "${GODOT:-}" ]; then
    if [ -x .tools/bin/godot ]; then
        GODOT=.tools/bin/godot
    elif command -v godot >/dev/null 2>&1; then
        GODOT=godot
    else
        GODOT=/Applications/Godot.app/Contents/MacOS/Godot
    fi
fi
if ! command -v "$GODOT" >/dev/null 2>&1; then
    echo "Set GODOT to the Godot 4.8 executable and install its export templates." >&2
    exit 1
fi

mkdir -p build
# Populate the import cache and register GodotSteam on a fresh checkout.
"$GODOT" --headless --import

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
