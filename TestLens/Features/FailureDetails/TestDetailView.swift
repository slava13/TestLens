import SwiftUI
import TestLensCore

struct TestDetailView: View {
    let test: TestCase

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                if let failure = test.failure {
                    failurePanel(failure)
                } else {
                    successPanel
                }

                if !test.attachments.isEmpty {
                    attachmentsPanel
                } else if !referencedAttachmentNames.isEmpty {
                    unavailableAttachmentsPanel
                }

                if !test.activities.isEmpty {
                    FailureActivityHierarchy(
                        activities: test.activities,
                        previewableAttachmentNames: Set(
                            test.attachments.map { $0.name.lowercased() }
                        )
                    )
                }

                if !test.tags.isEmpty {
                    tagsPanel
                }
            }
            .padding(30)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle(test.name)
    }

    private var header: some View {
        TestLensPanel {
            VStack(alignment: .leading, spacing: 14) {
                StatusBadge(status: test.status)
                Text(test.name)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .textSelection(.enabled)
                Label(
                    TestLensFormatters.duration(test.duration),
                    systemImage: "timer"
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func failurePanel(_ failure: TestFailure) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Failure", systemImage: "exclamationmark.triangle.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.red)

            Text(failure.message)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.red.opacity(0.07), in: RoundedRectangle(cornerRadius: 11))

            if let source = failure.sourceLocation {
                HStack(spacing: 8) {
                    Image(systemName: "doc.text")
                    Text(sourceDescription(source))
                        .textSelection(.enabled)
                }
                .font(.callout.monospaced())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Source location \(sourceDescription(source))")
            }
        }
        .padding(20)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.red.opacity(0.24), lineWidth: 1)
        }
    }

    private var successPanel: some View {
        TestLensPanel {
            HStack(spacing: 14) {
                Image(systemName: test.status.systemImage)
                    .font(.title)
                    .foregroundStyle(test.status.color)
                VStack(alignment: .leading, spacing: 3) {
                    Text(test.status == .passed ? "Test completed successfully" : "No failure details reported")
                        .font(.headline)
                    Text("The result bundle did not include a failure message for this case.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var attachmentsPanel: some View {
        TestLensPanel {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Label("Attachments", systemImage: "paperclip")
                        .font(.title3.weight(.semibold))
                    Spacer()
                    Text(attachmentSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text("Supported attachment files are copied into website exports. Images are compressed when that saves space, so this is an upper-bound estimate.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(sortedAttachments) { attachment in
                    AttachmentPreviewCard(attachment: attachment)
                }
            }
        }
    }

    private var unavailableAttachmentsPanel: some View {
        TestLensPanel {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Attachment files unavailable")
                        .font(.headline)
                    Text("This test contains attachment references, but xcresulttool did not provide extractable files. Re-import the bundle with the latest TestLens build to retry failed-test attachment extraction.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(referencedAttachmentNames.joined(separator: ", "))
                        .font(.caption.monospaced())
                        .foregroundStyle(.tertiary)
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var tagsPanel: some View {
        TestLensPanel {
            VStack(alignment: .leading, spacing: 12) {
                Label("Tags", systemImage: "tag")
                    .font(.headline)
                HStack {
                    ForEach(test.tags, id: \.self) { tag in
                        Text(tag)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(.tint.opacity(0.1), in: Capsule())
                            .foregroundStyle(.tint)
                    }
                }
            }
        }
    }

    private func sourceDescription(_ source: SourceLocation) -> String {
        var value = source.filename
        if let line = source.line {
            value += ":\(line)"
        }
        if let column = source.column {
            value += ":\(column)"
        }
        return value
    }

    private var sortedAttachments: [TestAttachment] {
        test.attachments.sorted {
            if $0.isAssociatedWithFailure != $1.isAssociatedWithFailure {
                return $0.isAssociatedWithFailure
            }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private var attachmentSummary: String {
        let exportable = test.attachments.filter {
            let maximumByteCount =
                AttachmentAssetPolicy.maximumExportByteCount(
                    for: $0.kind
                )
            guard let maximumByteCount else {
                return false
            }
            return $0.fileURL != nil
                && ($0.byteCount ?? 0) <= maximumByteCount
        }
        let byteCount = exportable.compactMap(\.byteCount).reduce(0, +)
        let size = ByteCountFormatter.string(
            fromByteCount: Int64(byteCount),
            countStyle: .file
        )
        return "\(test.attachments.count) total · up to \(size) exportable"
    }

    private var referencedAttachmentNames: [String] {
        var seen = Set<String>()
        return test.activities
            .flatMap(\.allAttachmentNames)
            .filter { seen.insert($0).inserted }
    }
}

private extension TestActivity {
    var allAttachmentNames: [String] {
        attachmentNames + children.flatMap(\.allAttachmentNames)
    }
}
