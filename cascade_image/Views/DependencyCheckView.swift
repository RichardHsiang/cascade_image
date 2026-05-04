import SwiftUI

struct DependencyCheckView: View {
    @ObservedObject var checker = DependencyChecker.shared

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            optionalDependenciesList
            Divider()
            footer
        }
        .frame(width: 500, height: 400)
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 36))
                .foregroundColor(.blue)

            Text("系统兼容性检查")
                .font(.title2)
                .fontWeight(.semibold)

            if let msg = checker.systemCompatibilityMessage {
                Text(msg)
                    .font(.subheadline)
                    .foregroundColor(.orange)
            } else {
                Text("系统环境满足运行要求。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.top, 24)
        .padding(.bottom, 16)
    }

    private var optionalDependenciesList: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(checker.dependencies) { dep in
                    HStack {
                        Image(systemName: dep.isInstalled ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(dep.isInstalled ? .green : .secondary)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(dep.name)
                                .font(.headline)
                            Text(dep.description)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        if !dep.isInstalled {
                            Button(dep.installAction) {
                                Task { await checker.installDependency(dep) }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
            }
            .padding(.vertical, 12)
        }
    }

    private var footer: some View {
        HStack {
            Button("重新检测") {
                checker.recheck()
            }
            .buttonStyle(.bordered)

            Spacer()

            Button("关闭") {
                NSApplication.shared.keyWindow?.close()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
    }
}
