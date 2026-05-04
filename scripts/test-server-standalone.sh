#!/bin/bash

# ComfyUI 服务器独立测试脚本
# 用于在虚拟环境下测试服务器是否能正常启动和运行

set -e  # 遇到错误立即退出

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 配置
COMFYUI_PATH="/Users/richardhsiang/ComfyUI/cascade_image/EmbeddedResources/ComfyUI"
PYTHON_PATH="/Users/richardhsiang/ComfyUI/cascade_image/EmbeddedResources/Python/bin/python3"
VENV_PATH="/Users/richardhsiang/ComfyUI/.venv"
PORT=8188
TEST_TIMEOUT=60

echo -e "${BLUE}=== ComfyUI 服务器独立测试 ===${NC}"
echo ""

# 1. 检查路径
echo -e "${BLUE}[1/8] 检查路径...${NC}"

if [ ! -d "$COMFYUI_PATH" ]; then
    echo -e "${RED}✗ ComfyUI 路径不存在: $COMFYUI_PATH${NC}"
    exit 1
fi
echo -e "${GREEN}✓ ComfyUI 路径存在${NC}"

if [ ! -f "$PYTHON_PATH" ]; then
    echo -e "${YELLOW}⚠ 嵌入式 Python 不存在，尝试使用虚拟环境${NC}"
    if [ -f "$VENV_PATH/bin/python3" ]; then
        PYTHON_PATH="$VENV_PATH/bin/python3"
        echo -e "${GREEN}✓ 使用虚拟环境 Python: $PYTHON_PATH${NC}"
    else
        echo -e "${RED}✗ 未找到可用的 Python${NC}"
        exit 1
    fi
else
    echo -e "${GREEN}✓ Python 路径存在${NC}"
fi

if [ ! -f "$COMFYUI_PATH/main.py" ]; then
    echo -e "${RED}✗ ComfyUI main.py 不存在${NC}"
    exit 1
fi
echo -e "${GREEN}✓ ComfyUI main.py 存在${NC}"

echo ""

# 2. 检查 Python 版本
echo -e "${BLUE}[2/8] 检查 Python 版本...${NC}"
PYTHON_VERSION=$($PYTHON_PATH --version 2>&1)
echo -e "${GREEN}✓ $PYTHON_VERSION${NC}"
echo ""

# 3. 检查 Python 依赖
echo -e "${BLUE}[3/8] 检查 Python 依赖...${NC}"

check_package() {
    local package=$1
    if $PYTHON_PATH -c "import $package" 2>/dev/null; then
        local version=$($PYTHON_PATH -c "import $package; print($package.__version__)" 2>/dev/null || echo "unknown")
        echo -e "${GREEN}✓ $package ($version)${NC}"
        return 0
    else
        echo -e "${RED}✗ $package 未安装${NC}"
        return 1
    fi
}

MISSING_PACKAGES=0

check_package "torch" || ((MISSING_PACKAGES++))
check_package "torchvision" || ((MISSING_PACKAGES++))
check_package "PIL" || ((MISSING_PACKAGES++))
check_package "aiohttp" || ((MISSING_PACKAGES++))

if [ $MISSING_PACKAGES -gt 0 ]; then
    echo -e "${RED}✗ 缺少 $MISSING_PACKAGES 个关键依赖${NC}"
    echo -e "${YELLOW}建议：重新安装应用或手动安装依赖${NC}"
    exit 1
fi

echo ""

# 4. 检查端口占用
echo -e "${BLUE}[4/8] 检查端口占用...${NC}"
if lsof -i :$PORT > /dev/null 2>&1; then
    echo -e "${YELLOW}⚠ 端口 $PORT 已被占用${NC}"
    echo "占用进程："
    lsof -i :$PORT
    echo ""
    read -p "是否杀死占用进程？(y/n) " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        PID=$(lsof -ti :$PORT)
        kill -9 $PID 2>/dev/null || true
        sleep 2
        echo -e "${GREEN}✓ 已清理端口${NC}"
    else
        echo -e "${YELLOW}⚠ 跳过端口清理，可能导致启动失败${NC}"
    fi
else
    echo -e "${GREEN}✓ 端口 $PORT 可用${NC}"
fi

echo ""

# 5. 创建测试目录
echo -e "${BLUE}[5/8] 准备测试环境...${NC}"

TEST_DIR="$HOME/Library/Application Support/cascade_image"
mkdir -p "$TEST_DIR/logs"
mkdir -p "$TEST_DIR/output"
mkdir -p "$TEST_DIR/input"
mkdir -p "$TEST_DIR/temp"

echo -e "${GREEN}✓ 测试目录已创建${NC}"
echo ""

# 6. 启动服务器
echo -e "${BLUE}[6/8] 启动 ComfyUI 服务器...${NC}"

LOG_FILE="$TEST_DIR/logs/test_server.log"
> "$LOG_FILE"  # 清空日志文件

