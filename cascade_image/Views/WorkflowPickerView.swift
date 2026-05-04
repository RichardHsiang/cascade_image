import SwiftUI

struct WorkflowPickerView: View {
    @Binding var selectedWorkflow: WorkflowType
    @ObservedObject var modelManager = ModelManager.shared

    var body: some View {
        VStack(spacing: 16) {
            Text("选择生图工作流")
                .font(.title2)
                .fontWeight(.semibold)

            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(WorkflowType.allCases) { workflow in
                        workflowCard(workflow)
                    }
                }
                .padding()
            }
        }
        .frame(width: 520, height: 420)
    }

    private func workflowCard(_ workflow: WorkflowType) -> some View {
        Button {
            if workflow.isAvailable {
                selectedWorkflow = workflow
            }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: workflow.iconName)
                    .font(.title)
                    .foregroundColor(workflow.isAvailable ? Color(nsColor: .controlAccentColor) : Color.gray)

                Text(workflow.displayName)
                    .font(.headline)
                    .foregroundColor(workflow.isAvailable ? .primary : .secondary)

                Text(workflow.description)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                if workflow.isAvailable {
                    memoryBadge(workflow)
                }

                if !workflow.isAvailable {
                    Text("即将支持")
                        .font(.caption2)
                        .fontWeight(.medium)
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.gray, in: Capsule())
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(selectedWorkflow == workflow ? Color(nsColor: .controlAccentColor).opacity(0.1) : Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(selectedWorkflow == workflow ? Color(nsColor: .controlAccentColor) : Color.clear, lineWidth: 2)
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(!workflow.isAvailable)
    }

    private func memoryBadge(_ workflow: WorkflowType) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "memorychip")
                    .font(.caption2)
                Text("最低 \(workflow.minRamGB)GB")
                    .font(.caption2)
            }
            .foregroundColor(memoryColor(for: workflow))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(memoryColor(for: workflow).opacity(0.1))
            )

            let missing = modelManager.missingModels(for: workflow)
            if !missing.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.circle")
                        .font(.caption2)
                    Text("需下载 \(missing.count) 个模型")
                        .font(.caption2)
                }
                .foregroundColor(.orange)
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle")
                        .font(.caption2)
                    Text("模型就绪")
                        .font(.caption2)
                }
                .foregroundColor(.green)
            }
        }
    }

    private func memoryColor(for workflow: WorkflowType) -> Color {
        let totalRAM = ProcessInfo.processInfo.physicalMemory / 1073741824
        if Int(totalRAM) >= workflow.recommendedRamGB {
            return .green
        } else if Int(totalRAM) >= workflow.minRamGB {
            return .orange
        } else {
            return .red
        }
    }
}
