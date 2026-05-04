#!/bin/bash

# 测试 ComfyUI 服务器的脚本

echo "=== ComfyUI 服务器测试 ==="
echo ""

# 配置
SERVER_URL="http://127.0.0.1:8188"
TIMEOUT=5

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 测试函数
test_endpoint() {
    local endpoint=$1
    local description=$2
    
    echo -n "测试 $description ... "
    
    response=$(curl -s -w "\n%{http_code}" --connect-timeout $TIMEOUT "$SERVER_URL$endpoint" 2>/dev/null)
    http_code=$(echo "$response" | tail -n1)
    
    if [ "$http_code" = "200" ]; then
        echo -e "${GREEN}✓ 成功${NC}"
        return 0
    else
        echo -e "${RED}✗ 失败 (HTTP $http_code)${NC}"
        return 1
    fi
}

# 1. 检查服务器是否运行
echo "1. 检查服务器状态"
if test_endpoint "/system_stats" "系统状态"; then
    echo -e "${GREEN}   服务器正在运行${NC}"
else
    echo -e "${RED}   服务器未运行或无法连接${NC}"
    echo ""
    echo "请确保："
    echo "  1. ComfyUI 服务器已启动"
    echo "  2. 服务器监听在 $SERVER_URL"
    echo "  3. 防火墙未阻止连接"
    exit 1
fi

echo ""

# 2. 检查可用的模型
echo "2. 检查可用模型"
test_endpoint "/models/checkpoints" "Checkpoint 模型"
test_endpoint "/models/vae" "VAE 模型"
test_endpoint "/models/loras" "LoRA 模型"
test_endpoint "/models/unet" "UNET 模型"
test_endpoint "/models/clip" "CLIP 模型"

echo ""

# 3. 检查节点信息
echo "3. 检查节点信息"
test_endpoint "/object_info" "节点定义"

echo ""

# 4. 获取详细信息
echo "4. 获取详细信息"

echo -n "获取 Checkpoint 模型列表 ... "
checkpoints=$(curl -s --connect-timeout $TIMEOUT "$SERVER_URL/models/checkpoints" 2>/dev/null)
if [ $? -eq 0 ]; then
    count=$(echo "$checkpoints" | jq '. | length' 2>/dev/null || echo "0")
    echo -e "${GREEN}找到 $count 个模型${NC}"
    if [ "$count" -gt 0 ]; then
        echo "$checkpoints" | jq -r '.[]' 2>/dev/null | head -5 | sed 's/^/   - /'
        if [ "$count" -gt 5 ]; then
            echo "   ... 还有 $((count - 5)) 个模型"
        fi
    fi
else
    echo -e "${RED}✗ 失败${NC}"
fi

echo ""

# 5. 测试简单的工作流提交
echo "5. 测试工作流提交"

# 检查测试工作流文件是否存在
TEST_WORKFLOW="../test_workflow.json"
if [ ! -f "$TEST_WORKFLOW" ]; then
    echo -e "${YELLOW}⚠ 测试工作流文件不存在，跳过此测试${NC}"
else
    echo -n "提交测试工作流 ... "
    
    # 读取工作流
    workflow=$(cat "$TEST_WORKFLOW" | jq -c '.workflow')
    
    # 构建请求
    request_body=$(jq -n \
        --argjson prompt "$workflow" \
        --arg client_id "test-script-$(date +%s)" \
        '{prompt: $prompt, client_id: $client_id}')
    
    # 提交工作流
    response=$(curl -s -w "\n%{http_code}" \
        -X POST \
        -H "Content-Type: application/json" \
        -d "$request_body" \
        --connect-timeout $TIMEOUT \
        "$SERVER_URL/prompt" 2>/dev/null)
    
    http_code=$(echo "$response" | tail -n1)
    body=$(echo "$response" | head -n-1)
    
    if [ "$http_code" = "200" ]; then
        prompt_id=$(echo "$body" | jq -r '.prompt_id' 2>/dev/null)
        if [ -n "$prompt_id" ] && [ "$prompt_id" != "null" ]; then
            echo -e "${GREEN}✓ 成功 (ID: $prompt_id)${NC}"
            echo "   注意：这只是提交测试，不会等待完成"
        else
            echo -e "${YELLOW}⚠ 提交成功但未获取到 ID${NC}"
        fi
    else
        echo -e "${RED}✗ 失败 (HTTP $http_code)${NC}"
        if [ -n "$body" ]; then
            echo "   错误信息："
            echo "$body" | jq '.' 2>/dev/null || echo "$body"
        fi
    fi
fi

echo ""

# 6. 总结
echo "=== 测试完成 ==="
echo ""
echo "如果所有测试都通过，说明 ComfyUI 服务器工作正常。"
echo "如果有测试失败，请检查："
echo "  1. 服务器日志: ~/Library/Application Support/cascade_image/logs/comfyui_server.log"
echo "  2. 模型文件是否完整"
echo "  3. Python 依赖是否安装"
echo ""