# 设置环境变量
export PYTHONPATH="$COMFYUI_PATH"
if [ -d "$VENV_PATH" ]; then
    export PATH="$VENV_PATH/bin:$PATH"
fi

# 启动服务器（后台运行）
cd "$COMFYUI_PATH"
$PYTHON_PATH main.py \
    --port $PORT \
    --listen 127.0.0.1 \
    --output-directory "$TEST_DIR/output" \
    --input-directory "$TEST_DIR/input" \
    --temp-directory "$TEST_DIR/temp" \
    > "$LOG_FILE" 2>&1 &

SERVER_PID=$!
echo -e "${GREEN}✓ 服务器已启动 (PID: $SERVER_PID)${NC}"
echo "日志文件: $LOG_FILE"
echo ""

# 7. 等待服务器就绪
echo -e "${BLUE}[7/8] 等待服务器就绪...${NC}"

WAIT_TIME=0
SERVER_READY=false

while [ $WAIT_TIME -lt $TEST_TIMEOUT ]; do
    # 检查进程是否还在运行
    if ! kill -0 $SERVER_PID 2>/dev/null; then
        echo -e "${RED}✗ 服务器进程已退出${NC}"
        echo ""
        echo "最后 50 行日志："
        tail -n 50 "$LOG_FILE"
        exit 1
    fi
    
    # 检查服务器是否响应
    if curl -s --connect-timeout 2 http://127.0.0.1:$PORT/system_stats > /dev/null 2>&1; then
        SERVER_READY=true
        break
    fi
    
    echo -n "."
    sleep 2
    ((WAIT_TIME+=2))
done

echo ""

if [ "$SERVER_READY" = false ]; then
    echo -e "${RED}✗ 服务器启动超时${NC}"
    echo ""
    echo "最后 50 行日志："
    tail -n 50 "$LOG_FILE"
    kill -9 $SERVER_PID 2>/dev/null || true
    exit 1
fi

echo -e "${GREEN}✓ 服务器就绪 (耗时: ${WAIT_TIME}秒)${NC}"
echo ""

# 8. 测试服务器功能
echo -e "${BLUE}[8/8] 测试服务器功能...${NC}"

test_endpoint() {
    local endpoint=$1
    local description=$2
    
    echo -n "  测试 $description ... "
    
    if curl -s --connect-timeout 5 "http://127.0.0.1:$PORT$endpoint" > /dev/null 2>&1; then
        echo -e "${GREEN}✓${NC}"
        return 0
    else
        echo -e "${RED}✗${NC}"
        return 1
    fi
}

FAILED_TESTS=0

test_endpoint "/system_stats" "系统状态" || ((FAILED_TESTS++))
test_endpoint "/object_info" "节点信息" || ((FAILED_TESTS++))
test_endpoint "/models/checkpoints" "Checkpoint 模型" || ((FAILED_TESTS++))
test_endpoint "/models/vae" "VAE 模型" || ((FAILED_TESTS++))

echo ""

# 获取系统状态详情
echo -e "${BLUE}服务器状态详情：${NC}"
STATS=$(curl -s http://127.0.0.1:$PORT/system_stats 2>/dev/null)
if [ -n "$STATS" ]; then
    echo "$STATS" | python3 -m json.tool 2>/dev/null || echo "$STATS"
else
    echo -e "${YELLOW}⚠ 无法获取状态详情${NC}"
fi

echo ""

# 9. 总结
echo -e "${BLUE}=== 测试总结 ===${NC}"
echo ""

if [ $FAILED_TESTS -eq 0 ]; then
    echo -e "${GREEN}✅ 所有测试通过！${NC}"
    echo ""
    echo "服务器信息："
    echo "  - PID: $SERVER_PID"
    echo "  - 端口: $PORT"
    echo "  - 地址: http://127.0.0.1:$PORT"
    echo "  - 日志: $LOG_FILE"
    echo ""
    echo "服务器将继续运行，您可以："
    echo "  1. 在浏览器中访问: http://127.0.0.1:$PORT"
    echo "  2. 查看实时日志: tail -f $LOG_FILE"
    echo "  3. 停止服务器: kill $SERVER_PID"
    echo ""
    
    # 询问是否保持运行
    read -p "是否保持服务器运行？(y/n) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "停止服务器..."
        kill $SERVER_PID 2>/dev/null || true
        sleep 2
        echo -e "${GREEN}✓ 服务器已停止${NC}"
    else
        echo -e "${GREEN}服务器继续运行中...${NC}"
        echo "要停止服务器，请运行: kill $SERVER_PID"
    fi
else
    echo -e "${RED}✗ 有 $FAILED_TESTS 个测试失败${NC}"
    echo ""
    echo "查看日志以获取更多信息："
    echo "  tail -f $LOG_FILE"
    echo ""
    echo "停止服务器..."
    kill $SERVER_PID 2>/dev/null || true
    exit 1
fi

echo ""
echo -e "${BLUE}测试完成！${NC}"
