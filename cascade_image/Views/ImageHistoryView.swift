import SwiftUI
import UniformTypeIdentifiers

struct ImageHistoryView: View {
    let bridge: ComfyUIBridge
    let onSelect: (GeneratedImage) -> Void
    let onUpscale: (GeneratedImage) -> Void
    @State private var images: [GeneratedImage] = []
    @State private var isLoading = false

    var body: some View {
        Group {
            if isLoading {
                ProgressView("加载历史记录...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if images.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(images) { image in
                            historyRow(image)
                        }
                    }
                    .padding()
                }
            }
        }
        .task {
            await loadHistory()
        }
    }

    private func loadHistory() async {
        isLoading = true
        defer { isLoading = false }
        do {
            images = try await bridge.loadHistory()
        } catch {
            print("Failed to load history: \(error)")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 36))
                .foregroundColor(Color.gray.opacity(0.3))
            Text("暂无历史记录")
                .font(.title3)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func historyRow(_ image: GeneratedImage) -> some View {
        HStack(spacing: 10) {
            Button {
                onSelect(image)
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    if let nsImage = image.image {
                        Image(nsImage: nsImage)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 80, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.gray.opacity(0.2))
                            .frame(width: 80, height: 80)
                    }

                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.accentColor)
                        .padding(4)
                        .background(Circle().fill(Color.white))
                        .shadow(color: .black.opacity(0.15), radius: 2)
                        .offset(x: -2, y: 2)
                }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 6) {
                Text(image.prompt)
                    .font(.caption)
                    .lineLimit(2)
                    .foregroundColor(.primary)

                HStack(spacing: 6) {
                    Text(image.workflowType.displayName)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(Color.accentColor.opacity(0.12))
                        )
                        .foregroundColor(.accentColor)

                    Spacer()

                    Text(image.createdAt, style: .relative)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            VStack(spacing: 8) {
                Button {
                    saveImage(image)
                } label: {
                    Label("下载", systemImage: "arrow.down.circle")
                        .font(.caption2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(Color.blue.opacity(0.1))
                                .overlay(
                                    Capsule().strokeBorder(Color.blue.opacity(0.3), lineWidth: 0.5)
                                )
                        )
                        .foregroundColor(.blue)
                }
                .buttonStyle(.plain)
                .help("保存图像到本地")

                Button {
                    onUpscale(image)
                } label: {
                    Label("放大", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.caption2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(Color.orange.opacity(0.1))
                                .overlay(
                                    Capsule().strokeBorder(Color.orange.opacity(0.3), lineWidth: 0.5)
                                )
                        )
                        .foregroundColor(.orange)
                }
                .buttonStyle(.plain)
                .help("加载到放大流程")
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.gray.opacity(0.08), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.03), radius: 4, y: 2)
    }

    private func saveImage(_ image: GeneratedImage) {
        guard let tiffData = image.image?.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "cascade_\(Int(Date().timeIntervalSince1970)).png"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        try? pngData.write(to: url)
    }
}
