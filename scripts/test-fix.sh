#!/bin/bash

echo "🧪 测试 BrokenPipe 修复"
echo "======================="
echo ""

# 进入 ComfyUI 目录
cd "$(dirname "$0")/../EmbeddedResources/ComfyUI" || exit 1

# 设置 Python 环境
PYTHON_PATH="$(pwd)/../Python/bin/python3"
PYTHON_LIB="$(pwd)/../Python/lib/python3.12/site-packages"

export PYTHONPATH="$PYTHON_LIB:$PYTHONPATH"
export PATH="$(dirname "$PYTHON_PATH"):$PATH"

echo "1️⃣ 启动 ComfyUI 服务器..."
$PYTHON_PATH main.py \
  --port 8188 \
  --listen 127.0.0.1 \
  --output-directory ~/Library/Application\ Support/cascade_image/output \
  --input-directory ~/Library/Application\ Support/cascade_image/input \
  --temp-directory ~/Library/Application\ Support/cascade_image/temp \
  --force-fp16 \
  --fp16-vae \
  > ~/Library/Application\ Support/cascade_image/logs/test_fix.log 2>&1 &

SERVER_PID=$!
echo "   服务器 PID: $SERVER_PID"

echo ""
echo "2️⃣ 等待服务器启动..."
for i in {1..30}; do
  if curl -s http://127.0.0.1:8188/system_stats > /dev/null 2>&1; then
    echo "   ✓ 服务器已就绪"
    break
  fi
  if [ $i -eq 30 ]; then
    echo "   ✗ 服务器启动超时"
    kill $SERVER_PID 2>/dev/null
    exit 1
  fi
  sleep 1
done

echo ""
echo "3️⃣ 测试 SD 1.5 工作流..."

# 创建测试工作流
cat > /tmp/test_sd15_fix.json << 'EOF'
{
  "4": {
    "class_type": "CheckpointLoaderSimple",
    "inputs": {"ckpt_name": "majicmixRealistic_v7.safetensors"}
  },
  "6": {
    "class_type": "CLIPTextEncode",
    "inputs": {
      "text": "a beautiful sunset over mountains",
      "clip": ["4", 1]
    }
  },
  "7": {
    "class_type": "CLIPTextEncode",
    "inputs": {
      "text": "text, watermark",
      "clip": ["4", 1]
    }
  },
  "5": {
    "class_type": "EmptyLatentImage",
    "inputs": {
      "width": 512,
      "height": 512,
      "batch_size": 1
    }
  },
  "3": {
    "class_type": "KSampler",
    "inputs": {
      "model": ["4", 0],
      "positive": ["6", 0],
      "negative": ["7", 0],
      "latent_image": ["5", 0],
      "seed": 54321,
      "steps": 20,
      "cfg": 8.0,
      "sampler_name": "dpmpp_2m",
      "scheduler": "karras",
      "denoise": 1.0
    }
  },
  "8": {
    "class_type": "VAEDecode",
    "inputs": {
      "samples": ["3", 0],
      "vae": ["4", 2]
    }
  },
  "9": {
    "class_type": "PreviewImage",
    "inputs": {"images": ["8", 0]}
  }
}
EOF

# 提交工作流
RESPONSE=$(curl -s -X POST http://127.0.0.1:8188/prompt \
  -H "Content-Type: application/json" \
  -d "{\"prompt\": $(cat /tmp/test_sd15_fix.json), \"client_id\": \"test_fix\"}")

PROMPT_ID=$(echo "$RESPONSE" | python3 -c "import sys, json; print(json.load(sys.stdin).get('prompt_id', ''))" 2>/dev/null)

if [ -z "$PROMPT_ID" ]; then
  echo "   ✗ 提交失败"
  echo "   响应: $RESPONSE"
  kill $SERVER_PID 2>/dev/null
  exit 1
fi

echo "   ✓ 工作流已提交 (ID: $PROMPT_ID)"

echo ""
echo "4️⃣ 等待执行完成..."
for i in {1..60}; do
  HISTORY=$(curl -s "http://127.0.0.1:8188/history/$PROMPT_ID")
  STATUS=$(echo "$HISTORY" | python3 -c "import sys, json; data = json.load(sys.stdin); print(data.get('$PROMPT_ID', {}).get('status', {}).get('status_str', 'unknown'))" 2>/dev/null)
  
  if [ "$STATUS" = "success" ]; then
    echo "   ✅ 执行成功！"
    echo ""
    echo "🎉 修复验证成功！"
    echo ""
    echo "服务器日志："
    tail -n 20 ~/Library/Application\ Support/cascade_image/logs/test_fix.log
    kill $SERVER_PID 2>/dev/null
    exit 0
  elif [ "$STATUS" = "error" ]; then
    echo "   ✗ 执行失败"
    echo ""
    echo "错误详情："
    echo "$HISTORY" | python3 -c "
import sys, json
data = json.load(sys.stdin)
prompt_data = data.get('$PROMPT_ID', {})
status = prompt_data.get('status', {})
messages = status.get('messages', [])
for msg in messages:
    if msg[0] == 'execution_error':
        error_data = msg[1]
        print('节点:', error_data.get('node_id'), error_data.get('node_type'))
        print('错误:', error_data.get('exception_type'), '-', error_data.get('exception_message'))
" 2>/dev/null
    kill $SERVER_PID 2>/dev/null
    exit 1
  fi
  
  echo "   等待中... ($i/60)"
  sleep 2
done

echo "   ✗ 执行超时"
kill $SERVER_PID 2>/dev/null
exit 1
