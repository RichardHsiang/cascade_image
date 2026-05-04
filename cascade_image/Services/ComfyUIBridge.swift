import Foundation
import Combine
import AppKit

final class ComfyUIBridge: ObservableObject {
    @Published var isServerRunning = false
    var serverPort: Int = 8188
    var baseURL: String { "http://127.0.0.1:\(serverPort)" }

    private var serverProcess: Process?
    private var webSocketTask: URLSessionWebSocketTask?
    private var clientId: String = UUID().uuidString
    private var wsCurrentProgress: Double = 0
    private var wsCurrentNode: String = ""
    
    private var restartAttemptCount: Int = 0
    private let maxRestartAttempts: Int = 2
    private var lastSubmittedWorkflow: [String: Any]?
    private var crashLogPath: String { pathManager.userDataPath + "/logs/crash_logs.log" }

    var isServerProcessAlive: Bool {
        guard let process = serverProcess else { return false }
        let alive = process.isRunning
        if !alive {
            print("⚠️ Server process detected as not alive, auto-marking server stopped")
            markServerStopped()
            logCrashDetails(reason: "Process terminated unexpectedly")
        }
        return alive
    }
    
    // Use PathManager for all path resolution
    private let pathManager = PathManager.shared

    enum ComfyUIError: LocalizedError, Equatable {
        case serverNotRunning
        case connectionFailed
        case connectionFailedWithLog(log: String)
        case invalidWorkflow
        case executionFailed(String)
        case timeout

        static func == (lhs: ComfyUIError, rhs: ComfyUIError) -> Bool {
            switch (lhs, rhs) {
            case (.serverNotRunning, .serverNotRunning): return true
            case (.connectionFailed, .connectionFailed): return true
            case (.connectionFailedWithLog, .connectionFailedWithLog): return true
            case (.invalidWorkflow, .invalidWorkflow): return true
            case (let .executionFailed(l), let .executionFailed(r)): return l == r
            case (.timeout, .timeout): return true
            default: return false
            }
        }

        var errorDescription: String? {
            switch self {
            case .serverNotRunning: return "ComfyUI 服务器未运行"
            case .connectionFailed: return "无法连接到 ComfyUI 服务器"
            case .connectionFailedWithLog(let log): return "ComfyUI 服务器启动失败，日志：\n\(log)"
            case .invalidWorkflow: return "无效的工作流"
            case .executionFailed(let msg): return "执行失败：\(msg)"
            case .timeout: return "操作超时"
            }
        }
    }
    @MainActor
    func startServer() async throws {
        if isServerRunning {
            if await checkServerStatus() { return }
            stopServer()
        }

        print("📋 [Step 1/5] Validating embedded resources...")
        try pathManager.validateBundleResources()
        print("✅ [Step 1/5] Resource validation complete")

        print("📁 [Step 2/5] Initializing user directories...")
        // Ensure user directories are initialized
        try pathManager.initializeUserDirectories()
        print("✅ [Step 2/5] Directories initialized")

        print("📝 [Step 3/5] Checking model paths config...")
        // Generate extra_model_paths.yaml if needed
        let extraModelPathsFile = pathManager.configPath.appendingPathComponent("extra_model_paths.yaml")
        if !FileManager.default.fileExists(atPath: extraModelPathsFile.path) {
            try pathManager.writeExtraModelPathsYAML()
        }
        print("✅ [Step 3/5] Model paths ready")

        print("🧹 [Step 4/5] Finding available port...")
        // Dynamic port allocation with fallback
        let basePort = serverPort
        var actualPort = basePort
        var portFound = false

        let portCandidates = Array(basePort...basePort+10)  // Try up to 10 alternative ports

        for candidatePort in portCandidates {
            print("� Checking port \(candidatePort)...")
            
            // Clean this specific port
            await killProcessOnPort(candidatePort)
            
            // Short wait
            try? await Task.sleep(nanoseconds: 500_000_000)  // 500ms
            
            // Check if free
            let isFree = await checkPortAvailabilityQuick(candidatePort)
            if isFree {
                actualPort = candidatePort
                portFound = true
                
                if candidatePort != basePort {
                    print("⚠️ Port \(basePort) is busy, using alternative port \(candidatePort)")
                } else {
                    print("✅ Port \(basePort) is available")
                }
                break
            }
            
            print("⚠️ Port \(candidatePort) is occupied, trying next...")
        }

        if !portFound {
            print("⚠️ All ports in range \(basePort)-\(basePort+10) are busy, using \(basePort+10) anyway")
            actualPort = basePort + 10
        }

        // Update the actual port being used
        if actualPort != serverPort {
            print("🔄 Switching from port \(serverPort) to port \(actualPort)")
            serverPort = actualPort
        }
        print("✅ [Step 4/5] Port selected: \(serverPort)")

        // Use PathManager for all paths
        let comfyUIPath = pathManager.comfyUIPath
        let pythonPath = pathManager.pythonExecutablePath
        let userDir = pathManager.userDataPath
        let outputDir = pathManager.outputPath.path
        let inputDir = pathManager.inputPath.path
        let tempDir = pathManager.tempPath.path
        
        print(String(repeating: "=", count: 60))
        print("🚀 Starting ComfyUI Server")
        print(String(repeating: "-", count: 40))
        print("📌 Python: \(pythonPath)")
        print("📌 ComfyUI: \(comfyUIPath)")
        print("📌 User Dir: \(userDir)")
        print(String(repeating: "=", count: 60))

        print("🚀 [Step 5/5] Launching ComfyUI Server process...")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: pythonPath)
        process.arguments = [
            "\(comfyUIPath)/main.py",
            "--port", "\(serverPort)",
            "--listen", "127.0.0.1",
            "--user-directory", userDir,
            "--output-directory", outputDir,
            "--input-directory", inputDir,
            "--temp-directory", tempDir,
            "--extra-model-paths-config", extraModelPathsFile.path,
            "--force-fp32",
            "--fp32-vae",
            "--fp32-unet"
        ]

