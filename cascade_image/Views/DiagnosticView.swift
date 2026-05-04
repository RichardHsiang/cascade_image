import SwiftUI
import UniformTypeIdentifiers

struct DiagnosticView: View {
    @ObservedObject var comfyUIBridge: ComfyUIBridge
    @State private var diagnosticReport: DiagnosticReport?
    @State private var isLoading = false
    @State private var serverLog: String = ""
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.lg) {
                // Header
                VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
                    Text("系统诊断")
                        .font(DesignSystem.Typography.title)
                    Text("检查 ComfyUI 服务器状态和系统配置")
                        .font(DesignSystem.Typography.body)
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                }
                .padding(.bottom, DesignSystem.Spacing.sm)
                
                // Actions
                HStack(spacing: DesignSystem.Spacing.sm) {
                    Button {
                        Task {
                            await runDiagnostics()
                        }
                    } label: {
                        Label("运行诊断", systemImage: "stethoscope")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isLoading)
                    
                    Button {
                        loadServerLog()
                    } label: {
                        Label("查看日志", systemImage: "doc.text")
                    }
                    .buttonStyle(.bordered)
                    
                    if diagnosticReport != nil {
                        Button {
                            exportReport()
                        } label: {
                            Label("导出报告", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.bordered)
                    }
                }
                
                if isLoading {
                    HStack {
                        ProgressView()
                            .scaleEffect(0.8)
                        Text("正在诊断...")
                            .font(DesignSystem.Typography.body)
                            .foregroundColor(DesignSystem.Colors.textSecondary)
                    }
                    .padding(DesignSystem.Spacing.md)
                }
                
                // Diagnostic Results
                if let report = diagnosticReport {
                    diagnosticResultsView(report)
                }
                
                // Server Log
                if !serverLog.isEmpty {
                    serverLogView
                }
            }
            .padding(DesignSystem.Spacing.xl)
        }
        .frame(minWidth: 600, minHeight: 400)
    }
    
    private func diagnosticResultsView(_ report: DiagnosticReport) -> some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
            SectionHeader("诊断结果", icon: "checkmark.circle")
            
            // System Info
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
                Text("系统信息")
                    .font(DesignSystem.Typography.headline)
                
                InfoLabel(title: "操作系统", value: report.systemInfo.osVersion)
                InfoLabel(title: "架构", value: report.systemInfo.architecture)
                InfoLabel(title: "可用磁盘空间", value: "\(report.systemInfo.availableDiskSpace / 1_000_000_000) GB")
                InfoLabel(title: "总内存", value: "\(report.systemInfo.totalMemory / 1_000_000_000) GB")
            }
            .cardStyle()
            
            // Bundle Validation
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
                Text("应用资源验证")
                    .font(DesignSystem.Typography.headline)
                
                HStack {
                    Text("Python 运行时")
                    Spacer()
                    StatusBadge(
                        text: report.bundleValidation.pythonExists ? "已安装" : "缺失",
                        status: report.bundleValidation.pythonExists ? .success : .error
                    )
                }
                
                if let version = report.bundleValidation.pythonVersion {
                    InfoLabel(title: "Python 版本", value: version)
                }
                
                HStack {
                    Text("ComfyUI 核心")
                    Spacer()
                    StatusBadge(
                        text: report.bundleValidation.comfyUIExists ? "已安装" : "缺失",
                        status: report.bundleValidation.comfyUIExists ? .success : .error
                    )
                }
                
                HStack {
                    Text("Python 依赖")
                    Spacer()
                    StatusBadge(
                        text: report.bundleValidation.dependenciesValid ? "完整" : "缺失",
                        status: report.bundleValidation.dependenciesValid ? .success : .error
                    )
                }
                
                if !report.bundleValidation.missingDependencies.isEmpty {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
                        Text("缺失的依赖:")
                            .font(DesignSystem.Typography.caption)
                            .foregroundColor(DesignSystem.Colors.error)
                        ForEach(report.bundleValidation.missingDependencies, id: \.self) { dep in
                            Text("• \(dep)")
                                .font(DesignSystem.Typography.caption)
                                .foregroundColor(DesignSystem.Colors.textSecondary)
                        }
                    }
                    .padding(DesignSystem.Spacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DesignSystem.Colors.error.opacity(0.1))
                    .cornerRadius(DesignSystem.CornerRadius.sm)
                }
            }
            .cardStyle()
            
            // User Data Status
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
                Text("用户数据状态")
                    .font(DesignSystem.Typography.headline)
                
                HStack {
                    Text("用户数据目录")
                    Spacer()
                    StatusBadge(
                        text: report.userDataStatus.userDataPathExists ? "存在" : "缺失",
                        status: report.userDataStatus.userDataPathExists ? .success : .warning
                    )
                }
                
                HStack {
                    Text("模型目录")
                    Spacer()
                    StatusBadge(
                        text: report.userDataStatus.modelsPathExists ? "存在" : "缺失",
                        status: report.userDataStatus.modelsPathExists ? .success : .warning
                    )
                }
                
                HStack {
                    Text("输出目录")
                    Spacer()
                    StatusBadge(
                        text: report.userDataStatus.outputPathExists ? "存在" : "缺失",
                        status: report.userDataStatus.outputPathExists ? .success : .warning
                    )
                }
                
                InfoLabel(title: "可用空间", value: "\(report.userDataStatus.availableSpace / 1_000_000_000) GB")
            }
            .cardStyle()
        }
    }
    
    private var serverLogView: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
            SectionHeader("服务器日志", icon: "doc.text")
            
            ScrollView {
                Text(serverLog)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(DesignSystem.Colors.textPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 300)
            .padding(DesignSystem.Spacing.sm)
            .background(Color.black.opacity(0.05))
            .cornerRadius(DesignSystem.CornerRadius.sm)
        }
        .cardStyle()
    }
    
    private func runDiagnostics() async {
        isLoading = true
        diagnosticReport = await comfyUIBridge.getDiagnosticInfo()
        isLoading = false
    }
    
    private func loadServerLog() {
        let logPath = PathManager.shared.userDataPath + "/logs/comfyui_server.log"
        if let content = try? String(contentsOfFile: logPath, encoding: .utf8) {
            let lines = content.components(separatedBy: "\n")
            serverLog = lines.suffix(100).joined(separator: "\n")
        } else {
            serverLog = "无法读取日志文件"
        }
    }
    
    private func exportReport() {
        guard let report = diagnosticReport else { return }
        
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "diagnostic_report_\(Int(Date().timeIntervalSince1970)).txt"
        
        if panel.runModal() == .OK, let url = panel.url {
            try? report.export().write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
