import Foundation
import Combine

final class AIProviderService: ObservableObject {
    @Published var providers: [AIProviderConfig] = []
    @Published var activeProvider: AIProviderConfig?

    private let userDefaults = UserDefaults.standard
    private let providersKey = "ai_providers_config"

    init() {
        loadProviders()
    }

    func loadProviders() {
        if let data = userDefaults.data(forKey: providersKey),
           let decoded = try? JSONDecoder().decode([AIProviderConfig].self, from: data) {
            providers = decoded
        } else {
            providers = [AIProviderConfig.defaultOllama]
            saveProviders()
        }
        activeProvider = providers.first { $0.isActive }
    }

    func saveProviders() {
        if let data = try? JSONEncoder().encode(providers) {
            userDefaults.set(data, forKey: providersKey)
        }
    }

    func setActiveProvider(_ config: AIProviderConfig) {
        providers = providers.map { p in
            var updated = p
            updated.isActive = p.id == config.id
            return updated
        }
        activeProvider = config
        saveProviders()
    }

    func addProvider(_ config: AIProviderConfig) {
        providers.append(config)
        saveProviders()
    }

    func removeProvider(_ config: AIProviderConfig) {
        providers.removeAll { $0.id == config.id }
        if activeProvider?.id == config.id {
            activeProvider = providers.first
        }
        saveProviders()
    }

    func updateProvider(_ config: AIProviderConfig) {
        if let index = providers.firstIndex(where: { $0.id == config.id }) {
            providers[index] = config
            if activeProvider?.id == config.id {
                activeProvider = config
            }
            saveProviders()
        }
    }

    func generatePrompt(from userPrompt: String) async throws -> String {
        guard let provider = activeProvider else {
            throw AIProviderError.connectionFailed("未配置 AI 供应商")
        }

        let service = makeProviderService(provider)
        return try await service.generatePrompt(from: userPrompt)
    }

    func listModels(for provider: AIProviderConfig) async throws -> [String] {
        let service = makeProviderService(provider)
        return try await service.listModels()
    }

    private func makeProviderService(_ config: AIProviderConfig) -> AIProviderProtocol {
        switch config.type {
        case .ollama: return OllamaProvider(config: config)
        case .lmStudio: return LMStudioProvider(config: config)
        case .openRouter: return OpenRouterProvider(config: config)
        }
    }
}

final class OllamaProvider: AIProviderProtocol {
    let config: AIProviderConfig

    init(config: AIProviderConfig) {
        self.config = config
    }

    func generatePrompt(from userPrompt: String) async throws -> String {
        let url = URL(string: "\(config.baseURL)/api/generate")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120

        let body: [String: Any] = [
            "model": config.model,
            "prompt": userPrompt,
            "system": config.systemPrompt,
            "stream": false,
            "options": [
                "temperature": config.temperature,
                "top_p": config.topP,
                "top_k": config.topK
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIProviderError.connectionFailed(config.baseURL)
        }

        if httpResponse.statusCode == 200 {
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let responseText = json["response"] as? String {
                return responseText.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            throw AIProviderError.invalidResponse
        } else {
            throw AIProviderError.connectionFailed(config.baseURL)
        }
    }

    func listModels() async throws -> [String] {
        let url = URL(string: "\(config.baseURL)/api/tags")!
        let (data, _) = try await URLSession.shared.data(from: url)

        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let models = json["models"] as? [[String: Any]] {
            return models.compactMap { $0["name"] as? String }
        }
        return []
    }
}

final class LMStudioProvider: AIProviderProtocol {
    let config: AIProviderConfig

    init(config: AIProviderConfig) {
        self.config = config
    }

    func generatePrompt(from userPrompt: String) async throws -> String {
        let url = URL(string: "\(config.baseURL)/v1/chat/completions")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120

        var messages: [[String: String]] = []
        if !config.systemPrompt.isEmpty {
            messages.append(["role": "system", "content": config.systemPrompt])
        }
        messages.append(["role": "user", "content": userPrompt])

        let body: [String: Any] = [
            "model": config.model,
            "messages": messages,
            "temperature": config.temperature,
            "top_p": config.topP,
            "stream": false
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIProviderError.connectionFailed(config.baseURL)
        }

        if httpResponse.statusCode == 200 {
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let choices = json["choices"] as? [[String: Any]],
               let firstChoice = choices.first,
               let message = firstChoice["message"] as? [String: Any],
               let content = message["content"] as? String {
                return content.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            throw AIProviderError.invalidResponse
        } else {
            throw AIProviderError.connectionFailed(config.baseURL)
        }
    }

    func listModels() async throws -> [String] {
        let url = URL(string: "\(config.baseURL)/v1/models")!
        let (data, _) = try await URLSession.shared.data(from: url)

        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let models = json["data"] as? [[String: Any]] {
            return models.compactMap { $0["id"] as? String }
        }
        return []
    }
}

final class OpenRouterProvider: AIProviderProtocol {
    let config: AIProviderConfig

    init(config: AIProviderConfig) {
        self.config = config
    }

    func generatePrompt(from userPrompt: String) async throws -> String {
        guard let apiKey = config.apiKey, !apiKey.isEmpty else {
            throw AIProviderError.apiKeyRequired
        }

        let url = URL(string: "\(config.baseURL)/chat/completions")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 120

        var messages: [[String: String]] = []
        if !config.systemPrompt.isEmpty {
            messages.append(["role": "system", "content": config.systemPrompt])
        }
        messages.append(["role": "user", "content": userPrompt])

        let body: [String: Any] = [
            "model": config.model,
            "messages": messages,
            "temperature": config.temperature,
            "top_p": config.topP,
            "stream": false
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIProviderError.connectionFailed(config.baseURL)
        }

        if httpResponse.statusCode == 200 {
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let choices = json["choices"] as? [[String: Any]],
               let firstChoice = choices.first,
               let message = firstChoice["message"] as? [String: Any],
               let content = message["content"] as? String {
                return content.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            throw AIProviderError.invalidResponse
        } else {
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let error = json["error"] as? [String: Any],
               let message = error["message"] as? String {
                throw AIProviderError.generationFailed(message)
            }
            throw AIProviderError.connectionFailed(config.baseURL)
        }
    }

    func listModels() async throws -> [String] {
        guard let apiKey = config.apiKey, !apiKey.isEmpty else {
            throw AIProviderError.apiKeyRequired
        }

        let url = URL(string: "\(config.baseURL)/models")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let (data, _) = try await URLSession.shared.data(for: request)

        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let models = json["data"] as? [[String: Any]] {
            return models.compactMap { $0["id"] as? String }
        }
        return []
    }
}