        // Set Python environment variables using PathManager
        var environment = pathManager.pythonEnvironment
        environment["COMFYUI_PATH"] = comfyUIPath
        environment["PYTORCH_ENABLE_MPS_FALLBACK"] = "1"
        environment["FORCE_FP32"] = "1"
        // CRITICAL: Completely disable bf16 to prevent NaN values on MPS
        environment["PYTORCH_MPS_DISABLE_BF16"] = "1"
        environment["TORCH_FORCE_NO_BF16"] = "1"
        process.environment = environment

        process.currentDirectoryURL = URL(fileURLWithPath: comfyUIPath)

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        print("▶️ Executing: \(pythonPath) \(comfyUIPath)/main.py")
        try process.run()
        serverProcess = process
        print("✅ Process launched (PID: \(process.processIdentifier))")

        // Monitor process for crashes (continuous monitoring, not just startup)
        Task { [weak self] in
            // Initial startup monitoring (5 seconds)
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if let self = self, self.serverProcess?.isRunning == false && self.isServerRunning {
                print("⚠️ Server process terminated unexpectedly during startup")
                self.isServerRunning = false
                return
            }

            // Continuous monitoring (check every 10 seconds)
            while let self = self, self.isServerRunning {
                try? await Task.sleep(nanoseconds: 10_000_000_000)  // 10 seconds

                guard let process = self.serverProcess else {
                    print("⚠️ Server process handle is nil")
                    break
                }

                if !process.isRunning {
                    print("💥 Server process died unexpectedly during operation!")
                    print("   Process ID was: \(process.processIdentifier)")
                    print("   Exit code: \(process.terminationStatus)")
                    self.isServerRunning = false
                    self.markServerStopped()
                    self.logCrashDetails(reason: "Process terminated during workflow execution")
                    break
                }
            }
        }

