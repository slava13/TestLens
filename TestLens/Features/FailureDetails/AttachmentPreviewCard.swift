import AppKit
import AVFoundation
import AVKit
import SwiftUI
import TestLensCore

struct AttachmentPreviewCard: View {
    let attachment: TestAttachment
    @State private var preview: Preview = .idle
    @State private var showsExpandedPreview = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            previewContent
        }
        .padding(14)
        .background(
            attachment.isAssociatedWithFailure
                ? Color.red.opacity(0.045)
                : Color.primary.opacity(0.025),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(
                    isFocused
                        ? Color.accentColor
                        : attachment.isAssociatedWithFailure
                            ? Color.red.opacity(0.18)
                            : Color.primary.opacity(0.07),
                    lineWidth: isFocused ? 2 : 1
                )
        }
        .focusable()
        .focused($isFocused)
        .onKeyPress(.space) {
            guard preview.canExpand else { return .ignored }
            showsExpandedPreview.toggle()
            return .handled
        }
        .task(id: attachment.fileURL) {
            await loadPreview()
        }
        .sheet(isPresented: $showsExpandedPreview) {
            ExpandedAttachmentPreview(
                preview: preview,
                title: attachment.name
            )
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: attachment.kind.systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 34, height: 34)
                .background(.tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(attachment.name)
                        .font(.subheadline.weight(.medium))
                    if attachment.isAssociatedWithFailure {
                        Text("Failure")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.red)
                    }
                }
                Text(attachmentMetadata)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let fileURL = attachment.fileURL {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                } label: {
                    Label("Reveal", systemImage: "folder")
                }
                .buttonStyle(.borderless)
                .help("Reveal attachment in Finder")
            }
        }
    }

    @ViewBuilder
    private var previewContent: some View {
        switch preview {
        case .idle, .loading:
            if attachment.fileURL != nil,
               attachment.kind == .image || attachment.kind == .text {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
        case let .image(image):
            Button {
                showsExpandedPreview = true
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 460)
                        .background(Color.black.opacity(0.04))

                    Label("Full Size", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.medium))
                        .padding(7)
                        .background(.regularMaterial, in: Capsule())
                        .padding(9)
                }
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open full-size screenshot: \(attachment.name)")
        case let .text(value):
            ScrollView([.horizontal, .vertical]) {
                Text(value)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(maxHeight: 260)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
        case let .video(url):
            VideoAttachmentPlayer(url: url, height: 320)
        case let .unavailable(message):
            Label(message, systemImage: "eye.slash")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.vertical, 8)
        }
    }

    private var attachmentMetadata: String {
        var values: [String] = []
        if let details = attachment.details {
            values.append(details)
        }
        if let byteCount = attachment.byteCount {
            values.append(ByteCountFormatter.string(
                fromByteCount: Int64(byteCount),
                countStyle: .file
            ))
        }
        if values.isEmpty {
            values.append(attachment.kind.displayName)
        }
        return values.joined(separator: " · ")
    }

    private func loadPreview() async {
        guard let fileURL = attachment.fileURL else {
            preview = .unavailable("This bundle provided metadata but no extractable preview.")
            return
        }
        if attachment.kind == .video {
            preview = .video(fileURL)
            return
        }
        guard attachment.kind == .image || attachment.kind == .text else {
            preview = .unavailable("Use Reveal to inspect this attachment safely.")
            return
        }

        let previewByteLimit =
            AttachmentAssetPolicy.maximumInMemoryPreviewByteCount(
                for: attachment.kind
            )
        guard let previewByteLimit else {
            preview = .unavailable("Use Reveal to inspect this attachment safely.")
            return
        }
        if let byteCount = attachment.byteCount,
           byteCount > previewByteLimit {
            preview = .unavailable("Preview skipped because this attachment is too large.")
            return
        }

        preview = .loading
        do {
            let data = try await Task.detached(priority: .userInitiated) {
                try Data(contentsOf: fileURL, options: .mappedIfSafe)
            }.value
            guard data.count <= previewByteLimit else {
                preview = .unavailable("Preview skipped because this attachment is too large.")
                return
            }

            switch attachment.kind {
            case .image:
                let previewData = ImageAssetOptimizer.optimizedJPEG(
                    from: data,
                    maxPixelDimension: 2_400,
                    compressionQuality: 0.84
                ) ?? data
                guard let image = NSImage(data: previewData) else {
                    preview = .unavailable("The image data could not be decoded.")
                    return
                }
                preview = .image(image)
            case .text:
                preview = .text(String(decoding: data, as: UTF8.self))
            case .video, .other:
                preview = .unavailable("Use Reveal to inspect this attachment safely.")
            }
        } catch {
            preview = .unavailable("The attachment could not be read.")
        }
    }
}

private struct ExpandedAttachmentPreview: View {
    let preview: Preview
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.space, modifiers: [])
                    .help("Close preview (Space or Escape)")
                    .accessibilityHint(
                        "Press Space or Escape to close the preview."
                    )
            }
            .padding()

            Divider()

            Group {
                switch preview {
                case let .image(image):
                    GeometryReader { proxy in
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(
                                width: proxy.size.width,
                                height: proxy.size.height
                            )
                    }
                    .padding(20)
                    .background(Color.black.opacity(0.88))
                case let .text(value):
                    ScrollView([.horizontal, .vertical]) {
                        Text(value)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(20)
                    }
                case let .video(url):
                    VideoAttachmentPlayer(url: url, height: previewWindowSize.height - 70)
                        .background(Color.black)
                case .idle, .loading, .unavailable:
                    ContentUnavailableView(
                        "Preview unavailable",
                        systemImage: "eye.slash"
                    )
                }
            }
        }
        .frame(
            width: previewWindowSize.width,
            height: previewWindowSize.height
        )
        .onExitCommand {
            dismiss()
        }
    }

    private var previewWindowSize: CGSize {
        let visibleSize = NSScreen.main?.visibleFrame.size
            ?? CGSize(width: 1_200, height: 900)
        return CGSize(
            width: min(max(visibleSize.width * 0.78, 680), 1_100),
            height: min(max(visibleSize.height * 0.78, 520), 820)
        )
    }
}

private struct VideoAttachmentPlayer: View {
    let url: URL
    let height: CGFloat
    @State private var player: AVPlayer

    init(url: URL, height: CGFloat) {
        self.url = url
        self.height = height
        _player = State(initialValue: AVPlayer(url: url))
    }

    var body: some View {
        VideoPlayer(player: player)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .onDisappear {
                player.pause()
            }
            .onChange(of: url) { _, newURL in
                player.replaceCurrentItem(
                    with: AVPlayerItem(url: newURL)
                )
            }
    }
}

private extension Preview {
    var canExpand: Bool {
        switch self {
        case .image, .text, .video:
            true
        case .idle, .loading, .unavailable:
            false
        }
    }
}

private enum Preview {
    case idle
    case loading
    case image(NSImage)
    case text(String)
    case video(URL)
    case unavailable(String)
}

private extension TestAttachmentKind {
    var systemImage: String {
        switch self {
        case .image: "photo"
        case .text: "doc.text"
        case .video: "video"
        case .other: "paperclip"
        }
    }

    var displayName: String {
        switch self {
        case .image: "Image"
        case .text: "Text"
        case .video: "Video"
        case .other: "Attachment"
        }
    }
}
