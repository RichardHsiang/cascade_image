import Foundation
import SwiftUI

enum WorkflowType: String, CaseIterable, Codable, Identifiable {
    case sd15 = "sd15"
    case upscaleFast = "upscale_fast"
    case playground = "playground"
    case turbo = "turbo"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sd15: return "SD 1.5"
        case .upscaleFast: return "放大"
        case .playground: return "Playground"
        case .turbo: return "Turbo"
        }
    }

    var description: String {
        switch self {
        case .sd15: return "SD 1.5 经典模型，轻量快速"
        case .upscaleFast: return "SD 4x 快速放大，轻量高效"
        case .playground: return "Playground v2.5 高质量图像生成"
        case .turbo: return "SDXL Turbo 极速生成，1-2步即可出图"
        }
    }

    var isAvailable: Bool {
        switch self {
        case .sd15: return true
        case .upscaleFast: return true
        case .playground: return true
        case .turbo: return true
        }
    }

    var iconName: String {
        switch self {
        case .sd15: return "paintbrush"
        case .upscaleFast: return "bolt.fill"
        case .playground: return "sun.max.fill"
        case .turbo: return "bolt.fill"
        }
    }

    var minRamGB: Int {
        switch self {
        case .sd15: return 8
        case .upscaleFast: return 8
        case .playground: return 16
        case .turbo: return 8
        }
    }

    var recommendedRamGB: Int {
        switch self {
        case .sd15: return 16
        case .upscaleFast: return 16
        case .playground: return 32
        case .turbo: return 16
        }
    }

    var memoryNote: String {
        switch self {
        case .sd15: return "轻量模型，8GB 统一内存即可运行"
        case .upscaleFast: return "轻量放大模型，8GB 即可运行"
        case .playground: return "推荐 16GB+ 统一内存"
        case .turbo: return "轻量高速模型，8GB 即可运行"
        }
    }

    var hasStyleSelector: Bool {
        switch self {
        case .sd15: return true
        case .upscaleFast: return false
        case .playground: return true
        case .turbo: return true
        }
    }

    var hasPromptInput: Bool {
        switch self {
        case .sd15: return true
        case .upscaleFast: return false
        case .playground: return true
        case .turbo: return true
        }
    }
}

struct WorkflowParameter: Identifiable, Codable {
    let id: String
    let displayName: String
    var nodeID: String?
    var fieldName: String?
    let type: ParameterType
    let defaultValue: AnyCodable
    var range: ParameterRange?
    var options: [String]?
    let group: String

    enum ParameterType: String, Codable {
        case int
        case float
        case string
        case combo
        case boolean
        case image
    }
}

struct ParameterRange: Codable {
    let min: Double
    let max: Double
    let step: Double
}

struct AnyCodable: Codable, Equatable {
    let value: Any

    init(_ value: Any) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intVal = try? container.decode(Int.self) {
            value = intVal
        } else if let doubleVal = try? container.decode(Double.self) {
            value = doubleVal
        } else if let boolVal = try? container.decode(Bool.self) {
            value = boolVal
        } else if let stringVal = try? container.decode(String.self) {
            value = stringVal
        } else {
            value = ""
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if let intVal = value as? Int {
            try container.encode(intVal)
        } else if let doubleVal = value as? Double {
            try container.encode(doubleVal)
        } else if let boolVal = value as? Bool {
            try container.encode(boolVal)
        } else if let stringVal = value as? String {
            try container.encode(stringVal)
        } else {
            try container.encode(String(describing: value))
        }
    }

    static func == (lhs: AnyCodable, rhs: AnyCodable) -> Bool {
        String(describing: lhs.value) == String(describing: rhs.value)
    }

    var intValue: Int? { value as? Int }
    var doubleValue: Double? { value as? Double }
    var stringValue: String? { value as? String }
    var boolValue: Bool? { value as? Bool }
}

struct GeneratedImage: Identifiable {
    let id = UUID()
    let imageData: Data
    let prompt: String
    let workflowType: WorkflowType
    let createdAt: Date
    let parameters: [String: AnyCodable]

    var image: NSImage? {
        NSImage(data: imageData)
    }
}
