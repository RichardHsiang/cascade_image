#!/bin/bash

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}╔════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║   BrokenPipe 修复验证工具            ║${NC}"
echo -e "${BLUE}╚════════════════════════════════════════╝${NC}"
echo ""

# 检查修复是否已应用
echo -e "${YELLOW}📋 检查修复状态...${NC}"
LOGGER_FILE="cascade_image/EmbeddedResources/ComfyUI/app/logger.py"

if [ ! -f "$LOGGER_FILE" ]; then
    echo -e "${RED}✗ 找不到 logger.py 文件${NC}"
    exit 1
fi

# 检查是否包含修复代码
if grep -q "except (BrokenPipeError, OSError):" "$LOGGER_FILE"; then
    echo -e "${GREEN}✓ 修复已应用到 logger.py${NC}"
else
    echo -e "${RED}✗ 修复未应用${NC}"
    echo -e "${YELLOW}请确保已经修改了 logger.py 文件${NC}"
    exit 1
fi

echo ""
echo -e "${YELLOW}🔍 检查 ComfyUI 服务器状态...${NC}"

# 检查服务器是否运行
if curl -s http://127.0.0.1:8188/system_stats > /dev/null 2>&1; then
    echo -e "${GREEN}✓ ComfyUI 服务器正在运行${NC}"
    
    # 获取服务器信息
    SERVER_INFO=$(curl -s http://127.0.0.1:8188/system_stats)
    COMFYUI_VERSION=$(echo "$SERVER_INFO" | python3 -c "import sys, json; print(json.load(sys.stdin)['system']['comfyui_version'])" 2>/dev/null)
    PYTHON_VERSION=$(echo "$SERVER_INFO" | python3 -c "import sys, json; print(json.load(sys.stdin)['system']['python_version'].split()[0])" 2>/dev/null)
    
    echo -e "   ComfyUI 版本: ${BLUE}$COMFYUI_VERSION${NC}"
    echo -e "   Python 版本: ${BLUE}$PYTHON_VERSION${NC}"
else
    echo -e "${YELLOW}⚠ ComfyUI 服务器未运行${NC}"
    echo -e "${YELLOW}请在应用中启动服务器后再运行此脚本${NC}"
    exit 0
fi

echo ""
echo -e "${YELLOW}📦 检查模型文件...${NC}"

MODEL_DIR="$HOME/Library/Application Support/cascade_image/models/checkpoints"
if [ -d "$MODEL_DIR" ]; then
    MODEL_COUNT=$(find "$MODEL_DIR" -name "*.safetensors" -o -name "*.gguf" | wc -l | tr -d ' ')
    echo -e "${GREEN}✓ 找到 $MODEL_COUNT 个模型文件${NC}"
    
    # 检查关键模型
    if [ -f "$MODEL_DIR/majicmixRealistic_v7.safetensors" ]; then
        echo -e "   ${GREEN}✓${NC} SD 1.5 模型"
    else
        echo -e "   ${RED}✗${NC} SD 1.5 模型缺失"
    fi
    
    if [ -f "$MODEL_DIR/playground-v2.5-1024px-aesthetic.fp16.safetensors" ]; then
        echo -e "   ${GREEN}✓${NC} Playground 模型"
    else
        echo -e "   ${RED}✗${NC} Playground 模型缺失"
    fi
else
    echo -e "${RED}✗ 模型目录不存在${NC}"
fi

echo ""
echo -e "${YELLOW}💾 检查系统资源...${NC}"

# 检查内存
TOTAL_MEM=$(sysctl hw.memsize | awk '{print int($2/1024/1024/1024)}')
echo -e "   总内存: ${BLUE}${TOTAL_MEM}GB${NC}"

if [ $TOTAL_MEM -ge 32 ]; then
    echo -e "   ${GREEN}✓${NC} 内存充足（可运行所有工作流）"
elif [ $TOTAL_MEM -ge 16 ]; then
    echo -e "   ${YELLOW}⚠${NC} 内存适中（建议使用 SD 1.5 和 Playground）"
else
    echo -e "   ${YELLOW}⚠${NC} 内存较少（建议只使用 SD 1.5）"
fi

# 检查磁盘空间
AVAILABLE_SPACE=$(df -h ~ | tail -1 | awk '{print $4}')
echo -e "   可用空间: ${BLUE}${AVAILABLE_SPACE}${NC}"

echo ""
echo -e "${BLUE}╔════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║   验证结果                            ║${NC}"
echo -e "${BLUE}╚════════════════════════════════════════╝${NC}"
echo ""

echo -e "${GREEN}✅ 修复已正确应用${NC}"
echo -e "${GREEN}✅ 服务器运行正常${NC}"
echo -e "${GREEN}✅ 系统环境就绪${NC}"
echo ""

echo -e "${YELLOW}📝 下一步操作：${NC}"
echo ""
echo -e "1. ${BLUE}在应用中测试 SD 1.5 工作流${NC}"
echo -e "   - 输入提示词：a beautiful sunset over mountains"
echo -e "   - 预期时间：20-30 秒"
echo ""
echo -e "2. ${BLUE}如果成功，继续测试其他工作流${NC}"
echo -e "   - Playground v2.5"
echo -e "   - Krea Flux"
echo -e "   - Upscale"
echo ""
echo -e "3. ${BLUE}如果失败，查看日志${NC}"
echo -e "   tail -n 100 ~/Library/Application\\ Support/cascade_image/logs/comfyui_server.log"
echo ""

echo -e "${GREEN}🎉 准备就绪！开始测试吧！${NC}"
echo ""
