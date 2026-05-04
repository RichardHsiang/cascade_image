import SwiftUI
import UniformTypeIdentifiers

struct MainGenerationView: View {
    @ObservedObject var viewModel: GenerationViewModel
    @ObservedObject private var modelManager = ModelManager.shared
    @State private var promptFieldHeight: CGFloat = 100
    @State private var showModelPopover = false
    @State private var showWelcomeGuide = false
    @AppStorage("hasShownWelcomeGuide") private var hasShownWelcomeGuide = false

    var body: some View {
        VStack(spacing: 0) {
            imageDisplayArea
            Divider()
            controlPanel
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            viewModel.loadCheckpoints()
            Task { await viewModel.loadModels() }
            if !hasShownWelcomeGuide {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    showWelcomeGuide = true
                    hasShownWelcomeGuide = true
                }
            }
        }
        .sheet(isPresented: $showWelcomeGuide) {
            WelcomeGuideSheet()
                .frame(width: 620, height: 580)
        }
    }

    private var imageDisplayArea: some View {
        ZStack {
            DesignSystem.Colors.background

            if let image = viewModel.currentImage {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(DesignSystem.Spacing.xl)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }

            if viewModel.isGenerating {
                VStack(spacing: DesignSystem.Spacing.md) {
                    ProgressView()
                        .scaleEffect(1.5)
                        .controlSize(.large)
                    
                    Text(viewModel.state.displayText)
                        .font(DesignSystem.Typography.headline)
                        .foregroundColor(DesignSystem.Colors.textPrimary)
                    
                    if case .executing(let progress, _) = viewModel.state {
                        VStack(spacing: DesignSystem.Spacing.xs) {
                            ProgressView(value: progress)
                                .frame(width: 240)
                                .tint(DesignSystem.Colors.primary)
                            
                            Text("\(Int(progress * 100))%")
                                .font(DesignSystem.Typography.caption)
                                .foregroundColor(DesignSystem.Colors.textSecondary)
                        }
                    }
                }
                .padding(DesignSystem.Spacing.xl)
                .background(.ultraThinMaterial)
                .cornerRadius(DesignSystem.CornerRadius.xl)
                .shadow(
                    color: DesignSystem.Shadow.lg.color,
                    radius: DesignSystem.Shadow.lg.radius,
                    x: DesignSystem.Shadow.lg.x,
                    y: DesignSystem.Shadow.lg.y
                )
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var controlPanel: some View {
        VStack(spacing: DesignSystem.Spacing.md) {
            if viewModel.selectedWorkflow.hasPromptInput {
                HStack(alignment: .top, spacing: DesignSystem.Spacing.md) {
                    promptInput
                    actionButtons
                }
            } else if viewModel.selectedWorkflow == .upscaleFast {
                upscaleControlPanel
            }

            quickSettingsBar

            downloadStatusBar
        }
        .padding(DesignSystem.Spacing.lg)
        .background(.bar)
    }

    private var upscaleControlPanel: some View {
        VStack(spacing: DesignSystem.Spacing.md) {
            SectionHeader("图像放大", icon: "arrow.up.left.and.arrow.down.right")
            
            HStack(spacing: DesignSystem.Spacing.lg) {
                // Settings area
                VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
                        Text("放大倍数")
                            .font(DesignSystem.Typography.caption)
                            .foregroundColor(DesignSystem.Colors.textSecondary)
                        
                        HStack(spacing: DesignSystem.Spacing.xs) {
                            ForEach([2.0, 2.5, 3.0, 3.5, 4.0], id: \.self) { factor in
                                Button("\(String(format: "%.1f", factor))x") {
                                    withAnimation(DesignSystem.Animation.quick) {
                                        viewModel.upscaleFactor = factor
                                    }
                                }
                                .font(DesignSystem.Typography.callout.weight(.medium))
                                .buttonStyle(.plain)
                                .padding(.horizontal, DesignSystem.Spacing.md)
                                .padding(.vertical, DesignSystem.Spacing.sm)
                                .background(
                                    viewModel.upscaleFactor == factor
                                        ? DesignSystem.Colors.primary.opacity(0.15)
                                        : DesignSystem.Colors.cardBackground
                                )
                                .cornerRadius(DesignSystem.CornerRadius.sm)
                                .borderStyle(isActive: viewModel.upscaleFactor == factor, width: 1.5)
                            }
                        }

                        HStack(spacing: DesignSystem.Spacing.xs) {
                            Text("自定义:")
                                .font(DesignSystem.Typography.caption2)
                                .foregroundColor(DesignSystem.Colors.textSecondary)
                            TextField("", text: Binding(
                                get: { viewModel.upscaleFactor == 2.0 || viewModel.upscaleFactor == 2.5 || viewModel.upscaleFactor == 3.0 || viewModel.upscaleFactor == 3.5 || viewModel.upscaleFactor == 4.0 ? "" : String(format: "%.1f", viewModel.upscaleFactor) },
                                set: { val in
                                    if let parsed = Double(val), parsed >= 1.0 && parsed <= 8.0 {
                                        viewModel.upscaleFactor = parsed
                                    }
                                }
                            ))
                            .frame(width: 50)
                            .textFieldStyle(.roundedBorder)
                            .font(DesignSystem.Typography.caption)
                        }
                    }
                    
                    // Image selection area (moved below scale factor)
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
                        if let img = viewModel.userUploadedImageData.flatMap({ NSImage(data: $0) }) {
                            // User uploaded image
                            ZStack(alignment: .topTrailing) {
                                Image(nsImage: img)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(height: 100)
                                    .cornerRadius(DesignSystem.CornerRadius.md)
                                    .borderStyle(isActive: true, width: 2)

                                Button {
                                    viewModel.userUploadedImageData = nil
                                    viewModel.userUploadedImageFilename = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(DesignSystem.Typography.title3)
                                        .foregroundColor(.white)
                                        .background(Circle().fill(DesignSystem.Colors.error))
                                }
                                .buttonStyle(.plain)
                                .offset(x: 8, y: -8)
                            }
                        } else if let img = viewModel.selectedHistoryImage?.image {
                            // History image
                            ZStack(alignment: .topTrailing) {
                                Image(nsImage: img)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(height: 100)
                                    .cornerRadius(DesignSystem.CornerRadius.md)
                                    .borderStyle(isActive: true, width: 2)

                                Button {
                                    viewModel.selectedHistoryImage = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(DesignSystem.Typography.title3)
                                        .foregroundColor(.white)
                                        .background(Circle().fill(DesignSystem.Colors.error))
                                }
                                .buttonStyle(.plain)
                                .offset(x: 8, y: -8)
                            }
                        } else {
                            // Upload placeholder
                            Button {
                                selectImageFromFileSystem()
                            } label: {
                                VStack(spacing: DesignSystem.Spacing.sm) {
                                    Image(systemName: "photo.badge.plus")
                                        .font(.system(size: 40))
                                        .foregroundColor(DesignSystem.Colors.primary)
                                    
                                    VStack(spacing: DesignSystem.Spacing.xs) {
                                        Text("点击上传图像")
                                            .font(DesignSystem.Typography.headline)
                                        Text("或从左侧历史记录选择")
                                            .font(DesignSystem.Typography.caption)
                                            .foregroundColor(DesignSystem.Colors.textSecondary)
                                    }
                                }
                                .frame(width: 240, height: 100)
                                .background(DesignSystem.Colors.primary.opacity(0.05))
                                .cornerRadius(DesignSystem.CornerRadius.md)
                                .dashedBorderStyle(isActive: true, width: 2)
                            }
                            .buttonStyle(.plain)
                            .help("从文件系统选择图像")
                        }
                    }
                    
                    Spacer()
                }
                
                Spacer()
                
                // Action buttons
                VStack(spacing: DesignSystem.Spacing.sm) {
                    Button {
                        viewModel.generateTask = Task { await viewModel.generate() }
                    } label: {
                        Label("开始放大", systemImage: "arrow.up.left.and.arrow.down.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled((viewModel.selectedHistoryImage == nil && viewModel.userUploadedImageData == nil) || viewModel.isGenerating)
                    .frame(width: 140)

                    Button {
                        viewModel.cancelGeneration()
                    } label: {
                        Label("取消", systemImage: "stop.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .tint(DesignSystem.Colors.error)
                    .disabled(!viewModel.isGenerating)
                    .frame(width: 140)
                }
            }
        }
        .cardStyle(padding: DesignSystem.Spacing.lg)
    }

    private func selectImageFromFileSystem() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .bmp]
        panel.message = "选择要放大的图像"

        if panel.runModal() == .OK, let url = panel.url {
            if let imageData = try? Data(contentsOf: url) {
                viewModel.userUploadedImageData = imageData
                viewModel.userUploadedImageFilename = url.lastPathComponent
            }
        }
    }

    private var promptInput: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
            SectionHeader("描述你想要的图像", icon: "text.bubble")
            
            ZStack(alignment: .topLeading) {
                TextEditor(text: $viewModel.userPrompt)
                    .font(DesignSystem.Typography.body)
                    .scrollContentBackground(.hidden)
                    .padding(DesignSystem.Spacing.sm)
                    .background(DesignSystem.Colors.cardBackground)
                    .cornerRadius(DesignSystem.CornerRadius.md)
                    .frame(height: promptFieldHeight)
                    .borderStyle(isActive: !viewModel.userPrompt.isEmpty, width: 1.5)
                
                if viewModel.userPrompt.isEmpty {
                    Text("例如：一只在月光下漫步的猫，星空背景，梦幻氛围...")
                        .font(DesignSystem.Typography.body)
                        .foregroundColor(DesignSystem.Colors.textSecondary.opacity(0.5))
                        .padding(.horizontal, DesignSystem.Spacing.md)
                        .padding(.vertical, DesignSystem.Spacing.md)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private var modelSelectorBar: some View {
        HStack(spacing: 8) {
            Toggle(isOn: $viewModel.useAIProvider) {
                Text("AI 提示词")
                    .font(.caption)
            }
            .toggleStyle(.checkbox)

            if viewModel.useAIProvider {
                if viewModel.availableModels.isEmpty {
                    Text("未找到模型")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Picker("", selection: $viewModel.selectedModelName) {
                        ForEach(viewModel.availableModels, id: \.self) { model in
                            Text(model)
                                .font(.caption)
                                .tag(model)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }

                Button {
                    Task { await viewModel.loadModels() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption2)
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private var actionButtons: some View {
        VStack(spacing: DesignSystem.Spacing.sm) {
            Button {
                viewModel.generateTask = Task { await viewModel.generate() }
            } label: {
                Label("生成", systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(viewModel.userPrompt.isEmpty || viewModel.isGenerating)

            Button {
                viewModel.cancelGeneration()
            } label: {
                Label("取消", systemImage: "stop.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .tint(DesignSystem.Colors.error)
            .disabled(!viewModel.isGenerating)

            if viewModel.currentImage != nil {
                Button {
                    _ = viewModel.saveCurrentImage()
                } label: {
                    Label("保存", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
        }
        .frame(width: 140)
    }

    private var generatedPromptBar: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
            HStack {
                HStack(spacing: DesignSystem.Spacing.xs) {
                    Image(systemName: "sparkles")
                        .font(DesignSystem.Typography.caption)
                        .foregroundColor(DesignSystem.Colors.primary)
                    Text("AI 生成的提示词")
                        .font(DesignSystem.Typography.caption.weight(.medium))
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                }
                Spacer()
                Button {
                    withAnimation(DesignSystem.Animation.standard) {
                        viewModel.generatedPrompt = ""
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(DesignSystem.Typography.caption)
                        .foregroundColor(DesignSystem.Colors.textSecondary.opacity(0.5))
                }
                .buttonStyle(.plain)
            }
            
            Text(viewModel.generatedPrompt)
                .font(DesignSystem.Typography.caption)
                .foregroundColor(DesignSystem.Colors.textPrimary)
                .lineLimit(3)
                .padding(DesignSystem.Spacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DesignSystem.Colors.primary.opacity(0.05))
                .cornerRadius(DesignSystem.CornerRadius.sm)
                .borderStyle(isActive: false)
        }
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    @ViewBuilder
    private var downloadStatusBar: some View {
        if modelManager.isDownloading || (!modelManager.downloadStatus.isEmpty && !modelManager.allModelsReady(for: viewModel.selectedWorkflow)) {
            VStack(spacing: 0) {
                HStack {
                    Text("模型下载")
                        .font(.headline)
                        .fontWeight(.semibold)
                    Spacer()
                    Text(modelManager.downloadStatus)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 6)

                Divider()
                    .padding(.horizontal, 12)

                ForEach(modelManager.downloadingModels) { model in
                    downloadModelRow(model: model)
                    if model.id != modelManager.downloadingModels.last?.id {
                        Divider()
                            .padding(.horizontal, 12)
                    }
                }

                Divider()
                    .padding(.horizontal, 12)

                HStack(spacing: 12) {
                    if modelManager.isPaused {
                        Button {
                            modelManager.resumeDownload()
                        } label: {
                            Label("继续", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderless)
                        .foregroundColor(.green)
                    } else if modelManager.isDownloading {
                        Button {
                            modelManager.pauseDownload()
                        } label: {
                            Label("暂停", systemImage: "pause.fill")
                        }
                        .buttonStyle(.borderless)
                    }

                    if modelManager.isDownloading || modelManager.isPaused {
                        Button {
                            modelManager.cancelDownload()
                        } label: {
                            Label("取消下载", systemImage: "xmark.circle.fill")
                        }
                        .buttonStyle(.borderless)
                        .foregroundColor(.red)
                    }

                    Spacer()

                    Text("模型存放: \(ModelManager.modelBaseDirectory)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)

                    Button {
                        NSWorkspace.shared.open(URL(fileURLWithPath: ModelManager.modelBaseDirectory))
                    } label: {
                        Image(systemName: "folder")
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func downloadModelRow(model: ModelRequirement) -> some View {
        let progress = modelManager.downloadProgress[model.filename] ?? 0
        let isCurrent = modelManager.currentDownloadingModel == model.filename
        let isComplete = model.isDownloaded
        let isFailed = progress < 0

        return HStack(spacing: 10) {
            if isComplete {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                    .font(.body)
            } else if isCurrent && modelManager.isDownloading && !modelManager.isPaused {
                ProgressView()
                    .scaleEffect(0.6)
                    .frame(width: 16, height: 16)
            } else if isCurrent && modelManager.isPaused {
                Image(systemName: "pause.circle.fill")
                    .foregroundColor(.orange)
                    .font(.body)
            } else if isFailed {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundColor(.red)
                    .font(.body)
            } else {
                Image(systemName: "clock")
                    .foregroundColor(.secondary)
                    .font(.body)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(model.filename)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if isCurrent && !isComplete {
                    ProgressView(value: max(progress, 0))
                        .tint(isFailed ? .red : .blue)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(model.sizeLabel)
                    .font(.caption2)
                    .foregroundColor(.secondary)

                if isCurrent && progress > 0 && !isComplete {
                    Text("\(Int(progress * 100))%")
                        .font(.caption2)
                        .foregroundColor(isFailed ? .red : .blue)
                        .fontWeight(.medium)
                } else if isComplete {
                    Text("已完成")
                        .font(.caption2)
                        .foregroundColor(.green)
                } else if !isCurrent && !isComplete {
                    Text("等待中")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var quickSettingsBar: some View {
        HStack(spacing: 12) {
            workflowPicker

            unifiedModelBar

            Spacer()

            modelSelectorBar

            Button {
                viewModel.showAdvancedSettings.toggle()
            } label: {
                Label("高级设置", systemImage: "slider.horizontal.3")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .popover(isPresented: $viewModel.showAdvancedSettings) {
                AdvancedSettingsView(viewModel: viewModel)
            }
        }
    }

    private var unifiedModelBar: some View {
        Button {
            showModelPopover.toggle()
        } label: {
            unifiedModelLabel
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .fixedSize()
        .popover(isPresented: $showModelPopover) {
            modelPopoverContent
                .frame(width: 320, height: 420)
                .padding(12)
        }
    }

    private var modelPopoverContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if viewModel.selectedWorkflow != .playground {
                    Text("可用模型")
                        .font(.headline)

                    if viewModel.availableCheckpoints.isEmpty {
                        Group {
                            switch viewModel.checkpointLoadStatus {
                            case .loading:
                                HStack(spacing: 8) {
                                    ProgressView().scaleEffect(0.8)
                                    Text("正在从服务器加载...")
                                        .foregroundColor(.blue)
                                }
                            case .failed:
                                Label("加载失败，请重启服务", systemImage: "xmark.circle.fill")
                                    .foregroundColor(.red)
                            default:
                                Text("无可用模型")
                                    .foregroundColor(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 80)
                    } else {
                        VStack(spacing: 2) {
                            ForEach(viewModel.availableCheckpoints, id: \.self) { model in
                                modelListItem(model)
                            }
                        }
                    }

                    Divider()

                    statusSection

                } else {
                    Text("Playground 模型")
                        .font(.headline)

                    playgroundStatusSection
                }

                Divider()

                filesSection

                Divider()

                Button {
                    NSWorkspace.shared.open(URL(fileURLWithPath: ModelManager.modelBaseDirectory))
                } label: {
                    Label("打开模型目录", systemImage: "folder")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func modelListItem(_ model: String) -> some View {
        let isSelected = model == viewModel.selectedCheckpointModel
        let isDefault = model == workflowDefaultModel(for: viewModel.selectedWorkflow)

        return Button {
            viewModel.selectedCheckpointModel = model
            showModelPopover = false
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(isSelected ? Color.green : Color.clear)
                    .frame(width: 10, height: 10)
                    .overlay(
                        Circle()
                            .stroke(isSelected ? Color.green : Color.gray.opacity(0.4), lineWidth: 1.5)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(model)
                            .font(.caption)
                            .lineLimit(1)
                            .foregroundColor(isSelected ? .green : modelColor(for: model))

                        if let size = viewModel.checkpointSizes[model], size > 0 {
                            Text("(\(viewModel.formatFileSize(size)))")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }

                    if isDefault {
                        Text("工作流默认模型")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundColor(.green)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Color.green.opacity(0.1) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isSelected ? Color.green.opacity(0.4) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("状态")
                .font(.subheadline.weight(.medium))

            HStack(spacing: 8) {
                statusIcon
                statusText
            }

            let missing = modelManager.missingModels(for: viewModel.selectedWorkflow)
            if !missing.isEmpty && !modelManager.isDownloading {
                Button {
                    Task { await modelManager.downloadMissingModels(for: viewModel.selectedWorkflow) }
                } label: {
                    Label("下载缺失模型 (\(missing.count))", systemImage: "arrow.down.circle.fill")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(.orange)
            } else if modelManager.isDownloading {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.7)
                    Text("正在下载...")
                        .foregroundColor(.blue)
                }
            }
        }
    }

    private var statusIcon: some View {
        switch viewModel.checkpointLoadStatus {
        case .loaded:
            Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
        case .loading:
            Image(systemName: "arrow.clockwise").foregroundColor(.blue)
        case .fallback:
            Image(systemName: "internaldrive.fill").foregroundColor(.green)
        case .failed:
            Image(systemName: "xmark.circle.fill").foregroundColor(.red)
        case .notLoaded:
            Image(systemName: "questionmark.circle").foregroundColor(.secondary)
        }
    }

    private var statusText: Text {
        switch viewModel.checkpointLoadStatus {
        case .loaded:
            Text("已从服务器加载").foregroundColor(.green)
        case .loading:
            Text("正在加载...").foregroundColor(.blue)
        case .fallback:
            Text("本地已加载").foregroundColor(.green)
        case .failed:
            Text("加载失败").foregroundColor(.red)
        case .notLoaded:
            Text("未加载").foregroundColor(.secondary)
        }
    }

    private var playgroundStatusSection: some View {
        let missing = modelManager.missingModels(for: viewModel.selectedWorkflow)

        return VStack(alignment: .leading, spacing: 6) {
            if missing.isEmpty && !modelManager.isDownloading {
                Label("✅ 模型已就绪", systemImage: "checkmark.circle.fill")
                    .foregroundColor(.green)
            } else if modelManager.isDownloading {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.7)
                    Text((modelManager.currentDownloadingModel ?? "下载中").prefix(20))
                        .lineLimit(1)
                        .foregroundColor(.blue)
                }
            } else {
                Button {
                    Task { await modelManager.downloadMissingModels(for: viewModel.selectedWorkflow) }
                } label: {
                    Label("下载缺失 (\(missing.count))", systemImage: "arrow.down.circle.fill")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(.orange)
            }
        }
    }

    private var filesSection: some View {
        Group {
            if let info = modelManager.requirements(for: viewModel.selectedWorkflow) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("所需文件")
                        .font(.subheadline.weight(.medium))
                    ForEach(info.models) { model in
                        unifiedModelRow(model)
                    }
                }
            }
        }
    }

    private func modelColor(for model: String) -> Color {
        if model == viewModel.selectedCheckpointModel {
            return .green
        }
        switch viewModel.checkpointLoadStatus {
        case .loaded:
            return .primary
        case .fallback:
            return .secondary
        case .loading:
            return .secondary
        case .failed:
            return .secondary
        case .notLoaded:
            return .secondary
        }
    }

    private var unifiedModelLabel: some View {
        HStack(spacing: 4) {
            let missing = modelManager.missingModels(for: viewModel.selectedWorkflow)

            if viewModel.selectedWorkflow != .playground {
                Image(systemName: iconForStatus)
                    .font(.caption)
                    .foregroundColor(labelColor)
                Text(labelText)
                    .font(.caption)
                    .foregroundColor(labelColor)
                    .lineLimit(1)
            } else {
                if missing.isEmpty && !modelManager.isDownloading {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundColor(.green)
                    Text("模型就绪")
                        .font(.caption)
                        .foregroundColor(.green)
                } else if modelManager.isDownloading {
                    ProgressView()
                        .scaleEffect(0.6)
                    Text((modelManager.currentDownloadingModel ?? "下载中").prefix(12))
                        .font(.caption)
                        .foregroundColor(.blue)
                        .lineLimit(1)
                } else {
                    Image(systemName: "arrow.down.circle")
                        .font(.caption)
                        .foregroundColor(.orange)
                    Text("下载(\(missing.count))")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }
        }
    }

    private var labelText: String {
        let name = viewModel.selectedCheckpointModel
        if name.isEmpty { return "选择模型" }
        return String(name.prefix(18))
    }

    private var labelColor: Color {
        switch viewModel.checkpointLoadStatus {
        case .loaded:
            return viewModel.selectedCheckpointModel.isEmpty ? .secondary : .green
        case .loading:
            return .blue
        case .fallback:
            return .secondary
        case .failed:
            return .red
        case .notLoaded:
            return .secondary
        }
    }

    private var iconForStatus: String {
        switch viewModel.checkpointLoadStatus {
        case .loaded: return "cube.box.fill"
        case .loading: return "arrow.clockwise"
        case .fallback: return "cube"
        case .failed: return "exclamationmark.cube.fill"
        case .notLoaded: return "cube"
        }
    }

    private func workflowDefaultModel(for workflow: WorkflowType) -> String? {
        switch workflow {
        case .sd15: return "majicmixRealistic_v7.safetensors"
        case .upscaleFast: return "x4-upscaler-ema.safetensors"
        case .turbo: return "photonium_v10.safetensors"
        case .playground: return nil
        }
    }

    @ViewBuilder
    private func unifiedModelRow(_ model: ModelRequirement) -> some View {
        let progress = modelManager.downloadProgress[model.filename] ?? 0
        let isDownloading = progress > 0 && progress < 1

        HStack {
            if model.isDownloaded {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                Text(model.filename)
                    .foregroundColor(.primary)
            } else if isDownloading {
                Image(systemName: "arrow.down.circle")
                    .foregroundColor(.blue)
                Text(model.filename)
                    .foregroundColor(.blue)
                Spacer()
                Text("\(Int(progress * 100))%")
                    .font(.caption2)
                    .foregroundColor(.blue)
                ProgressView(value: progress)
                    .frame(width: 40)
            } else {
                Image(systemName: "xmark.circle")
                    .foregroundColor(.red)
                Text(model.filename)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text(model.sizeLabel)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private var workflowPicker: some View {
        Menu {
            ForEach(WorkflowType.allCases) { workflow in
                Button {
                    viewModel.selectedWorkflow = workflow
                } label: {
                    Label(workflow.displayName, systemImage: workflow.iconName)
                }
                .disabled(!workflow.isAvailable)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: viewModel.selectedWorkflow.iconName)
                    .font(.caption)
                Text(viewModel.selectedWorkflow.displayName)
                    .font(.caption)
            }
        }
    }

    private var ratioButtons: some View {
        HStack(spacing: 3) {
            ForEach([
                (16, 9, "16:9", 1344, 756),
                (4, 3, "4:3", 1152, 896),
                (1, 1, "1:1", 1024, 1024),
                (3, 4, "3:4", 896, 1152),
                (9, 16, "9:16", 756, 1344)
            ], id: \.2) { _, _, label, w, h in
                Button(label) {
                    viewModel.width = w
                    viewModel.height = h
                }
                .font(.caption2)
                .buttonStyle(.borderless)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(viewModel.width == w && viewModel.height == h ? Color(nsColor: .controlAccentColor).opacity(0.15) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(viewModel.width == w && viewModel.height == h ? Color(nsColor: .controlAccentColor) : Color.gray.opacity(0.3), lineWidth: 1)
                )
            }
        }
    }

    private var seedBar: some View {
        HStack(spacing: 4) {
            Text("种子:")
                .font(.caption)
                .foregroundColor(.secondary)
            TextField("", value: $viewModel.seed, format: .number)
                .textFieldStyle(.roundedBorder)
                .font(.caption)
                .frame(width: 80)
            Button {
                viewModel.fixSeed.toggle()
            } label: {
                Image(systemName: viewModel.fixSeed ? "lock.fill" : "lock.open")
                    .font(.caption2)
                    .foregroundColor(viewModel.fixSeed ? Color(nsColor: .controlAccentColor) : Color.gray.opacity(0.5))
            }
            .buttonStyle(.borderless)
            .help(viewModel.fixSeed ? "种子已固定，生成后不会改变" : "种子未固定，生成后会随机变化")
            Button {
                viewModel.seed = Int.random(in: 0..<999999999)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.caption2)
            }
            .buttonStyle(.borderless)
            .help("随机种子")
        }
    }
}

struct WelcomeGuideSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    usageSection
                    Divider()
                    hardwareSection
                }
                .padding(20)
            }
            Divider()
            footer
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 28))
                .foregroundColor(.blue)

            VStack(alignment: .leading, spacing: 2) {
                Text("欢迎使用 cascade_image")
                    .font(.title2.bold())
                Text("AI 图像生成工作站")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .padding(.vertical, 12)
    }

    private var usageSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("使用说明", systemImage: "book.fill")
                .font(.headline.bold())

            VStack(alignment: .leading, spacing: 8) {
                guideRow(icon: "1.circle.fill", text: "选择工作流模式（SD 1.5 / 放大 / Playground / Turbo）")
                guideRow(icon: "2.circle.fill", text: "输入描述或上传图像，选择风格（可选）")
                guideRow(icon: "3.circle.fill", text: "点击「生成」按钮，等待 AI 完成图像生成")
                guideRow(icon: "4.circle.fill", text: "可保存图像到本地，或在历史记录中查看")
                guideRow(icon: "lightbulb.fill", text: "开启「AI 提示词」可自动优化您的输入描述", highlight: true)
            }
        }
    }

    private var hardwareSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("各工作流最小硬件需求", systemImage: "cpu.fill")
                .font(.headline.bold())

            ForEach(WorkflowType.allCases) { workflow in
                HStack(spacing: 10) {
                    Image(systemName: workflow.iconName)
                        .font(.callout)
                        .foregroundColor(.blue)
                        .frame(width: 24)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(workflow.displayName)
                            .font(.body.weight(.bold))
                        Text(workflow.description)
                            .font(.caption)
                            .foregroundColor(.secondary)

                        HStack(spacing: 8) {
                            Label("**最低 \(workflow.minRamGB)GB** 统一内存", systemImage: "memorychip")
                                .font(.caption)
                            Label("推荐 **\(workflow.recommendedRamGB)GB+**", systemImage: "arrow.up.circle")
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                    }

                    Spacer()
                }
                .padding(10)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
                .cornerRadius(8)
            }

            Divider()

            Text("💡 提示：Playground 模式对硬件要求较高，首次运行建议从 SD 1.5 或 Turbo 开始体验。内存不足时应用会自动降级处理。")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(8)
                .background(Color.blue.opacity(0.06))
                .cornerRadius(6)
        }
    }

    private func guideRow(icon: String, text: String, highlight: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.callout)
                .foregroundColor(highlight ? .orange : .blue)
                .frame(width: 18)
            Text(text)
                .font(.callout)
                .foregroundColor(highlight ? .primary : .secondary)
            Spacer()
        }
    }

    private var footer: some View {
        HStack {
            Button("不再显示") {
                UserDefaults.standard.set(true, forKey: "hasShownWelcomeGuide")
                dismiss()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            Button("开始使用") {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
        }
        .padding(20)
        .padding(.vertical, 12)
    }
}
