import SwiftUI

struct ProviderSettingsView: View {
    @ObservedObject var settingsVM: SettingsViewModel
    @State private var editingConfigId: UUID?
    @State private var draftBaseURL = ""
    @State private var draftModel = ""
    @State private var draftApiKey = ""
    @State private var draftSystemPrompt = ""
    @State private var draftTemperature = 0.9
    @State private var draftTopP = 0.8
    @State private var draftTopK: Double = 40

    private var editingConfig: AIProviderConfig? {
        settingsVM.aiProviderService.providers.first { $0.id == editingConfigId }
            ?? settingsVM.aiProviderService.activeProvider
    }

    var body: some View {
        VStack(spacing: 0) {
            providerList
            Divider()
            if let config = editingConfig {
                providerDetail(config: config)
            } else {
                noSelectionView
            }
        }
        .frame(minWidth: 700, minHeight: 450)
        .onChange(of: editingConfigId) { _ in loadDraft() }
        .onAppear { loadDraft() }
    }

    private func loadDraft() {
        guard let config = editingConfig else { return }
        draftBaseURL = config.baseURL
        draftModel = config.model
        draftApiKey = config.apiKey ?? ""
        draftSystemPrompt = config.systemPrompt
        draftTemperature = config.temperature
        draftTopP = config.topP
        draftTopK = Double(config.topK)
    }

    private func saveDraft() {
        guard var config = editingConfig else { return }
        config.baseURL = draftBaseURL
        config.model = draftModel
        config.apiKey = draftApiKey.isEmpty ? nil : draftApiKey
        config.systemPrompt = draftSystemPrompt
        config.temperature = draftTemperature
        config.topP = draftTopP
        config.topK = Int(draftTopK)
        settingsVM.saveProvider(config)
    }

    private var providerList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("AI 供应商")
                    .font(.headline)
                Spacer()
                Menu {
                    ForEach(AIProviderType.allCases) { type in
                        Button {
                            let newConfig = settingsVM.createNewProvider(type: type)
                            settingsVM.saveProvider(newConfig)
                            editingConfigId = newConfig.id
                        } label: {
                            Label(type.displayName, systemImage: type.iconName)
                        }
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .menuStyle(.borderlessButton)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)

            List(settingsVM.aiProviderService.providers, selection: Binding(
                get: { editingConfigId },
                set: { id in editingConfigId = id }
            )) { provider in
                providerRow(provider)
            }
            .listStyle(.sidebar)
        }
    }

    private func providerRow(_ provider: AIProviderConfig) -> some View {
        HStack(spacing: 8) {
            Image(systemName: provider.type.iconName)
                .foregroundColor(provider.isActive ? Color(nsColor: .controlAccentColor) : Color.secondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(provider.type.displayName)
                    .font(.subheadline)
                    .fontWeight(provider.isActive ? .semibold : .regular)
                Text(provider.model.isEmpty ? "未配置模型" : provider.model)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if provider.isActive {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                    .font(.caption)
            }
        }
        .padding(.vertical, 2)
        .tag(provider.id)
    }

    private func providerDetail(config: AIProviderConfig) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                providerHeader(config: config)
                providerForm
            }
            .padding(24)
        }
    }

    private func providerHeader(config: AIProviderConfig) -> some View {
        HStack {
            Image(systemName: config.type.iconName)
                .font(.title2)
                .foregroundColor(Color(nsColor: .controlAccentColor))
            VStack(alignment: .leading) {
                Text(config.type.displayName)
                    .font(.title3)
                    .fontWeight(.semibold)
                Text(config.baseURL)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()

            if !config.isActive {
                Button("设为默认") {
                    settingsVM.activateProvider(config)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                    Text("当前使用")
                }
                .font(.caption)
                .foregroundColor(.green)
            }

            Button(role: .destructive) {
                settingsVM.deleteProvider(config)
                editingConfigId = nil
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
        }
    }

    private var providerForm: some View {
        Form {
            Section("连接设置") {
                HStack {
                    Text("服务器地址")
                    Spacer()
                    TextField("URL", text: $draftBaseURL)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 280)
                }

                HStack {
                    Text("模型")
                    Spacer()
                    HStack {
                        TextField("模型名称", text: $draftModel)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 200)
                        Button {
                            if let config = editingConfig {
                                Task { await settingsVM.loadModels(for: config) }
                            }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.borderless)
                        .disabled(settingsVM.isLoadingModels)
                    }
                }

                if !settingsVM.availableModels.isEmpty {
                    Picker("选择模型", selection: $draftModel) {
                        Text("手动输入").tag("")
                        ForEach(settingsVM.availableModels, id: \.self) { model in
                            Text(model).tag(model)
                        }
                    }
                    .pickerStyle(.menu)
                }

                if editingConfig?.type.requiresAPIKey == true {
                    HStack {
                        Text("API Key")
                        Spacer()
                        SecureField("API Key", text: $draftApiKey)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 280)
                    }
                }
            }

            Section("生成参数") {
                HStack {
                    Text("Temperature")
                    Spacer()
                    Slider(value: $draftTemperature, in: 0...2, step: 0.1)
                        .frame(width: 150)
                    Text("\(draftTemperature, specifier: "%.1f")")
                        .frame(width: 30)
                }

                HStack {
                    Text("Top P")
                    Spacer()
                    Slider(value: $draftTopP, in: 0...1, step: 0.05)
                        .frame(width: 150)
                    Text("\(draftTopP, specifier: "%.2f")")
                        .frame(width: 30)
                }

                HStack {
                    Text("Top K")
                    Spacer()
                    Slider(value: $draftTopK, in: 1...100, step: 1)
                        .frame(width: 150)
                    Text("\(Int(draftTopK))")
                        .frame(width: 30)
                }
            }

            Section("系统提示词") {
                TextEditor(text: $draftSystemPrompt)
                    .font(.caption)
                    .frame(height: 120)
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            Section {
                Button("保存设置") {
                    saveDraft()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .formStyle(.grouped)
    }

    private var noSelectionView: some View {
        VStack(spacing: 12) {
            Image(systemName: "cpu")
                .font(.system(size: 36))
                .foregroundColor(Color.gray.opacity(0.3))
            Text("选择或添加 AI 供应商")
                .font(.title3)
                .foregroundColor(.secondary)
            Text("支持 Ollama、LM Studio 和 OpenRouter")
                .font(.caption)
                .foregroundColor(Color.gray.opacity(0.5))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
