# cascade_image

<p align="center">
  <strong>AI 图像生成工作站 — 自包含 macOS 桌面应用</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13.5%2B-blue" alt="macOS 13.5+">
  <img src="https://img.shields.io/badge/Swift-5.9-orange" alt="Swift 5.9">
  <img src="https://img.shields.io/badge/ComfyUI-Embedded-green" alt="ComfyUI Embedded">
  <img src="https://img.shields.io/badge/Python-3.12-yellow" alt="Python 3.12">
  <img src="https://img.shields.io/badge/PyTorch-Built--in-red" alt="PyTorch Built-in">
</p>

---

## ✨ 功能特性

- **完全自包含** — 内嵌 ComfyUI + Python 3.12 + PyTorch 运行时，无需安装任何外部依赖
- **多工作流引擎** — 支持 SD 1.5 / SDXL Turbo / Playground v2.5 / Upscale 四种模式
- **90+ 风格预设** — 摄影、艺术、绘画、MJ特色、古典大师、光线、色彩、构图等 8 大类
- **三重风格锚定** — 首部高权重 prompt + 尾部摘要标签，确保生成结果风格鲜明
- **AI 提示词优化** — 可选接入本地 Ollama，自动增强用户输入描述
- **模型自动管理** — 自动下载、校验、配置 AI 模型
- **历史记录与重提** — 完整的生成历史，支持一键重新提交

## 🖼️ 界面预览

| 主界面 | 风格选择 | 设置面板 |
|--------|---------|---------|
| 文字/图像输入 + 一键生成 | 8 大类 90+ 风格预设 | API 配置 / 高级参数 |

## 📋 系统要求

| 项目 | 最低要求 | 推荐配置 |
|------|---------|---------|
| **操作系统** | macOS 13.5 (Ventura) | macOS 14.0 (Sonoma) 或更新 |
| **处理器** | Apple Silicon (M1/M2/M3) 或 Intel x86_64 | Apple Silicon (M2 Pro 或更新) |
| **统一内存** | **8 GB** | **16 GB** (Playground 推荐 32 GB+) |
| **磁盘空间** | 10 GB 可用空间 (含模型) | 20 GB+ |
| **可选依赖** | Ollama (用于 AI 提示词) | — |

### 各工作流硬件需求

| 工作流 | 最低内存 | 推荐内存 | 说明 |
|--------|---------|---------|------|
| 🎨 **SD 1.5** | 8 GB | 16 GB+ | 轻量快速，入门首选 |
| ⚡ **Turbo** (SDXL) | 8 GB | 16 GB+ | 极速 1-2 步生成 |
| ☀️ **Playground** v2.5 | **16 GB** | **32 GB+** | 高质量，对硬件要求较高 |
| 🔍 **Upscale** (4x) | 8 GB | 16 GB+ | SD 4x 快速放大 |

> 💡 提示：8GB 内存机器建议从 **SD 1.5** 或 **Turbo** 开始体验。内存不足时应用会自动降级处理。

## 🚀 快速开始

### 方式一：直接运行（推荐）

1. 克隆仓库并打开 Xcode：
   ```bash
   git clone https://github.com/YOUR_USERNAME/cascade_image.git
   open cascade_image/cascade_image.xcodeproj
   ```

2. 选择 `cascade_image` Scheme → 按 **Cmd+R** 运行

3. 首次启动会显示使用引导弹窗（可关闭后不再显示）

### 方式二：导出 .app 分发

1. 在 Xcode 中：**Product → Archive**
2. Archive 完成后点击 **Distribute App**
3. 选择 **Direct** 或 **Developer ID** 签名方式导出
4. 导出的 `.app` 可直接在任何 macOS 13.5+ 机器上运行

## 🏗️ 技术架构

```
cascade_image/
├── cascade_image/              # Swift 应用主体
│   ├── Services/
│   │   ├── ComfyUIBridge.swift     # ComfyUI 服务桥接（启动/API/WebSocket）
│   │   ├── WorkflowEngine.swift    # 工作流引擎（SD15/Turbo/Playground/Upscale）
│   │   ├── ModelManager.swift      # 模型下载与管理
│   │   ├── PathManager.swift       # 路径解析（Bundle 内嵌资源定位）
│   │   ├── DependencyChecker.swift # 系统兼容性检查
│   │   └── AIProviderService.swift # AI 提示词服务（Ollama）
│   ├── ViewModels/
│   │   └── GenerationViewModel.swift # 生成逻辑与状态管理
│   ├── Views/
│   │   ├── ContentView.swift        # 主视图（侧边栏 + 内容区）
│   │   ├── MainGenerationView.swift  # 核心生图界面
│   │   ├── StyleSelectorView.swift   # 风格选择器（90+ 预设）
│   │   ├── WelcomeGuideSheet.swift   # 使用引导弹窗
│   │   ├── AdvancedSettingsView.swift # 高级参数设置
│   │   └── DiagnosticView.swift     # 诊断信息面板
│   ├── Models/
│   │   ├── WorkflowTemplate.swift    # 工作流类型定义与参数
│   │   └── AIProvider.swift          # AI 服务商配置
│   └── cascade_imageApp.swift         # 应用入口 + 退出清理
├── EmbeddedResources/            # 内嵌运行时（打包进 .app）
│   ├── ComfyUI/                   # ComfyUI 核心完整源码
│   │   ├── main.py, server.py      # 启动入口 & API 服务器
│   │   ├── comfy/                  # ComfyUI 引擎核心
│   │   ├── app/                    # 应用层（日志/扫描/管理器）
│   │   ├── comfy_api/              # API 层
│   │   ├── comfy_extras/           # 额外节点
│   │   ├── custom_nodes/           # 自定义节点 (GGUF)
│   │   └── web/                    # 前端资源
│   └── Python/                    # Python 3.12 运行时
│       ├── bin/python3.12           # Python 解释器
│       └── lib/python3.12/         # 标准库 + site-packages (torch 等)
└── cascade_image.xcodeproj/       # Xcode 项目文件
```

