#!/bin/bash
set -e

# Setup script for embedded ComfyUI resources
# This script downloads and installs Python runtime, ComfyUI core, and dependencies
# into the app bundle's Resources directory

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
RESOURCES_DIR="$PROJECT_ROOT/EmbeddedResources"

# Configuration
PYTHON_VERSION="3.10.20"
PYTHON_BUILD_URL="https://github.com/astral-sh/python-build-standalone/releases/download/20260414/cpython-3.10.20%2B20260414-aarch64-apple-darwin-install_only.tar.gz"
COMFYUI_REPO="https://github.com/comfyanonymous/ComfyUI.git"
COMFYUI_VERSION="v0.2.2"

echo "=== Setting up embedded resources for cascade_image ==="
echo "Project root: $PROJECT_ROOT"
echo "Resources dir: $RESOURCES_DIR"

# Create Resources directory
mkdir -p "$RESOURCES_DIR"

# MARK: - Python Runtime Setup

echo ""
echo "=== Setting up Python runtime ==="

PYTHON_DIR="$RESOURCES_DIR/Python"
PYTHON_BIN="$PYTHON_DIR/bin/python3"

# Check if system Python is available
SYSTEM_PYTHON=$(which python3 2>/dev/null || echo "")

if [ -f "$PYTHON_BIN" ]; then
    echo "Python runtime already exists, skipping download"
    "$PYTHON_BIN" --version
elif [ -n "$SYSTEM_PYTHON" ] && [ -f "$SYSTEM_PYTHON" ]; then
    echo "Using system Python: $SYSTEM_PYTHON"
    # Create a symlink to system Python
    mkdir -p "$PYTHON_DIR/bin"
    ln -sf "$SYSTEM_PYTHON" "$PYTHON_BIN"
    
    # Create site-packages directory
    PYTHON_VERSION_STR=$($PYTHON_BIN --version 2>&1 | awk '{print $2}')
    PYTHON_SHORT_VERSION=$(echo "$PYTHON_VERSION_STR" | cut -d. -f1,2)
    SITE_PACKAGES="$PYTHON_DIR/lib/python${PYTHON_SHORT_VERSION}/site-packages"
    mkdir -p "$SITE_PACKAGES"
    
    echo "Python linked: $("$PYTHON_BIN" --version)"
else
    echo "Downloading Python ${PYTHON_VERSION}..."
    TEMP_DIR=$(mktemp -d)
    cd "$TEMP_DIR"
    
    curl -L --max-time 300 -o python.tar.gz "$PYTHON_BUILD_URL"
    tar -xzf python.tar.gz
    
    # Move python to Resources
    mv python "$PYTHON_DIR"
    
    # Cleanup
    cd "$PROJECT_ROOT"
    rm -rf "$TEMP_DIR"
    
    echo "Python installed: $("$PYTHON_BIN" --version)"
fi

# MARK: - ComfyUI Core Setup

echo ""
echo "=== Setting up ComfyUI core ==="

COMFYUI_DIR="$RESOURCES_DIR/ComfyUI"

if [ -d "$COMFYUI_DIR/.git" ]; then
    echo "ComfyUI already exists, updating..."
    cd "$COMFYUI_DIR"
    git fetch origin
    git checkout "$COMFYUI_VERSION"
    git pull origin "$COMFYUI_VERSION"
else
    echo "Cloning ComfyUI ${COMFYUI_VERSION}..."
    git clone --branch "$COMFYUI_VERSION" --depth 1 "$COMFYUI_REPO" "$COMFYUI_DIR"
fi

cd "$PROJECT_ROOT"

# MARK: - Python Dependencies Setup

echo ""
echo "=== Setting up Python dependencies ==="

# Determine site-packages path dynamically
PYTHON_VERSION_STR=$($PYTHON_BIN --version 2>&1 | awk '{print $2}')
PYTHON_SHORT_VERSION=$(echo "$PYTHON_VERSION_STR" | cut -d. -f1,2)
SITE_PACKAGES="$PYTHON_DIR/lib/python${PYTHON_SHORT_VERSION}/site-packages"

# Create requirements file
REQUIREMENTS_FILE="$RESOURCES_DIR/requirements.txt"
cat > "$REQUIREMENTS_FILE" << 'EOF'
torch>=2.2.0
torchvision>=0.17.0
transformers>=4.35.0
safetensors>=0.4.0
pillow>=10.1.0
aiohttp>=3.9.0
websockets>=12.0
numpy>=1.24.0
scipy>=1.11.0
accelerate>=0.24.0
diffusers>=0.24.0
EOF

