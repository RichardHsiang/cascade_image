#!/bin/bash

# 快速测试脚本 - 验证基本功能

echo "🔍 快速测试 ComfyUI 服务器"
echo ""

# 1. 检查路径
echo "1️⃣ 检查路径..."
if [ -d "cascade_image/EmbeddedResources/ComfyUI" ]; then
    echo "   ✓ ComfyUI 存在"
else
    echo "   ✗ ComfyUI 不存在"
    exit 1
fi

# 2. 检查 Python
echo "2️⃣ 检查 Python..."
if [ -f ".venv/bin/python3" ]; then
    PYTHON=".venv/bin/python3"
    echo "   ✓ 使用虚拟环境 Python"
elif [ -f "cascade_image/EmbeddedResources/Python/bin/python3" ]; then
    PYTHON="cascade_image/EmbeddedResources/Python/bin/python3"
    echo "   ✓ 使用嵌入式 Python"
else
    echo "   ✗ 未找到 Python"
    exit 1
fi

VERSION=$($PYTHON --version 2>&1)
echo "   $VERSION"

# 3. 检查依赖
echo "3️⃣ 检查关键依赖..."
if $PYTHON -c "import torch" 2>/dev/null; then
    echo "   ✓ PyTorch"
else
    echo "   ✗ PyTorch 缺失"
    exit 1
fi

if $PYTHON -c "import aiohttp" 2>/dev/null; then
    echo "   ✓ aiohttp"
else
    echo "   ✗ aiohttp 缺失"
    exit 1
fi

# 4. 检查端口
echo "4️⃣ 检查端口 8188..."
if lsof -i :8188 > /dev/null 2>&1; then
    echo "   ⚠ 端口已占用"
    lsof -i :8188
else
    echo "   ✓ 端口可用"
fi

# 5. 检查模型目录
echo "5️⃣ 检查模型目录..."
MODEL_DIR="$HOME/Library/Application Support/cascade_image/models"
if [ -d "$MODEL_DIR" ]; then
    MODEL_COUNT=$(find "$MODEL_DIR" -name "*.safetensors" -o -name "*.gguf" 2>/dev/null | wc -l)
    echo "   ✓ 找到 $MODEL_COUNT 个模型文件"
else
    echo "   ⚠ 模型目录不存在"
fi

echo ""
echo "✅ 基本检查完成"
echo ""
echo "要运行完整测试，请执行："
echo "  ./cascade_image/scripts/test-server-standalone.sh"
