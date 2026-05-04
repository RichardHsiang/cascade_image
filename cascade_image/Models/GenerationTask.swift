import Foundation

enum GenerationState: Equatable {
    case idle
    case startingServer
    case generatingPrompt
    case submittingWorkflow
    case executing(progress: Double, currentNode: String)
    case completed
    case failed(String)

    var isProcessing: Bool {
        switch self {
        case .idle, .completed: return false
        default: return true
        }
    }

    var displayText: String {
        switch self {
        case .idle: return "就绪"
        case .startingServer: return "正在启动 ComfyUI 服务器..."
        case .generatingPrompt: return "正在生成提示词..."
        case .submittingWorkflow: return "正在提交工作流..."
        case .executing(let progress, let node): return String(format: "生成中 %.0f%% - %@", progress * 100, node)
        case .completed: return "生成完成"
        case .failed(let error): return "失败：\(error)"
        }
    }
}

struct GenerationRequest {
    let userPrompt: String
    let workflowType: WorkflowType
    let width: Int
    let height: Int
    let seed: Int
    let stageCSteps: Int
    let stageBSteps: Int
    let stageCCfg: Double
    let stageBCfg: Double
    let samplerName: String
    let scheduler: String
    let negativePrompt: String
    let batchSize: Int
    let compression: Int
}

extension GenerationRequest {
    static var `default`: GenerationRequest {
        GenerationRequest(
            userPrompt: "",
            workflowType: .sd15,
            width: 512,
            height: 512,
            seed: Int.random(in: 0..<999999999),
            stageCSteps: 20,
            stageBSteps: 10,
            stageCCfg: 8.0,
            stageBCfg: 1.1,
            samplerName: "dpmpp_2m",
            scheduler: "karras",
            negativePrompt: "text, watermark",
            batchSize: 1,
            compression: 42
        )
    }
}
