import SwiftUI

struct AdvancedSettingsView: View {
    @ObservedObject var viewModel: GenerationViewModel
    @State private var selectedRatio: String = ""

    private var defaultSettings: (width: Int, height: Int, steps: Int, cfg: Double, sampler: String, scheduler: String, negative: String) {
        switch viewModel.selectedWorkflow {
        case .sd15:
            return (512, 512, 20, 8.0, "dpmpp_2m", "karras", "text, watermark")
        case .upscaleFast:
            return (512, 512, 1, 0, "euler_ancestral", "karras", "")
        case .playground:
            return (1024, 1024, 40, 2.0, "dpmpp_2m", "simple", "worst quality, low quality")
        case .turbo:
            return (512, 512, 10, 6.0, "euler_ancestral", "normal", "text, watermark")
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("高级设置 - \(viewModel.selectedWorkflow.displayName)")
                        .font(.headline)
                    Spacer()
                    Button("保存") {
                        viewModel.saveUserParameters()
                    }
                    .font(.caption)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    Button("恢复默认") {
                        viewModel.applyDefaultsForWorkflow(viewModel.selectedWorkflow)
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                }

                imageSizeSection
                if viewModel.selectedWorkflow == .upscaleFast {
                    upscaleSection
                }
                samplingSection
                promptSection
                seedSection
            }
            .padding(20)
        }
        .frame(width: 380, height: 680)
        .onAppear {
            selectedRatio = ratioForSize(width: viewModel.width, height: viewModel.height)
            if !viewModel.loadUserParameters() {
                applyDefaults()
            }
        }
    }

    private func ratioForSize(width: Int, height: Int) -> String {
        let g = gcd(width, height)
        let w = width / g
        let h = height / g
        return "\(w):\(h)"
    }

    private func gcd(_ a: Int, _ b: Int) -> Int {
        var a = a, b = b
        while b != 0 { (a, b) = (b, a % b) }
        return a
    }

    private func applyDefaults() {
        let d = defaultSettings
        viewModel.width = d.width
        viewModel.height = d.height
        viewModel.steps = d.steps
        viewModel.cfg = d.cfg
        viewModel.samplerName = d.sampler
        viewModel.scheduler = d.scheduler
        viewModel.negativePrompt = d.negative
        selectedRatio = ratioForSize(width: d.width, height: d.height)
    }

    private var imageSizeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("图像尺寸")
                .font(.headline)

            HStack {
                VStack(alignment: .leading) {
                    Text("宽度: \(viewModel.width)")
                        .font(.caption)
                    Slider(value: Binding(
                        get: { Double(viewModel.width) },
                        set: { viewModel.width = Int($0) }
                    ), in: 256...2048, step: 64)
                }

                VStack(alignment: .leading) {
                    Text("高度: \(viewModel.height)")
                        .font(.caption)
                    Slider(value: Binding(
                        get: { Double(viewModel.height) },
                        set: { viewModel.height = Int($0) }
                    ), in: 256...2048, step: 64)
                }
            }

            HStack(spacing: 8) {
                ForEach([
                    (16, 9, "16:9", 1344, 756),
                    (4, 3, "4:3", 1152, 896),
                    (1, 1, "1:1", 1024, 1024),
                    (3, 4, "3:4", 896, 1152),
                    (9, 16, "9:16", 756, 1344)
                ], id: \.2) { _, _, label, w, h in
                    Button(label) {
                        viewModel.width = w
                        viewModel.height = h
                        selectedRatio = label
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .background(
                        selectedRatio == label ? Color.accentColor.opacity(0.15) : Color.clear
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
        }
        .cardStyle()
    }

    private var upscaleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("放大参数")
                .font(.headline)

            HStack(spacing: 6) {
                ForEach([2.0, 2.5, 3.0, 3.5, 4.0], id: \.self) { factor in
                    Button("\(String(format: "%.1f", factor))x") {
                        viewModel.upscaleFactor = factor
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .background(
                        viewModel.upscaleFactor == factor ? Color.accentColor.opacity(0.15) : Color.clear
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                Spacer()

                HStack(spacing: 4) {
                    Text("自定义:")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    TextField("", text: Binding(
                        get: { [2.0, 2.5, 3.0, 3.5, 4.0].contains(viewModel.upscaleFactor) ? "" : String(format: "%.1f", viewModel.upscaleFactor) },
                        set: { val in
                            if let parsed = Double(val), parsed >= 1.0 && parsed <= 8.0 {
                                viewModel.upscaleFactor = parsed
                            }
                        }
                    ))
                    .frame(width: 50)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                }
            }
        }
        .cardStyle()
    }

    private var samplingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("采样参数")
                .font(.headline)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("步数: \(viewModel.steps)")
                        .frame(width: 80, alignment: .leading)
                        .font(.caption)
                    Slider(value: Binding(
                        get: { Double(viewModel.steps) },
                        set: { viewModel.steps = Int($0) }
                    ), in: 1...100, step: 1)
                }

                HStack {
                    Text("CFG")
                        .frame(width: 80, alignment: .leading)
                        .font(.caption)
                    Text(String(format: "%.1f", viewModel.cfg))
                        .frame(width: 40, alignment: .trailing)
                        .font(.caption)
                    Slider(value: $viewModel.cfg, in: 0.5...15, step: 0.1)
                }

                HStack {
                    Text("采样器")
                        .frame(width: 80, alignment: .leading)
                        .font(.caption)
                    Picker("", selection: $viewModel.samplerName) {
                        Text("euler").tag("euler")
                        Text("euler_ancestral").tag("euler_ancestral")
                        Text("dpmpp_2m").tag("dpmpp_2m")
                        Text("dpmpp_2s_ancestral").tag("dpmpp_2s_ancestral")
                        Text("ddim").tag("ddim")
                        Text("uni_pc").tag("uni_pc")
                    }
                    .labelsHidden()
                }

                HStack {
                    Text("调度器")
                        .frame(width: 80, alignment: .leading)
                        .font(.caption)
                    Picker("", selection: $viewModel.scheduler) {
                        Text("normal").tag("normal")
                        Text("karras").tag("karras")
                        Text("exponential").tag("exponential")
                        Text("simple").tag("simple")
                    }
                    .labelsHidden()
                }
            }
        }
        .cardStyle()
    }

    private var promptSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("提示词")
                .font(.headline)

            VStack(alignment: .leading, spacing: 4) {
                Text("负面提示词")
                    .font(.caption)
                    .foregroundColor(.secondary)
                TextEditor(text: $viewModel.negativePrompt)
                    .font(.caption)
                    .frame(height: 80)
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .background(Color(nsColor: .textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .cardStyle()
    }

    private var seedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("种子")
                .font(.headline)

            HStack(spacing: 8) {
                TextField("种子值", value: $viewModel.seed, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                    .frame(width: 100)

                Button {
                    viewModel.fixSeed.toggle()
                } label: {
                    Image(systemName: viewModel.fixSeed ? "lock.fill" : "lock.open")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(viewModel.fixSeed ? "种子已固定" : "种子未固定")

                Button {
                    viewModel.seed = Int.random(in: 0..<999999999)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("随机种子")

                Spacer()

                Text(viewModel.fixSeed ? "🔒 固定" : "🎲 随机")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .cardStyle()
    }
}
