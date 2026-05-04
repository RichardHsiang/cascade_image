import Foundation

enum AIProviderType: String, CaseIterable, Codable, Identifiable {
    case ollama = "ollama"
    case lmStudio = "lmstudio"
    case openRouter = "openrouter"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .ollama: return "Ollama"
        case .lmStudio: return "LM Studio"
        case .openRouter: return "OpenRouter"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .ollama: return "http://127.0.0.1:11434"
        case .lmStudio: return "http://127.0.0.1:1234"
        case .openRouter: return "https://openrouter.ai/api/v1"
        }
    }

    var iconName: String {
        switch self {
        case .ollama: return "cpu"
        case .lmStudio: return "desktopcomputer"
        case .openRouter: return "network"
        }
    }

    var isAvailable: Bool {
        switch self {
        case .ollama: return true
        case .lmStudio: return true
        case .openRouter: return true
        }
    }

    var requiresAPIKey: Bool {
        switch self {
        case .ollama: return false
        case .lmStudio: return false
        case .openRouter: return true
        }
    }
}

struct AIProviderConfig: Codable, Identifiable {
    var id = UUID()
    var type: AIProviderType
    var baseURL: String
    var model: String
    var apiKey: String?
    var systemPrompt: String
    var temperature: Double
    var topP: Double
    var topK: Int
    var isActive: Bool

    init(type: AIProviderType,
         baseURL: String? = nil,
         model: String = "",
         apiKey: String? = nil,
         systemPrompt: String = "",
         temperature: Double = 0.9,
         topP: Double = 0.8,
         topK: Int = 40,
         isActive: Bool = false) {
        self.type = type
        self.baseURL = baseURL ?? type.defaultBaseURL
        self.model = model
        self.apiKey = apiKey
        self.systemPrompt = systemPrompt
        self.temperature = temperature
        self.topP = topP
        self.topK = topK
        self.isActive = isActive
    }

    static var defaultOllama: AIProviderConfig {
        AIProviderConfig(
            type: .ollama,
            model: "gemma4:e4b",
            systemPrompt: "你是一位专业的图像提示词描述专家。根据用户给出的内容要求，生成一份详细的英文图像生成提示词。\n\n规则：\n1. 准确描述用户要求的主体、场景、动作和细节\n2. 只描述「画什么」，不要描述「怎么画」（不要包含画风、光影、色调、镜头角度等风格词汇）\n3. 使用具体、生动的视觉描述词\n4. 结果只输出提示词本身，不要任何解释或额外文字\n5. 全部使用英文",
            temperature: 0.9,
            topP: 0.8,
            topK: 40,
            isActive: true
        )
    }
}

protocol AIProviderProtocol {
    var config: AIProviderConfig { get }
    func generatePrompt(from userPrompt: String) async throws -> String
    func listModels() async throws -> [String]
}

enum AIProviderError: LocalizedError {
    case connectionFailed(String)
    case invalidResponse
    case modelNotFound(String)
    case apiKeyRequired
    case generationFailed(String)

    var errorDescription: String? {
        switch self {
        case .connectionFailed(let url): return "无法连接到 \(url)，请检查服务是否已启动"
        case .invalidResponse: return "收到了无效的响应"
        case .modelNotFound(let model): return "模型 \(model) 未找到"
        case .apiKeyRequired: return "此供应商需要 API Key"
        case .generationFailed(let reason): return "生成失败：\(reason)"
        }
    }
}
