import SwiftUI
import Combine

final class SettingsViewModel: ObservableObject {
    var aiProviderService: AIProviderService
    @Published var selectedProviderType: AIProviderType = .ollama
    @Published var availableModels: [String] = []
    @Published var isLoadingModels = false

    var editingProvider: AIProviderConfig?

    init(aiProviderService: AIProviderService) {
        self.aiProviderService = aiProviderService
    }

    @MainActor
    func loadModels(for provider: AIProviderConfig) async {
        isLoadingModels = true
        defer { isLoadingModels = false }

        do {
            availableModels = try await aiProviderService.listModels(for: provider)
        } catch {
            availableModels = []
        }
    }

    func createNewProvider(type: AIProviderType) -> AIProviderConfig {
        AIProviderConfig(
            type: type,
            model: "",
            systemPrompt: defaultSystemPrompt(for: type),
            temperature: 0.9,
            topP: 0.8,
            topK: 40
        )
    }

    func saveProvider(_ config: AIProviderConfig) {
        if aiProviderService.providers.contains(where: { $0.id == config.id }) {
            aiProviderService.updateProvider(config)
        } else {
            aiProviderService.addProvider(config)
        }
    }

    func deleteProvider(_ config: AIProviderConfig) {
        aiProviderService.removeProvider(config)
    }

    func activateProvider(_ config: AIProviderConfig) {
        aiProviderService.setActiveProvider(config)
    }

    private func defaultSystemPrompt(for type: AIProviderType) -> String {
        "你是一位专业的提示词描述大师，善于根据用户给出的一个词或者一句话来描述一份专业的、符合用户给出条件的、可生成美好图像的提示词。提示词中包含有：\n1.用户给出的要求\n2.你根据用户给出的简单要求进行的再创作，让用户给出的要求能很好地与图像整体融为一体\n3.根据前面三点，确定视角，并设定最为恰当的光线\n4.最后生成的提示词使用英文\n5.结果中只有提示词"
    }
}