        let logDir = pathManager.userDataPath + "/logs"
        try? FileManager.default.createDirectory(atPath: logDir, withIntermediateDirectories: true)
        let logPath = "\(logDir)/comfyui_server.log"
        FileManager.default.createFile(atPath: logPath, contents: nil)
        if let logHandle = FileHandle(forWritingAtPath: logPath) {
            logHandle.seekToEndOfFile()
            outPipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if !data.isEmpty {
                    logHandle.write(data)
                }
            }
            errPipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if !data.isEmpty {
                    logHandle.write(data)
                }
            }
        } else {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
        }

        print("⏳ [Step 5/5] Waiting for server to be ready (timeout: 180s)...")
        try await waitForServerReady(timeout: 180)
        print("✅ [Step 5/5] Server is ready!")
        
        // Double-check process is still running
        if serverProcess?.isRunning == false {
            throw ComfyUIError.serverNotRunning
        }
        
        isServerRunning = true
    }

    func stopServer() {
        print("🛑 Stopping ComfyUI server...")
        disconnectWebSocket()
        
        if let process = serverProcess {
            process.terminate()
            
            // Wait for graceful termination
            let deadline = Date().addingTimeInterval(3)
            while process.isRunning && Date() < deadline {
                Thread.sleep(forTimeInterval: 0.1)
            }
            
            // Force kill if still running
            if process.isRunning {
                print("⚠️ Force killing server process...")
                process.interrupt()
                Thread.sleep(forTimeInterval: 0.5)
                
                // Last resort: kill -9
                if process.isRunning {
                    let killProcess = Process()
                    killProcess.executableURL = URL(fileURLWithPath: "/bin/kill")
                    killProcess.arguments = ["-9", "\(process.processIdentifier)"]
                    try? killProcess.run()
                    killProcess.waitUntilExit()
                }
            }
            
            serverProcess = nil
            print("✅ Server process terminated")
        }

        isServerRunning = false
    }
    
    @MainActor
    func restartServer() async throws -> Bool {
        guard restartAttemptCount < maxRestartAttempts else {
            print("❌ Maximum restart attempts (\(maxRestartAttempts)) reached")
            return false
        }
        
        restartAttemptCount += 1
        print("🔄 Restarting server (attempt \(restartAttemptCount)/\(maxRestartAttempts))...")
        
        logCrashDetails(reason: "Manual restart attempt #\(restartAttemptCount)")

        stopServer()

        // CRITICAL: Wait for port to fully release (TCP TIME_WAIT can last up to 30s on macOS)
        print("⏳ Waiting for port release after server stop...")
        try await Task.sleep(nanoseconds: 8_000_000_000)  // 8 seconds

        // Aggressive multi-round port cleanup
        print("🧹 Performing aggressive port cleanup...")
        for cleanupRound in 1...3 {
            print("  → Cleanup round \(cleanupRound)/3")
            await killProcessOnPort(serverPort)

            // Check if port is actually free
            let isFree = await checkPortAvailabilityQuick(serverPort)
            if isFree {
                print("✅ Port \(serverPort) is now free")
                break
            }

            // Wait between rounds
            if cleanupRound < 3 {
                print("  ⏳ Waiting 3 seconds before next cleanup...")
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
        
        do {
            try await startServer()
            print("✅ Server restarted successfully (attempt \(restartAttemptCount)/\(maxRestartAttempts))")
            return true
        } catch {
            print("❌ Server restart failed: \(error.localizedDescription)")
            throw error
        }
    }
    
    func resetRestartCounter() {
        restartAttemptCount = 0
        print("🔄 Restart counter reset")
    }
    
    private func killProcessOnPort(_ port: Int) async {
        print("🧹 Starting port cleanup for port \(port)...")

        // Method 1: Use lsof to find and kill processes (primary method)
        await killProcessesUsingLsof(port)

        // Method 2: Quick check if port is free
        let isFree = await checkPortAvailabilityQuick(port)
        if !isFree {
            // Only use fuser if lsof didn't fully clean up (with timeout)
            await killProcessesUsingFuserWithTimeout(port)
        }

        print("✅ Port cleanup completed for port \(port)")
    }
    
    private func killProcessesUsingLsof(_ port: Int) async {
        let killProcess = Process()
        // CRITICAL FIX: lsof is in /usr/sbin on macOS, not /usr/bin
        killProcess.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        killProcess.arguments = ["-ti:\(port)"]

        let pipe = Pipe()
        killProcess.standardOutput = pipe
        killProcess.standardError = FileHandle.nullDevice

        do {
            try killProcess.run()
            killProcess.waitUntilExit()

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !output.isEmpty {
                let pids = output.components(separatedBy: "\n").filter { !$0.isEmpty }
                print("🔍 Found \(pids.count) process(es) on port \(port): \(pids.joined(separator: ", "))")

                for pid in pids {
                    await forceKillProcess(pid, port: port)
                }

                // Reduced wait time from 5s to 2s
                print("⏳ Waiting 2 seconds for TCP state cleanup...")
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            } else {
                print("✅ No processes found on port \(port) via lsof")
            }
        } catch {
            print("⚠️ lsof method failed: \(error.localizedDescription)")
        }
    }

    private func killProcessesUsingFuserWithTimeout(_ port: Int) async {
        let fuserProcess = Process()
        fuserProcess.executableURL = URL(fileURLWithPath: "/usr/bin/fuser")
        fuserProcess.arguments = ["-k", "-9", "\(port)/tcp"]

        let pipe = Pipe()
        let errorPipe = Pipe()
        fuserProcess.standardOutput = pipe
        fuserProcess.standardError = errorPipe

        do {
            try fuserProcess.run()

            // Add timeout to prevent hanging (3 seconds max)
            let deadline = Date().addingTimeInterval(3.0)
            while fuserProcess.isRunning && Date() < deadline {
                try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
            }

            if fuserProcess.isRunning {
                print("⚠️ fuser timed out, terminating...")
                fuserProcess.terminate()
                return
            }

            // Check stderr for errors/help text
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            if let errorOutput = String(data: errorData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !errorOutput.isEmpty {
                if errorOutput.contains("fuser:") || errorOutput.contains("usage") ||
                   errorOutput.contains("options") || errorOutput.contains("-c") {
                    print("ℹ️ fuser not supported on this macOS version (ignoring)")
                    return
                }
            }

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !output.isEmpty {
                let isNumericPID = output.allSatisfy { $0.isWhitespace || $0.isNumber }
                if isNumericPID && !output.contains("fuser") && !output.contains("-") {
                    print("🔧 fuser killed PIDs on port \(port): \(output)")
                }
            } else {
                print("✅ No processes found via fuser on port \(port)")
            }
        } catch {
            print("ℹ️ fuser not available (this is normal)")
        }
    }

    private func checkPortAvailabilityQuick(_ port: Int) async -> Bool {
        // Quick lsof check with 1 second timeout (ultra-fast)
        let lsofProcess = Process()
        lsofProcess.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        lsofProcess.arguments = ["-ti:\(port)"]

        let pipe = Pipe()
        lsofProcess.standardOutput = pipe
        lsofProcess.standardError = FileHandle.nullDevice

        do {
            try lsofProcess.run()

            // Ultra-fast timeout: 1 second max
            let deadline = Date().addingTimeInterval(1.0)
            while lsofProcess.isRunning && Date() < deadline {
                try? await Task.sleep(nanoseconds: 50_000_000) // 50ms
            }

            if lsofProcess.isRunning {
                lsofProcess.terminate()
                return true // Assume free
            }

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) {
                return output.isEmpty
            }
        } catch { }

        return true // Assume free if any error
    }
    
    private func forceKillProcess(_ pid: String, port: Int) async {
        // CRITICAL: Prevent suicide - never kill our own process
        let currentPID = ProcessInfo.processInfo.processIdentifier
        if let pidInt = Int(pid), pidInt == currentPID {
            print("⚠️ SKIPPING: Process \(pid) is this application itself (suicide prevention)")
            return
        }

        print("🔪 Force killing process \(pid) on port \(port)")

        // Step 1: Check if process actually exists (avoid zombie processes)
        let processExists = await checkProcessExists(pid)
        if !processExists {
            print("⚠️ Process \(pid) does not exist (zombie), skipping kill")
            return
        }

        // Step 2: Get process name for logging (and safety check)
        let processName = await getProcessName(pid)
        print("📋 Target process info: PID=\(pid), Name=\(processName ?? "unknown")")

        // Step 3: Safety check - don't kill critical system processes
        if let name = processName, isCriticalSystemProcess(name) {
            print("🛑 SKIPPING: Process \(pid) (\(name)) is a critical system process")
            return
        }

        // Step 4: Attempt graceful termination first (SIGTERM)
        print("  → Sending SIGTERM to process \(pid)...")
        let termProcess = Process()
        termProcess.executableURL = URL(fileURLWithPath: "/bin/kill")
        termProcess.arguments = ["-TERM", pid]
        do {
            try termProcess.run()
            termProcess.waitUntilExit()

            // Wait and check if it terminated gracefully
            try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second

            let stillExists = await checkProcessExists(pid)
            if !stillExists {
                print("✅ Process \(pid) terminated gracefully via SIGTERM")
                return
            }
        } catch {
            print("⚠️ SIGTERM failed: \(error.localizedDescription)")
        }

        // Step 5: Force kill if still alive (SIGKILL)
        print("  → Sending SIGKILL to process \(pid)...")
        let killProcess = Process()
        killProcess.executableURL = URL(fileURLWithPath: "/bin/kill")
        killProcess.arguments = ["-9", pid]
        do {
            try killProcess.run()

            // Add timeout to prevent hanging
            let deadline = Date().addingTimeInterval(2.0)
            while killProcess.isRunning && Date() < deadline {
                try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
            }

            if killProcess.isRunning {
                print("⚠️ Kill command timed out, terminating the kill process itself")
                killProcess.terminate()
            } else {
                print("✅ Process \(pid) force killed successfully")
            }
        } catch {
            print("❌ SIGKILL failed: \(error.localizedDescription)")
        }
    }

    private func checkProcessExists(_ pid: String) async -> Bool {
        let checkProcess = Process()
        checkProcess.executableURL = URL(filePath: "/bin/kill")
        checkProcess.arguments = ["-0", pid]  // -0 just checks if process exists

        do {
            try checkProcess.run()
            checkProcess.waitUntilExit()
            return checkProcess.terminationStatus == 0
        } catch {
            return false
        }
    }

    private func getProcessName(_ pid: String) async -> String? {
        let psProcess = Process()
        psProcess.executableURL = URL(filePath: "/bin/ps")
        psProcess.arguments = ["-p", pid, "-o", "comm="]

        let pipe = Pipe()
        psProcess.standardOutput = pipe
        psProcess.standardError = FileHandle.nullDevice

        do {
            try psProcess.run()
            psProcess.waitUntilExit()

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return nil
        }
    }

    private func isCriticalSystemProcess(_ name: String) -> Bool {
        let criticalProcesses = [
            "launchd", "kernel_task", "WindowServer", "loginwindow",
            "SystemUIServer", "Finder", "Dock", "Menu Bar",
            "cascade_image"  // Don't kill ourselves by any name!
        ]
        return criticalProcesses.contains(where: { name.lowercased().contains($0.lowercased()) })
    }
    
    private func checkPortAvailability(_ port: Int) async -> Bool {
        // Use quick async check with timeout to avoid blocking
        return await checkPortAvailabilityWithTimeout(port, timeoutSeconds: 2)
    }

    private func checkPortAvailabilityWithTimeout(_ port: Int, timeoutSeconds: Int) async -> Bool {
        let lsofProcess = Process()
        lsofProcess.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        lsofProcess.arguments = ["-ti:\(port)"]

        let pipe = Pipe()
        lsofProcess.standardOutput = pipe
        lsofProcess.standardError = FileHandle.nullDevice

        do {
            try lsofProcess.run()

            // Async wait with timeout (NOT blocking waitUntilExit!)
            let deadline = Date().addingTimeInterval(Double(timeoutSeconds))
            while lsofProcess.isRunning && Date() < deadline {
                try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
            }

            // If still running after timeout, terminate it
            if lsofProcess.isRunning {
                print("⚠️ lsof check timed out after \(timeoutSeconds)s, assuming port is free")
                lsofProcess.terminate()
                return true  // Assume free on timeout
            }

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) {
                if !output.isEmpty {
                    print("⚠️ Port \(port) occupied by PID(s): \(output)")
                    return false
                }
            }
            return true
        } catch {
            print("ℹ️ Port check failed, assuming available: \(error.localizedDescription)")
            return true  // Assume available if check fails
        }
    }
    
    func disconnectWebSocket() {
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        wsCurrentProgress = 0
        wsCurrentNode = ""
    }
    
    /// Simple embedded resource validation using PathManager
    func validateEmbeddedResources() throws -> Bool {
        try pathManager.validateBundleResources()
        return true
    }
    
    /// Get Python version from embedded runtime
    func getPythonVersion() async throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: pathManager.pythonExecutablePath)
        process.arguments = ["--version"]
        process.environment = pathManager.pythonEnvironment
        
        let outPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = FileHandle.nullDevice
        
        try process.run()
        process.waitUntilExit()
        
        let data = outPipe.fileHandleForReading.readDataToEndOfFile()
        if let output = String(data: data, encoding: .utf8) {
            return output.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        throw ComfyUIError.connectionFailed
    }
    
    /// List installed Python packages
    /// Falls back to scanning .dist-info directories if python can't execute
    func listInstalledPackages() async throws -> [String: String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: pathManager.pythonExecutablePath)
        process.arguments = ["-m", "pip", "list", "--format=json"]
        process.environment = pathManager.pythonEnvironment
        
        let outPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = FileHandle.nullDevice
        
        try process.run()
        process.waitUntilExit()
        
        let data = outPipe.fileHandleForReading.readDataToEndOfFile()
        
        guard let packages = try? JSONSerialization.jsonObject(with: data) as? [[String: String]] else {
            return scanSitePackagesForDistInfo()
        }
        
        var result: [String: String] = [:]
        for package in packages {
            if let name = package["name"], let version = package["version"] {
                result[name.lowercased()] = version
            }
        }
        
        if result.isEmpty { return scanSitePackagesForDistInfo() }
        return result
    }
    
    /// Scan site-packages for .dist-info directories (fallback when python can't run)
    private func scanSitePackagesForDistInfo() -> [String: String] {
        var result: [String: String] = [:]
        let fm = FileManager.default
        let sitePackagesPath = pathManager.pythonSitePackagesPath
        guard fm.fileExists(atPath: sitePackagesPath) else { return result }
        
        guard let contents = try? fm.contentsOfDirectory(atPath: sitePackagesPath) else { return result }
        
        for item in contents where item.hasSuffix(".dist-info") {
            var name = ""
            var version = ""
            
            let metadataPath = "\(sitePackagesPath)/\(item)/METADATA"
            if let content = try? String(contentsOfFile: metadataPath, encoding: .utf8) {
                for line in content.components(separatedBy: "\n") where line.hasPrefix("Name:") || line.hasPrefix("Version:") {
                    let parts = line.split(separator: ":", maxSplits: 1).map(String.init)
                    if parts.count == 2 {
                        let key = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
                        let value = parts[1].trimmingCharacters(in: .whitespaces)
                        if key == "name" { name = value.lowercased() }
                        else if key == "version" { version = value }
                    }
                }
            }
            
            if !name.isEmpty {
                result[name] = version
            }
        }
        
        return result
    }
    
    /// Get diagnostic information for troubleshooting
    func getDiagnosticInfo() async -> DiagnosticReport {
        var bundleValidation = BundleValidation(
            pythonExists: false,
            pythonVersion: nil,
            comfyUIExists: false,
            dependenciesValid: false,
            missingDependencies: []
        )
        
        // Check Python
        bundleValidation.pythonExists = FileManager.default.fileExists(atPath: pathManager.pythonExecutablePath)
        if bundleValidation.pythonExists {
            bundleValidation.pythonVersion = try? await getPythonVersion()
        }
        
        // Check ComfyUI
        bundleValidation.comfyUIExists = FileManager.default.fileExists(atPath: pathManager.comfyUIPath)
        
        // Check dependencies
        if bundleValidation.pythonExists {
            if let packages = try? await listInstalledPackages() {
                let requiredPackages = ["torch", "transformers", "diffusers", "safetensors", "pillow", "aiohttp", "websockets"]
                let missingPackages = requiredPackages.filter { packages[$0] == nil }
                bundleValidation.missingDependencies = missingPackages
                bundleValidation.dependenciesValid = missingPackages.isEmpty
            }
        }
        
        let systemInfo = SystemInfo(
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            architecture: ProcessInfo.processInfo.machineArchitecture,
            availableDiskSpace: pathManager.availableDiskSpace() ?? 0,
            totalMemory: Int64(ProcessInfo.processInfo.physicalMemory)
        )
        
        let userDataStatus = UserDataStatus(
            userDataPathExists: FileManager.default.fileExists(atPath: pathManager.userDataPath),
            modelsPathExists: FileManager.default.fileExists(atPath: pathManager.modelsPath.path),
            outputPathExists: FileManager.default.fileExists(atPath: pathManager.outputPath.path),
            availableSpace: pathManager.availableDiskSpace() ?? 0
        )
        
        return DiagnosticReport(
            timestamp: Date(),
            systemInfo: systemInfo,
            bundleValidation: bundleValidation,
            userDataStatus: userDataStatus,
            serverLogs: [],
            errorHistory: []
        )
    }

    @MainActor
    func checkServerStatus() async -> Bool {
        guard let url = URL(string: "\(baseURL)/system_stats") else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 3
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                isServerRunning = true
                
                // 尝试解析系统状态
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    print("📊 Server stats:")
                    if let system = json["system"] as? [String: Any] {
                        if let ram = system["ram_total"] as? Int64 {
                            print("   RAM: \(ram / 1_000_000_000) GB")
                        }
                        if let ramUsed = system["ram_used"] as? Int64 {
                            print("   RAM Used: \(ramUsed / 1_000_000_000) GB")
                        }
                    }
                }
                
                return true
            }
        } catch {
            print("⚠️ Server status check failed: \(error.localizedDescription)")
        }
        isServerRunning = false
        return false
    }

    func submitWorkflow(_ workflow: [String: Any]) async throws -> String {
        guard isServerRunning else { throw ComfyUIError.serverNotRunning }
        
        recordSubmittedWorkflow(workflow)

        let url = URL(string: "\(baseURL)/prompt")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "prompt": workflow,
            "client_id": clientId
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ComfyUIError.connectionFailed
        }

        if httpResponse.statusCode == 200 {
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let promptId = json["prompt_id"] as? String {
                return promptId
            }
            throw ComfyUIError.invalidWorkflow
        } else {
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let error = json["error"] as? [String: Any],
               let message = error["message"] as? String {
                throw ComfyUIError.executionFailed(message)
            }
            throw ComfyUIError.executionFailed("HTTP \(httpResponse.statusCode)")
        }
    }

    func interruptExecution() async {
        guard isServerRunning else { return }
        guard let url = URL(string: "\(baseURL)/interrupt") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 5
        do {
            _ = try await URLSession.shared.data(for: request)
        } catch {
            markServerStopped()
        }
    }
    
    /// Free memory and clear cache on the ComfyUI server
    func freeMemory() async {
        guard isServerRunning else { return }
        
        print("🧹 Clearing ComfyUI cache and freeing memory...")
        
        // Call the /free endpoint multiple times to ensure thorough cleanup
        guard let url = URL(string: "\(baseURL)/free") else { return }
        
        for attempt in 1...2 {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = 10
            
            // Send request with unload_models and free_memory flags
            let body: [String: Any] = [
                "unload_models": true,
                "free_memory": true
            ]
            
            do {
                request.httpBody = try JSONSerialization.data(withJSONObject: body)
                let (_, response) = try await URLSession.shared.data(for: request)
                
                if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                    print("✅ Cache cleared (attempt \(attempt)/2)")
                    if attempt == 1 {
                        try? await Task.sleep(nanoseconds: 500_000_000)
                    }
                } else {
                    print("⚠️ Failed to clear cache, status code: \((response as? HTTPURLResponse)?.statusCode ?? -1)")
                }
            } catch {
                print("⚠️ Error clearing cache: \(error.localizedDescription)")
            }
        }
    }
    
    func markServerStopped() {
        isServerRunning = false
        disconnectWebSocket()
        
        // CRITICAL: Force immediate port cleanup when server stops
        // This runs synchronously to ensure cleanup happens before any restart attempt
        print("🧹 [Emergency] Cleaning up port \(serverPort) after server stop...")
        Task { [weak self] in
            guard let self = self else { return }
            
            // Aggressive multi-round cleanup
            for round in 1...5 {
                await self.killProcessOnPort(self.serverPort)
                try? await Task.sleep(nanoseconds: 1_000_000_000)  // 1 second between rounds
                
                let isFree = await self.checkPortAvailabilityQuick(self.serverPort)
                if isFree {
                    print("✅ [Emergency] Port \(self.serverPort) freed after \(round) round(s)")
                    break
                }
                
                if round == 5 {
                    print("⚠️ [Emergency] Port may still be in use after 5 cleanup rounds")
                }
            }
        }
        
        print("🛑 Server marked as stopped (emergency cleanup initiated)")
    }
    
    private func logCrashDetails(reason: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        
        var crashReport = """
        \n=== Server Crash Report ===
        Timestamp: \(timestamp)
        Reason: \(reason)
        Restart Attempt: \(restartAttemptCount)/\(maxRestartAttempts)
        """
        
        crashReport += "\n\n--- System Memory Info ---"
        let physicalMemory = ProcessInfo.processInfo.physicalMemory
        crashReport += "\nTotal Physical Memory: \(physicalMemory / (1024 * 1024)) MB"
        
        if let process = serverProcess {
            crashReport += "\nProcess ID: \(process.processIdentifier)"
            crashReport += "\nProcess Was Running: \(process.isRunning)"
        }
        
        crashReport += "\n\n--- Last Submitted Workflow ---"
        if let workflow = lastSubmittedWorkflow {
            if let prompt = workflow["prompt"] as? [String: Any] {
                crashReport += "\nWorkflow nodes count: \(prompt.count)"
                if let data = try? JSONSerialization.data(withJSONObject: workflow, options: .prettyPrinted),
                   let workflowString = String(data: data, encoding: .utf8) {
                    crashReport += "\n\(workflowString.prefix(500))"
                }
            }
        } else {
            crashReport += "\nNo workflow recorded"
        }
        
        crashReport += "\n\n--- Recent Server Log ---"
        let logDir = pathManager.userDataPath + "/logs"
        let logPath = "\(logDir)/comfyui_server.log"
        if let logContent = try? String(contentsOfFile: logPath, encoding: .utf8) {
            let lastLines = logContent.components(separatedBy: "\n").suffix(30).joined(separator: "\n")
            crashReport += "\n\(lastLines)"
        } else {
            crashReport += "\nNo server log available"
        }
        
        crashReport += "\n========================\n"
        
        print("📋 Crash Details Logged:")
        print(crashReport)

        let crashLogDir = pathManager.userDataPath + "/logs"
        try? FileManager.default.createDirectory(atPath: crashLogDir, withIntermediateDirectories: true)
        
        if let handle = FileHandle(forWritingAtPath: crashLogPath) {
            handle.seekToEndOfFile()
            if let data = crashReport.data(using: .utf8) {
                handle.write(data)
            }
            handle.closeFile()
        } else {
            FileManager.default.createFile(atPath: crashLogPath, contents: crashReport.data(using: .utf8))
        }
    }
    
    func recordSubmittedWorkflow(_ workflow: [String: Any]) {
        lastSubmittedWorkflow = workflow
        print("📝 Workflow recorded for crash recovery (\(workflow.count) keys)")
    }

    func getImage(filename: String, subfolder: String? = nil, folderType: String = "output") async throws -> Data {
        guard isServerRunning else { throw ComfyUIError.serverNotRunning }

        var components = URLComponents(string: "\(baseURL)/view")!
        var queryItems = [URLQueryItem(name: "filename", value: filename),
                          URLQueryItem(name: "type", value: folderType)]
        if let subfolder = subfolder {
            queryItems.append(URLQueryItem(name: "subfolder", value: subfolder))
        }
        components.queryItems = queryItems

        let url = components.url!
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw ComfyUIError.connectionFailed
        }
        return data
    }

    func getHistory(promptId: String) async throws -> [String: Any] {
        guard isServerRunning else { throw ComfyUIError.serverNotRunning }

        guard let url = URL(string: "\(baseURL)/history/\(promptId)") else {
            throw ComfyUIError.connectionFailed
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        let (data, _) = try await URLSession.shared.data(for: request)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let history = json[promptId] as? [String: Any] else {
            return [:]
        }
        return history
    }

    func loadHistory() async throws -> [GeneratedImage] {
        guard isServerRunning else { throw ComfyUIError.serverNotRunning }

        let url = URL(string: "\(baseURL)/history")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        let (data, _) = try await URLSession.shared.data(for: request)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ComfyUIError.connectionFailed
        }

        var generatedImages: [GeneratedImage] = []

        for (_, historyEntry) in json {
            guard let entry = historyEntry as? [String: Any],
                  let outputs = entry["outputs"] as? [String: Any] else { continue }

            for (_, nodeOutputValue) in outputs {
                guard let nodeOutput = nodeOutputValue as? [String: Any],
                      let images = nodeOutput["images"] as? [[String: Any]] else { continue }

                for imageInfo in images {
                    guard let filename = imageInfo["filename"] as? String else { continue }
                    let subfolder = imageInfo["subfolder"] as? String
                    let folderType = imageInfo["type"] as? String ?? "temp"

                    do {
                        let imageData = try await getImage(
                            filename: filename,
                            subfolder: subfolder,
                            folderType: folderType
                        )
                        if NSImage(data: imageData) != nil {
                            let genImage = GeneratedImage(
                                imageData: imageData,
                                prompt: "",
                                workflowType: .sd15,
                                createdAt: Date(),
                                parameters: [:]
                            )
                            generatedImages.append(genImage)
                        }
                    } catch {
                        continue
                    }
                }
            }
        }

        return generatedImages
    }

    func connectWebSocket(onProgress: @escaping (Double, String) -> Void,
                          onComplete: @escaping ([String: Any]) -> Void,
                          onError: @escaping (Error) -> Void) {
        disconnectWebSocket()
        guard isServerRunning else {
            print("⚠️ Cannot connect WebSocket: server not running")
            return
        }

        let wsURL = URL(string: "ws://127.0.0.1:\(serverPort)/ws?clientId=\(clientId)")!
        print("🔌 Connecting to WebSocket: \(wsURL.absoluteString)")
        let session = URLSession(configuration: .default)
        webSocketTask = session.webSocketTask(with: wsURL)
        webSocketTask?.resume()

        receiveWebSocketMessage(onProgress: onProgress, onComplete: onComplete, onError: onError)
    }

    private func receiveWebSocketMessage(onProgress: @escaping (Double, String) -> Void,
                                         onComplete: @escaping ([String: Any]) -> Void,
                                         onError: @escaping (Error) -> Void) {
        webSocketTask?.receive { [weak self] result in
            switch result {
            case .success(let message):
                switch message {
                case .string(let text):
                    if let data = text.data(using: .utf8),
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        self?.handleWebSocketMessage(json, onProgress: onProgress, onComplete: onComplete)
                    }
                case .data(let data):
                    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        self?.handleWebSocketMessage(json, onProgress: onProgress, onComplete: onComplete)
                    }
                @unknown default:
                    break
                }
                self?.receiveWebSocketMessage(onProgress: onProgress, onComplete: onComplete, onError: onError)
            case .failure(let error):
                onError(error)
            }
        }
    }

    private func handleWebSocketMessage(_ json: [String: Any],
                                        onProgress: @escaping (Double, String) -> Void,
                                        onComplete: @escaping ([String: Any]) -> Void) {
        guard let type = json["type"] as? String else { return }

        switch type {
        case "execution_start":
            wsCurrentProgress = 0
            wsCurrentNode = "开始执行"
            onProgress(0, wsCurrentNode)
        case "executing":
            if let data = json["data"] as? [String: Any] {
                if let nodeId = data["node"] as? String {
                    if nodeId.isEmpty {
                        wsCurrentNode = "处理完成"
                        onProgress(wsCurrentProgress, wsCurrentNode)
                    } else {
                        wsCurrentNode = "节点 \(nodeId)"
                        onProgress(wsCurrentProgress, wsCurrentNode)
                    }
                }
            }
        case "progress":
            if let data = json["data"] as? [String: Any],
               let value = data["value"] as? Int,
               let max = data["max"] as? Int, max > 0 {
                wsCurrentProgress = Double(value) / Double(max)
                wsCurrentNode = "采样中"
                onProgress(wsCurrentProgress, wsCurrentNode)
            }
        case "executed":
            if let data = json["data"] as? [String: Any] {
                onComplete(data)
            }
        case "execution_error":
            break
        default:
            break
        }
    }

    private func waitForServerReady(timeout: TimeInterval) async throws {
        let startTime = Date()
        var lastError: Error?
        
        while Date().timeIntervalSince(startTime) < timeout {
            if let serverProcess, !serverProcess.isRunning {
                let logDir = pathManager.userDataPath + "/logs"
                let logPath = "\(logDir)/comfyui_server.log"
                let logContent = (try? String(contentsOfFile: logPath, encoding: .utf8)) ?? "No log available"
                let lastLines = logContent.components(separatedBy: "\n").suffix(50).joined(separator: "\n")
                
                print("❌ Server process terminated during startup")
                print("📋 Last 50 lines of log:")
                print(lastLines)
                
                throw ComfyUIError.connectionFailedWithLog(log: lastLines)
            }
            
            if let url = URL(string: "\(baseURL)/system_stats") {
                var request = URLRequest(url: url)
                request.timeoutInterval = 2
                do {
                    let (_, response) = try await URLSession.shared.data(for: request)
                    if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                        print("✅ Server is ready and responding")
                        return
                    }
                } catch {
                    lastError = error
                    // Continue waiting
                }
            }
            
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
        
        print("❌ Server startup timeout after \(timeout) seconds")
        if let error = lastError {
            print("Last error: \(error.localizedDescription)")
        }
        
        throw ComfyUIError.timeout
    }

    func getModels(folder: String = "unet") async throws -> [String] {
        guard isServerRunning else { throw ComfyUIError.serverNotRunning }
        let url = URL(string: "\(baseURL)/models/\(folder)")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        let (data, _) = try await URLSession.shared.data(for: request)
        if let modelDict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return Array(modelDict.keys).sorted()
        }
        return []
    }

    func getObjectInfo(nodeClass: String? = nil) async throws -> [String: Any] {
        guard isServerRunning else { throw ComfyUIError.serverNotRunning }
        let path = nodeClass.map { "/object_info/\($0)" } ?? "/object_info"
        let url = URL(string: "\(baseURL)\(path)")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        let (data, _) = try await URLSession.shared.data(for: request)
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return json
        }
        return [:]
    }

    func uploadImage(imageData: Data, filename: String) async throws -> String {
        let url = URL(string: "\(baseURL)/upload/image")!
        let boundary = UUID().uuidString
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"image\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: image/png\r\n\r\n".data(using: .utf8)!)
        body.append(imageData)
        body.append("\r\n--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"overwrite\"\r\n\r\n".data(using: .utf8)!)
        body.append("true\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = body
        let (data, _) = try await URLSession.shared.data(for: request)

        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let name = json["name"] as? String {
            return name
        }
        return filename
    }

    deinit {
        stopServer()
    }
}

