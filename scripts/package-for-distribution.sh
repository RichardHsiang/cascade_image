#!/bin/bash
set -e

# Package cascade_image.app with full embedded resources for distribution
# This script runs OUTSIDE Xcode sandbox, so it can resolve symlinks

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
APP_BUNDLE="$PROJECT_ROOT/build/Release/cascade_image.app"

echo "=== Package cascade_image for Distribution ==="
echo "Project root: $PROJECT_ROOT"

# Step 1: Build the app (Release configuration)
if [ ! -d "$APP_BUNDLE" ]; then
    echo ""
    echo "=== Building Release version ==="
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
    xcodebuild -project "$PROJECT_ROOT/cascade_image.xcodeproj" \
        -scheme cascade_image \
        -configuration Release \
        build 2>&1 | tail -5
fi

# Fallback to Debug build if Release doesn't exist
if [ ! -d "$APP_BUNDLE" ]; then
    APP_BUNDLE="$PROJECT_ROOT/build/Debug/cascade_image.app"
fi
if [ ! -d "$APP_BUNDLE" ]; then
    # Try Xcode's DerivedData path (exclude Index.noindex which may have empty shells)
    APP_BUNDLE=$(find ~/Library/Developer/Xcode/DerivedData \
        -name "cascade_image.app" -path "*/Build/Products/*" \
        -not -path "*/Index.noindex/*" 2>/dev/null | head -1)
fi

# Validate: must be a real app with executable
if [ ! -d "$APP_BUNDLE" ]; then
    echo "ERROR: Cannot find valid cascade_image.app bundle"
    exit 1
fi

if [ ! -f "$APP_BUNDLE/Contents/MacOS/cascade_image" ]; then
    echo "ERROR: Found app at $APP_BUNDLE but it has no executable (empty shell?)"
    exit 1
fi

if [ ! -d "$APP_BUNDLE" ]; then
    echo "ERROR: Build failed, app bundle not found at $APP_BUNDLE"
    exit 1
fi

echo "App bundle: $APP_BUNDLE"

# Step 2: Copy EmbeddedResources to Bundle (outside sandbox)
EMBEDDED_SRC="$PROJECT_ROOT/EmbeddedResources"
EMBEDDED_DST="$APP_BUNDLE/Contents/Resources/EmbeddedResources"

if [ ! -d "$EMBEDDED_SRC" ]; then
    echo "ERROR: EmbeddedResources not found at $EMBEDDED_SRC"
    echo "Run setup-embedded-resources.sh first"
    exit 1
fi

echo ""
echo "=== Copying Embedded Resources to Bundle ==="
rm -rf "$EMBEDDED_DST"
mkdir -p "$EMBEDDED_DST"

# Copy ComfyUI (~35MB)
echo "Copying ComfyUI..."
cp -R "$EMBEDDED_SRC/ComfyUI" "$EMBEDDED_DST/ComfyUI"
echo "  ComfyUI: $(du -sh "$EMBEDDED_DST/ComfyUI" | cut -f1)"

# Copy Python with symlink resolution (~625MB)
echo "Copying Python (resolving symlinks)..."
cp -RL "$EMBEDDED_SRC/Python" "$EMBEDDED_DST/Python"
echo "  Python: $(du -sh "$EMBEDDED_DST/Python" | cut -f1)"

# Copy requirements.txt if exists
if [ -f "$EMBEDDED_SRC/requirements.txt" ]; then
    cp "$EMBEDDED_SRC/requirements.txt" "$EMBEDDED_DST/"
fi

# Step 3: Verify python3 is a real file (not symlink)
PYTHON_BIN="$EMBEDDED_DST/Python/bin/python3"
if [ -L "$PYTHON_BIN" ]; then
    echo "WARNING: python3 is still a symlink, resolving..."
    REAL_PYTHON=$(readlink -f "$PYTHON_BIN")
    rm "$PYTHON_BIN"
    cp "$REAL_PYTHON" "$PYTHON_BIN"
    chmod +x "$PYTHON_BIN"
fi

# Step 4: Fix python3 rpath for standalone operation
echo "Fixing python3 rpaths for standalone deployment..."
if [ -f "$PYTHON_BIN" ]; then
    # Get all dylib dependencies
    DYLIBS=$(otool-L "$PYTHON_BIN" 2>/dev/null | grep -o "@rpath/[^ ]*" || true)
    
    for dylib in $DYLIBS; do
        LIBNAME=$(basename "$dylib")
        # Find the actual lib in our embedded Python
        FOUND=$(find "$EMBEDDED_DST/Python" -name "$LIBNAME" -type f 2>/dev/null | head -1)
        if [ -n "$FOUND" ]; then
            echo "  Repathing: $dylib → $FOUND"
            install_name_tool -change "$dylib" "$FOUND" "$PYTHON_BIN" 2>/dev/null || true
        fi
    done
    
    # Also set @executable_path rpath so Python can find its libs
    install_name_tool -add_rpath "$EMBEDDED_DST/Python/lib" "$PYTHON_BIN" 2>/dev/null || true
    install_name_tool -add_rpath "$EMBEDDED_DST/Python/lib/python3.12/lib-dynload" "$PYTHON_BIN" 2>/dev/null || true
    
    echo "  Done fixing rpaths"
fi

# Step 5: Final stats
echo ""
echo "=== Packaging Complete ==="
TOTAL_SIZE=$(du -sh "$APP_BUNDLE" | cut -f1)
echo "Final app size: $TOTAL_SIZE"
echo ""
echo "Contents:"
du -sh "$APP_BUNDLE/Contents/"*/ 2>/dev/null || true

# Step 5: Create ZIP for distribution
ZIP_FILE="$PROJECT_ROOT/cascade_image-$(date +%Y%m%d).zip"
echo ""
echo "Creating distribution archive..."
ditto -c -k --keepParent "$APP_BUNDLE" "$ZIP_FILE"
echo "Archive: $ZIP_FILE ($(du -sh "$ZIP_FILE" | cut -f1))"

echo ""
echo "Done! Share $ZIP_FILE for distribution."
