import Foundation
import Combine
import AppKit

struct DependencyInfo: Identifiable {
    let id: String
    let name: String
    let description: String
    let installGuide: String
    let autoInstallable: Bool
    let installAction: String
    let checkPath: String?
    let checkCommand: String?
    let downloadURL: String?

    var isInstalled: Bool {
        if let path = checkPath {
            return FileManager.default.fileExists(atPath: path)
        }
        if let cmd = checkCommand {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = ["bash", "-c", "which \(cmd) 2>/dev/null"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            do {
                try process.run()
                process.waitUntilExit()
                return process.terminationStatus == 0
            } catch {
                return false
            }
        }
        return false
    }
}

final class DependencyChecker: ObservableObject {
    static let shared = DependencyChecker()

    @Published var dependencies: [DependencyInfo] = []
    @Published var isChecking = false
    @Published var missingDependencies: [DependencyInfo] = []

    @Published var systemCompatibilityMessage: String?
    @Published var isSystemCompatible: Bool = true

    private let optionalDependencies: [DependencyInfo] = [
        DependencyInfo(
            id: "ollama",
            name: "Ollama (可选)",
            description: "AI 提示词生成所需的本地大语言模型服务",
            installGuide: "请从 Ollama 官网下载安装，或使用 brew install ollama",
            autoInstallable: false,
            installAction: "访问官网下载",
            checkPath: "/usr/local/bin/ollama",
            checkCommand: "ollama",
            downloadURL: "https://ollama.com/download"
        ),
    ]

    private init() {}

    @MainActor
    func checkDependencies() {
        isChecking = true

        let osVersion = ProcessInfo.processInfo.operatingSystemVersion

        if osVersion.majorVersion < 13 || (osVersion.majorVersion == 13 && osVersion.minorVersion < 5) {
            isSystemCompatible = false
            systemCompatibilityMessage = "需要 macOS 13.5 或更高版本"
        } else {
            isSystemCompatible = true
            systemCompatibilityMessage = nil
        }

        dependencies = optionalDependencies
        missingDependencies = optionalDependencies.filter { !$0.isInstalled }

        isChecking = false
    }

    @MainActor
    func installDependency(_ dep: DependencyInfo) async -> Bool {
        if let url = dep.downloadURL {
            NSWorkspace.shared.open(URL(string: url)!)
        }
        return false
    }

    @MainActor
    func recheck() {
        checkSystemCompatibility()
        missingDependencies = optionalDependencies.filter { !$0.isInstalled }
    }

    private func checkSystemCompatibility() {
        let osVersion = ProcessInfo.processInfo.operatingSystemVersion

        if osVersion.majorVersion < 13 || (osVersion.majorVersion == 13 && osVersion.minorVersion < 5) {
            isSystemCompatible = false
            systemCompatibilityMessage = "需要 macOS 13.5 或更高版本"
        } else {
            isSystemCompatible = true
            systemCompatibilityMessage = nil
        }
    }

    func getSystemInfo() -> SystemInfo {
        let osVersion = ProcessInfo.processInfo.operatingSystemVersion
        let versionString = "\(osVersion.majorVersion).\(osVersion.minorVersion).\(osVersion.patchVersion)"

        #if arch(arm64)
        let architecture = "arm64"
        #elseif arch(x86_64)
        let architecture = "x86_64"
        #else
        let architecture = "unknown"
        #endif

        let physicalMemory = ProcessInfo.processInfo.physicalMemory

        var availableDiskSpace: Int64 = 0
        let pathManager = PathManager.shared
        let fileManager = FileManager.default

        do {
            let attributes = try fileManager.attributesOfFileSystem(forPath: pathManager.userDataPath)
            if let freeSpace = attributes[.systemFreeSize] as? Int64 {
                availableDiskSpace = freeSpace
            }
        } catch {}

        return SystemInfo(
            osVersion: versionString,
            architecture: architecture,
            availableDiskSpace: availableDiskSpace,
            totalMemory: Int64(physicalMemory)
        )
    }

    func getDiagnosticInfo() -> String {
        var info = "=== 系统信息 ===\n\n"

        let systemInfo = getSystemInfo()
        info += "操作系统: macOS \(systemInfo.osVersion)\n"
        info += "架构: \(systemInfo.architecture)\n"
        info += "内存: \(String(format: "%.1f GB", Double(systemInfo.totalMemory) / 1_073_741_824.0))\n"
        info += "可用磁盘空间: \(String(format: "%.1f GB", Double(systemInfo.availableDiskSpace) / 1_073_741_824.0))\n"
        info += "\n"

        info += "=== 可选依赖 ===\n\n"
        for dep in optionalDependencies {
            info += "[\(dep.isInstalled ? "✓" : "✗")] \(dep.name)\n"
            info += "   描述: \(dep.description)\n"
            if !dep.isInstalled {
                info += "   安装指南: \(dep.installGuide)\n"
            }
            info += "\n"
        }

        return info
    }
}

struct SystemInfo {
    let osVersion: String
    let architecture: String
    let availableDiskSpace: Int64
    let totalMemory: Int64
}
