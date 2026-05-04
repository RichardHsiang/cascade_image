import Foundation
import Combine

struct ModelRequirement: Identifiable, Codable {
    var id: String { filename }
    let filename: String
    let subdirectory: String
    let category: String
    let downloadURL: String
    let sizeBytes: Int64
    let sizeLabel: String
    let required: Bool

    var localPath: String {
        let base = ModelManager.modelBaseDirectory
        if subdirectory.isEmpty {
            return "\(base)/\(category)/\(filename)"
        } else {
            return "\(base)/\(category)/\(subdirectory)/\(filename)"
        }
    }

    var comfyuiRelativePath: String {
        if subdirectory.isEmpty {
            return "\(category)/\(filename)"
        } else {
            return "\(category)/\(subdirectory)/\(filename)"
        }
    }

    var isDownloaded: Bool {
        FileManager.default.fileExists(atPath: localPath)
    }
}

final class ModelManager: ObservableObject {
    static let shared = ModelManager()

    @Published var downloadProgress: [String: Double] = [:]
    @Published var isDownloading = false
    @Published var isPaused = false
    @Published var downloadStatus: String = ""
    @Published var currentDownloadingModel: String?
    @Published var downloadingModels: [ModelRequirement] = []
    private var downloadTask: Task<Void, Never>?
    private var activeURLSessionTask: URLSessionDownloadTask?
    
