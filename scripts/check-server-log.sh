#!/bin/bash

# 检查 ComfyUI 服务器日志的脚本

LOG_PATH="$HOME/Library/Application Support/cascade_image/logs/comfyui_server.log"

echo "=== ComfyUI 服务器日志检查 ==="
echo ""

if [ ! -f "$LOG_PATH" ]; then
    echo "❌ 日志文件不存在: $LOG_PATH"
    exit 1
fi

echo "📋 日志文件位置: $LOG_PATH"
echo "📊 文件大小: $(du -h "$LOG_PATH" | cut -f1)"
echo ""

echo "=== 最后 50 行日志 ==="
echo ""
tail -n 50 "$LOG_PATH"
echo ""

echo "=== 错误信息搜索 ==="
echo ""

# 搜索常见错误
echo "🔍 搜索 'Error':"
grep -i "error" "$LOG_PATH" | tail -n 10

echo ""
echo "🔍 搜索 'Exception':"
grep -i "exception" "$LOG_PATH" | tail -n 10

echo ""
echo "🔍 搜索 'Failed':"
grep -i "failed" "$LOG_PATH" | tail -n 10

echo ""
echo "🔍 搜索 'Traceback':"
grep -i "traceback" "$LOG_PATH" | tail -n 10

echo ""
echo "=== 检查完成 ==="
