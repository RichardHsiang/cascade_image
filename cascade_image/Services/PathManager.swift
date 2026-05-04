import Foundation

enum PathManagerError: Error {
    case missingResource(String)
}

final class PathManager {
    
    static let shared = PathManager()
    
    private init() {}
    
    private var resolvedProjectRoot: String? {
        let fm = FileManager.default
        let bundlePath = Bundle.main.bundlePath
        
        let candidates: [(String, String)] = [
            ("Bundle Contents/EmbeddedResources", "\(bundlePath)/Contents/EmbeddedResources"),
            ("Bundle Resources/EmbeddedResources", "\(Bundle.main.resourcePath ?? "")/EmbeddedResources"),
            ("Bundle root/EmbeddedResources", "\(bundlePath)/EmbeddedResources"),
            ("Sibling EmbeddedResources", "\(URL(fileURLWithPath: bundlePath).deletingLastPathComponent().path)/EmbeddedResources"),
            ("Dev fallback (../../)", "\(URL(fileURLWithPath: bundlePath).deletingLastPathComponent().deletingLastPathComponent().path)/EmbeddedResources"),
            ("CWD EmbeddedResources", "\(FileManager.default.currentDirectoryPath)/EmbeddedResources"),
        ]
        
        for (desc, path) in candidates {
            let resolved = (path as NSString).standardizingPath
            if fm.fileExists(atPath: resolved) {
                return resolved
            }
        }
        
        if let resourcePath = Bundle.main.resourcePath {
            let configPath = "\(resourcePath)/.project_root"
            if let content = try? String(contentsOfFile: configPath, encoding: .utf8) {
                let projectRoot = content.trimmingCharacters(in: .whitespacesAndNewlines)
                if fm.fileExists(atPath: "\(projectRoot)/EmbeddedResources") {
                    return projectRoot
                }
            }
        }
        
        var current = URL(fileURLWithPath: bundlePath)
        for _ in 0..<15 {
            current = current.deletingLastPathComponent()
            let testPath = "\(current.path)/EmbeddedResources"
            if fm.fileExists(atPath: testPath) {
                return current.path
            }
            if current.path == "/" { break }
        }
        
        return nil
    }
    
    var bundlePath: String {
        Bundle.main.bundlePath
    }
    
    var comfyUIPath: String {
        if let root = resolvedProjectRoot {
            let candidate = "\(root)/ComfyUI"
            if FileManager.default.fileExists(atPath: candidate) {
                return candidate
            }
        }
        guard let resourcePath = Bundle.main.resourcePath else { return "" }
        return "\(resourcePath)/ComfyUI"
    }
    
    var pythonExecutablePath: String {
        if let root = resolvedProjectRoot {
            let embeddedPath = "\(root)/Python/bin/python3"
            if FileManager.default.fileExists(atPath: embeddedPath) {
                return embeddedPath
            }
        }

        let resourcePath = Bundle.main.resourcePath ?? ""
        let bundlePython = "\(resourcePath)/Python/bin/python3"
        if FileManager.default.fileExists(atPath: bundlePython) {
            return bundlePython
        }

        return ""
    }
    
    var pythonHomePath: String {
        if let root = resolvedProjectRoot {
            let embeddedHome = "\(root)/Python"
            if FileManager.default.fileExists(atPath: "\(embeddedHome)/bin/python3") {
                return embeddedHome
            }
        }
        let resourcePath = Bundle.main.resourcePath ?? ""
        let bundleHome = "\(resourcePath)/Python"
        if FileManager.default.fileExists(atPath: "\(bundleHome)/bin/python3") {
            return bundleHome
        }
        return ""
    }
    
    var pythonSitePackagesPath: String {
        if let root = resolvedProjectRoot {
            let embeddedBase = "\(root)/Python"
            if FileManager.default.fileExists(atPath: embeddedBase) {
                let libDir = "\(embeddedBase)/lib"
                if let contents = try? FileManager.default.contentsOfDirectory(atPath: libDir) {
                    for dir in contents where dir.hasPrefix("python") {
                        let sp = "\(libDir)/\(dir)/site-packages"
                        if FileManager.default.fileExists(atPath: sp) {
                            return sp
                        }
                    }
                }
            }
        }
        
        let resourcePath = Bundle.main.resourcePath ?? ""
        let bundleLibDir = "\(resourcePath)/Python/lib"
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: bundleLibDir) {
            for dir in contents where dir.hasPrefix("python") {
                let sp = "\(bundleLibDir)/\(dir)/site-packages"
                if FileManager.default.fileExists(atPath: sp) {
                    return sp
                }
            }
        }
        