// MARK: - Diagnostic Data Structures

struct DiagnosticReport {
    let timestamp: Date
    let systemInfo: SystemInfo
    let bundleValidation: BundleValidation
    let userDataStatus: UserDataStatus
    let serverLogs: [String]
    let errorHistory: [Error]
    
    func export() -> String {
        var report = "=== Diagnostic Report ===\n"
        report += "Timestamp: \(timestamp)\n\n"
        
        report += "=== System Info ===\n"
        report += "OS Version: \(systemInfo.osVersion)\n"
        report += "Architecture: \(systemInfo.architecture)\n"
        report += "Available Disk Space: \(systemInfo.availableDiskSpace / 1_000_000_000) GB\n"
        report += "Total Memory: \(systemInfo.totalMemory / 1_000_000_000) GB\n\n"
        
        report += "=== Bundle Validation ===\n"
        report += "Python Exists: \(bundleValidation.pythonExists)\n"
        report += "Python Version: \(bundleValidation.pythonVersion ?? "N/A")\n"
        report += "ComfyUI Exists: \(bundleValidation.comfyUIExists)\n"
        report += "Dependencies Valid: \(bundleValidation.dependenciesValid)\n"
        if !bundleValidation.missingDependencies.isEmpty {
            report += "Missing Dependencies: \(bundleValidation.missingDependencies.joined(separator: ", "))\n"
        }
        report += "\n"
        
        report += "=== User Data Status ===\n"
        report += "User Data Path Exists: \(userDataStatus.userDataPathExists)\n"
        report += "Models Path Exists: \(userDataStatus.modelsPathExists)\n"
        report += "Output Path Exists: \(userDataStatus.outputPathExists)\n"
        report += "Available Space: \(userDataStatus.availableSpace / 1_000_000_000) GB\n\n"
        
        if !serverLogs.isEmpty {
            report += "=== Server Logs ===\n"
            report += serverLogs.joined(separator: "\n")
            report += "\n\n"
        }
        
        if !errorHistory.isEmpty {
            report += "=== Error History ===\n"
            for error in errorHistory {
                report += "\(error.localizedDescription)\n"
            }
        }
        
        return report
    }
}



struct BundleValidation {
    var pythonExists: Bool
    var pythonVersion: String?
    var comfyUIExists: Bool
    var dependenciesValid: Bool
    var missingDependencies: [String]
}

struct UserDataStatus {
    let userDataPathExists: Bool
    let modelsPathExists: Bool
    let outputPathExists: Bool
    let availableSpace: Int64
}

// MARK: - ProcessInfo Extension

extension ProcessInfo {
    var machineArchitecture: String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }
}