### 关键技术栈

| 层级 | 技术 |
|------|------|
| **前端 UI** | SwiftUI, AppKit, Combine |
| **AI 后端** | ComfyUI (内嵌), Python 3.12 |
| **深度学习** | PyTorch, torchvision, transformers, diffusers |
| **通信协议** | WebSocket, HTTP REST API |
| **可选 AI** | Ollama (本地 LLM) |

## 📖 使用指南

### 基本流程

```
1️⃣ 选择工作流模式
   ┌─────────┬──────────┬─────────────┬──────────┐
   │ 🎨 SD1.5 │ ⚡ Turbo │ ☀️ Playground│ 🔍 Upscale│
   └─────────┴──────────┴─────────────┴──────────┘

2️⃣ 输入内容（二选一）
   ├─ 文字描述（支持中英文）
   └─ 上传参考图像（img2img）

3️⃣ 选择风格（可选但推荐）
   ├─ 摄影风格: 电影感 / 人像 / 风景 / 微距 / 街头 ...
   ├─ 艺术风格: 动漫 / 暗黑 / 抽象 / 3D渲染 / 像素风 ...
   ├─ 绘画风格: 水彩 / 油画 / 铅笔 / 数字艺术 / 水墨 ...
   ├─ MJ特色: 表现力 / 风景 / 迷幻 / 黑色电影 / 赛博朋克 ...
   ├─ 古典大师: 达芬奇 / 梵高 / 莫奈 / 毕加索 / 葛饰北斋 ...
   ├─ 光线氛围: 戏剧性 / 空灵 / 霓虹 / 黄金时刻 / 月光 ...
   ├─ 色彩风格: 黑白 / 暖色调 / 冷色调 / 复古胶片 / 双色调 ...
   └─ 构图视角: 鸟瞰 / 低角度 / 广角 / 移轴微缩 / 对称 ...

4️⃣ 点击「生成」→ 等待完成 → 保存图像
```

### 高级功能

- **AI 提示词**: 开启后在 Settings 中配置 Ollama 地址，输入会自动优化为高质量 prompt
- **放大模式**: 先用 SD 1.5/Turbo 生成低分辨率草图，再用 Upscale 放大到高清
- **重启重提**: 对不满意的结果调整参数后一键重新提交
- **参数调节**: 采样步数、CFG Scale、尺寸、种子值等高级参数

## 🔧 开发说明

### 构建环境

```bash
# 要求
- Xcode 15.0+
- macOS 13.5+ SDK
- Swift 5.9+

# 构建
xcodebuild -project cascade_image.xcodeproj \
  -scheme cascade_image \
  -configuration Debug \
  -sdk macosx \
  -derivedDataPath build \
  build
```

### 项目结构要点

- **自包含设计**: 所有依赖（Python、PyTorch、ComfyUI）通过 Build Phase Shell Script 打包进 `.app`
- **路径解析**: [PathManager](cascade_image/Services/PathManager.swift) 自动检测 6 种部署场景
- **无阻塞启动**: 不检查外部环境，仅验证 macOS 版本 ≥ 13.5
- **退出清理**: AppDelegate 自动释放 GPU 内存并停止 Python 子进程

### EmbeddedResources 更新

修改 `EmbeddedResources/` 下的文件后，需要：

```bash
# 方式一：Xcode Clean Build (Cmd+Shift+K, 然后 Cmd+R)
# Build Phase 会自动复制到 .app 包

# 方式二：手动同步到 DerivedData
rsync -av --delete \
  EmbeddedResources/ \
  ~/Library/Developer/Xcode/DerivedData/*/Build/Products/Debug/cascade_image.app/Contents/EmbeddedResources/
```

## 📝 许可证

本项目仅供学习研究使用。ComfyUI 遵循 [GPL-3.0 License](https://github.com/comfyanonymous/ComfyUI/blob/main/LICENSE)。

---

<p align="center">
  <sub>image_designed&created by Richard Hsiang</sub>
</p>