        return "\(resourcePath)/Python/lib/python3.12/site-packages"
    }
    
    var pythonEnvironment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = pythonHomePath
        if !home.isEmpty {
            env["PYTHONHOME"] = home
        }
        
        var pythonPaths: [String] = []
        
        pythonPaths.append(pythonSitePackagesPath)
        pythonPaths.append(comfyUIPath)
        
        let resourcePath = Bundle.main.resourcePath ?? ""
        let stdLibPath = "\(resourcePath)/Python/lib/python3.12"
        pythonPaths.append(stdLibPath)
        pythonPaths.append("\(stdLibPath)/lib-dynload")
        
        if let existingPath = env["PYTHONPATH"], !existingPath.isEmpty {
            pythonPaths.append(existingPath)
        }
        
        env["PYTHONPATH"] = pythonPaths.joined(separator: ":")
        env["PYTORCH_ENABLE_MPS_FALLBACK"] = "1"
        return env
    }

    var customNodesPath: String {
        "\(comfyUIPath)/custom_nodes"
    }

    var webUIPath: String {
        "\(comfyUIPath)/web"
    }
    
    var userDataPath: String {
        let appSupport = NSSearchPathForDirectoriesInDomains(.applicationSupportDirectory, .userDomainMask, true).first!
        return "\(appSupport)/cascade_image"
    }
    
    var modelsPath: URL {
        URL(fileURLWithPath: "\(userDataPath)/models")
    }
    
    var outputPath: URL {
        URL(fileURLWithPath: "\(userDataPath)/output")
    }
    
    var inputPath: URL {
        URL(fileURLWithPath: "\(userDataPath)/input")
    }
    
    var tempPath: URL {
        URL(fileURLWithPath: "\(userDataPath)/temp")
    }
    
    var workflowsPath: URL {
        URL(fileURLWithPath: "\(userDataPath)/workflows")
    }
    
    var configPath: URL {
        URL(fileURLWithPath: "\(userDataPath)/config")
    }
    
    var checkpointsPath: URL {
        modelsPath.appendingPathComponent("checkpoints")
    }
    
    var vaePath: URL {
        modelsPath.appendingPathComponent("vae")
    }
    
    var lorasPath: URL {
        modelsPath.appendingPathComponent("loras")
    }
    
    var upscaleModelsPath: URL {
        modelsPath.appendingPathComponent("upscale_models")
    }
    
    var embeddingsPath: URL {
        modelsPath.appendingPathComponent("embeddings")
    }
    
    var controlNetPath: URL {
        modelsPath.appendingPathComponent("controlnet")
    }
    
    func availableDiskSpace() -> Int64? {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfFileSystem(forPath: userDataPath),
              let free = attrs[.systemFreeSize] as? Int64 else {
            return nil
        }
        return free
    }
    
    func initializeUserDirectories() throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: userDataPath) {
            try fm.createDirectory(atPath: userDataPath, withIntermediateDirectories: true)
        }
        
        let allPaths = [
            modelsPath, outputPath, inputPath, tempPath,
            workflowsPath, configPath,
            checkpointsPath, vaePath, lorasPath,
            upscaleModelsPath, embeddingsPath, controlNetPath
        ]
        
        for url in allPaths {
            if !fm.fileExists(atPath: url.path) {
                try fm.createDirectory(at: url, withIntermediateDirectories: true)
            }
        }
    }
    
    func validateBundleResources() throws {
        let fm = FileManager.default
        
        if !fm.fileExists(atPath: comfyUIPath) {
            throw PathManagerError.missingResource("ComfyUI core not found at \(comfyUIPath)")
        }
        if !fm.fileExists(atPath: "\(comfyUIPath)/main.py") {
            throw PathManagerError.missingResource("ComfyUI main.py not found")
        }
        if !fm.fileExists(atPath: pythonExecutablePath) {
            throw PathManagerError.missingResource("Python not found at \(pythonExecutablePath)")
        }
    }
    
    func writeExtraModelPathsYAML() throws {
        var yaml = "cascade_image:\n"
        for category in ModelManager.modelCategories {
            yaml += "  \(category): \(modelsPath.path)/\(category)\n"
        }
        
        try yaml.write(toFile: "\(userDataPath)/config/extra_model_paths.yaml", atomically: true, encoding: .utf8)
    }
    
    func areUserDirectoriesInitialized() -> Bool {
        let fm = FileManager.default
        let requiredPaths = [modelsPath, outputPath, inputPath, tempPath]
        return requiredPaths.allSatisfy { fm.fileExists(atPath: $0.path) }
    }
}