    private let downloadSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 7200
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let delegate = DownloadDelegate()
        return URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }()
    
    private var downloadDelegate: DownloadDelegate? {
        downloadSession.delegate as? DownloadDelegate
    }

    static var appSupportDirectory: String {
        let appSupport = NSSearchPathForDirectoriesInDomains(.applicationSupportDirectory, .userDomainMask, true).first!
        return "\(appSupport)/cascade_image"
    }

    static var modelBaseDirectory: String {
        return "\(appSupportDirectory)/models"
    }

    static let modelCategories = [
        "checkpoints",
        "clip",
        "vae",
        "loras",
        "unet",
        "controlnet",
        "embeddings",
        "upscale_models"
    ]

    let workflowRequirements: [WorkflowType: WorkflowModelInfo] = [
        .sd15: WorkflowModelInfo(
            minRamGB: 8,
            recommendedRamGB: 16,
            gpuMemoryNote: "轻量模型，8GB 统一内存即可运行",
            models: [
                ModelRequirement(filename: "majicmixRealistic_v7.safetensors",
                               subdirectory: "", category: "checkpoints",
                               downloadURL: "https://hf-mirror.com/stabilityai/stable-diffusion-xl-base-1.0/resolve/main/sd_xl_base_1.0.safetensors",
                               sizeBytes: 2_131_508_672, sizeLabel: "2 GB", required: true)
            ]
        )
    ]

    private init() {
        initializeModelDirectories()
    }

    func initializeModelDirectories() {
        let fm = FileManager.default
        let baseDir = ModelManager.modelBaseDirectory

        if !fm.fileExists(atPath: baseDir) {
            try? fm.createDirectory(atPath: baseDir, withIntermediateDirectories: true)
        }

        for category in ModelManager.modelCategories {
            let dir = "\(baseDir)/\(category)"
            if !fm.fileExists(atPath: dir) {
                try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            }
        }

        generateExtraModelPathsYaml()
    }

    func generateExtraModelPathsYaml() {
        let yamlPath = "\(ModelManager.appSupportDirectory)/extra_model_paths.yaml"
        let modelsDir = ModelManager.modelBaseDirectory

        var yaml = "cascade_image:\n"
        for category in ModelManager.modelCategories {
            yaml += "  \(category): \(modelsDir)/\(category)\n"
        }

        try? yaml.write(toFile: yamlPath, atomically: true, encoding: .utf8)
    }

    func requirements(for type: WorkflowType) -> WorkflowModelInfo? {
        workflowRequirements[type]
    }

    func missingModels(for type: WorkflowType) -> [ModelRequirement] {
        guard let info = workflowRequirements[type] else { return [] }
        return info.models.filter { !$0.isDownloaded }
    }

    func allModelsReady(for type: WorkflowType) -> Bool {
        guard let info = workflowRequirements[type] else { return false }
        return info.models.filter(\.required).allSatisfy(\.isDownloaded)
    }

    func totalDownloadSize(for type: WorkflowType) -> String {
        guard let info = workflowRequirements[type] else { return "未知" }
        let total = info.models.filter { !$0.isDownloaded }.reduce(Int64(0)) { $0 + $1.sizeBytes }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    func downloadMissingModels(for type: WorkflowType) async {
        let missing = missingModels(for: type).filter(\.required)
        guard !missing.isEmpty else { return }

        await cancelDownload()
        
        await MainActor.run {
            isDownloading = true
            isPaused = false
            downloadingModels = missing
            downloadStatus = "准备下载 \(missing.count) 个模型..."
        }
        
        downloadTask = Task {
            for model in missing {
                guard !Task.isCancelled else { break }
                await downloadModel(model)
            }
            
            await MainActor.run {
                isDownloading = false
                isPaused = false
                currentDownloadingModel = nil
                if !Task.isCancelled {
                    downloadStatus = "模型下载完成"
                }
            }
        }
    }
    
    @MainActor
    func cancelDownload() {
        activeURLSessionTask?.cancel()
        activeURLSessionTask = nil
        downloadTask?.cancel()
        downloadTask = nil
        isDownloading = false
        isPaused = false
        currentDownloadingModel = nil
        downloadStatus = "下载已取消"
        downloadingModels = []
    }
    
    @MainActor
    func pauseDownload() {
        guard isDownloading, !isPaused else { return }
        activeURLSessionTask?.suspend()
        isPaused = true
        downloadStatus = "下载已暂停"
    }
    
    @MainActor
    func resumeDownload() {
        guard isDownloading, isPaused else { return }
        activeURLSessionTask?.resume()
        isPaused = false
        downloadStatus = "继续下载中..."
    }

    private func downloadModel(_ model: ModelRequirement) async {
        let dir: String
        if model.subdirectory.isEmpty {
            dir = "\(ModelManager.modelBaseDirectory)/\(model.category)"
        } else {
            dir = "\(ModelManager.modelBaseDirectory)/\(model.category)/\(model.subdirectory)"
        }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        guard let url = URL(string: model.downloadURL) else { return }

        await MainActor.run {
            downloadProgress[model.filename] = 0
            currentDownloadingModel = model.filename
            downloadStatus = "正在下载: \(model.filename)"
        }

        var retryCount = 0
        let maxRetries = 3

        while retryCount < maxRetries && !Task.isCancelled {
            do {
                try await performDownload(url: url, to: "", finalPath: "", model: model)
                return
            } catch {
                let currentRetry = retryCount + 1
                retryCount = currentRetry
                if currentRetry < maxRetries && !Task.isCancelled {
                    let retryNum = currentRetry
                    await MainActor.run {
                        downloadProgress[model.filename] = -1
                        downloadStatus = "下载失败，重试中 (\(retryNum)/\(maxRetries))..."
                    }
                    try? await Task.sleep(nanoseconds: UInt64(currentRetry) * 2_000_000_000)
                }
            }
        }
        
        await MainActor.run { downloadProgress[model.filename] = -1 }
    }
    
    private func performDownload(url: URL, to tempPath: String, finalPath destPath: String, model: ModelRequirement) async throws {
        let request = URLRequest(url: url, timeoutInterval: 120)
        
        guard let delegate = downloadDelegate else {
            throw URLError(.cannotFindHost)
        }
        
        try await withCheckedThrowingContinuation { continuation in
            delegate.currentModel = model
            delegate.completionHandler = { result in
                switch result {
                case .success:
                    continuation.resume()
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            
            let task = downloadSession.downloadTask(with: request)
            activeURLSessionTask = task
            task.resume()
        }
        
        activeURLSessionTask = nil
        await MainActor.run { downloadProgress[model.filename] = 1.0 }
    }
}

struct WorkflowModelInfo {
    let minRamGB: Int
    let recommendedRamGB: Int
    let gpuMemoryNote: String
    let models: [ModelRequirement]
}

final class DownloadDelegate: NSObject, URLSessionDownloadDelegate {
    var currentModel: ModelRequirement?
    var completionHandler: ((Result<Void, Error>) -> Void)?
    
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let model = currentModel, let handler = completionHandler else { return }
        completionHandler = nil
        
        let destPath = model.localPath
        
        do {
            if FileManager.default.fileExists(atPath: destPath) {
                try FileManager.default.removeItem(atPath: destPath)
            }
            try FileManager.default.moveItem(at: location, to: URL(fileURLWithPath: destPath))
            handler(.success(()))
        } catch {
            handler(.failure(error))
        }
    }
    
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let manager = ModelManager.shared
        guard let model = currentModel else { return }
        
        let progress = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0
        
        Task { @MainActor in
            manager.downloadProgress[model.filename] = min(progress, 0.99)
            
            let downloadedMB = Double(totalBytesWritten) / 1048576
            let totalMB = Double(totalBytesExpectedToWrite) / 1048576
            if totalMB > 0 {
                manager.downloadStatus = String(format: "%.1f MB / %.1f MB (%.0f%%)", downloadedMB, totalMB, progress * 100)
            }
        }
    }
    
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            let handler = completionHandler
            completionHandler = nil
            handler?(.failure(error))
        }
    }
}