echo "Installing Python dependencies..."
"$PYTHON_BIN" -m pip install --timeout 300 --retries 5 -i https://mirrors.aliyun.com/pypi/simple/ --trusted-host mirrors.aliyun.com --target "$SITE_PACKAGES" -r "$REQUIREMENTS_FILE" || \
"$PYTHON_BIN" -m pip install --timeout 300 --retries 5 --target "$SITE_PACKAGES" -r "$REQUIREMENTS_FILE"

# MARK: - Custom Nodes Setup

echo ""
echo "=== Setting up custom nodes ==="

CUSTOM_NODES_DIR="$COMFYUI_DIR/custom_nodes"
mkdir -p "$CUSTOM_NODES_DIR"

# Install ComfyUI-GGUF
if [ ! -d "$CUSTOM_NODES_DIR/ComfyUI-GGUF" ]; then
    echo "Installing ComfyUI-GGUF..."
    git clone --depth 1 https://github.com/city96/ComfyUI-GGUF.git "$CUSTOM_NODES_DIR/ComfyUI-GGUF"
fi

# Install ComfyUI-SUPIR
if [ ! -d "$CUSTOM_NODES_DIR/ComfyUI-SUPIR" ]; then
    echo "Installing ComfyUI-SUPIR..."
    git clone --depth 1 https://github.com/kijai/ComfyUI-SUPIR.git "$CUSTOM_NODES_DIR/ComfyUI-SUPIR"
fi

# Install comfyui-ollama
if [ ! -d "$CUSTOM_NODES_DIR/comfyui-ollama" ]; then
    echo "Installing comfyui-ollama..."
    git clone --depth 1 https://github.com/AIGCLUB/comfyui-ollama.git "$CUSTOM_NODES_DIR/comfyui-ollama" 2>/dev/null || \
    git clone --depth 1 https://github.com/boltzai/comfyui-ollama.git "$CUSTOM_NODES_DIR/comfyui-ollama" 2>/dev/null || \
    echo "Warning: comfyui-ollama not available, skipping"
fi

# MARK: - Cleanup

echo ""
echo "=== Cleaning up ==="

# Remove unnecessary files to reduce size
find "$PYTHON_DIR" -name "*.pyc" -delete
find "$PYTHON_DIR" -name "__pycache__" -type d -exec rm -rf {} + 2>/dev/null || true
find "$COMFYUI_DIR" -name "*.pyc" -delete
find "$COMFYUI_DIR" -name "__pycache__" -type d -exec rm -rf {} + 2>/dev/null || true

# Remove test files and documentation
# Remove test files and documentation (only if embedded Python)
# Remove test files and documentation (only if embedded Python)
 if [ ! -L "$PYTHON_BIN" ]; then
     rm -rf "$PYTHON_DIR/lib/python${PYTHON_SHORT_VERSION}/test" 2>/dev/null || true
     rm -rf "$PYTHON_DIR/lib/python${PYTHON_SHORT_VERSION}/idlelib" 2>/dev/null || true
     rm -rf "$PYTHON_DIR/lib/python${PYTHON_SHORT_VERSION}/turtledemo" 2>/dev/null || true
     rm -rf "$PYTHON_DIR/share" 2>/dev/null || true
 fi

# MARK: - Verification

echo ""
echo "=== Verifying installation ==="

# Check Python
if [ -f "$PYTHON_BIN" ]; then
    echo "✓ Python runtime: $("$PYTHON_BIN" --version)"
else
    echo "✗ Python runtime not found"
    exit 1
fi

# Check ComfyUI
if [ -f "$COMFYUI_DIR/main.py" ]; then
    echo "✓ ComfyUI core: $COMFYUI_VERSION"
else
    echo "✗ ComfyUI core not found"
    exit 1
fi

# Check dependencies
for package in torch torchvision transformers; do
    if [ -d "$SITE_PACKAGES/$package" ]; then
        echo "✓ $package installed"
    else
        echo "✗ $package not found"
    fi
done

# Check custom nodes
for node in ComfyUI-GGUF ComfyUI-SUPIR comfyui-ollama; do
    if [ -d "$CUSTOM_NODES_DIR/$node" ]; then
        echo "✓ $node installed"
    else
        echo "✗ $node not found"
    fi
done

# Calculate total size
TOTAL_SIZE=$(du -sh "$RESOURCES_DIR" | cut -f1)
echo ""
echo "=== Setup complete ==="
echo "Total size: $TOTAL_SIZE"

# Write project root path to config for runtime discovery
# Use Resources directory which IS copied to Bundle
mkdir -p "$PROJECT_ROOT/cascade_image/Resources"
echo "$PROJECT_ROOT" > "$PROJECT_ROOT/cascade_image/Resources/.project_root"
echo ""
echo "Embedded resources are ready for bundling."
