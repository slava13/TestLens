public enum AttachmentAssetPolicy {
    public static func maximumExportByteCount(
        for kind: TestAttachmentKind
    ) -> Int? {
        switch kind {
        case .image, .text:
            40_000_000
        case .video:
            250_000_000
        case .other:
            nil
        }
    }

    public static func maximumInMemoryPreviewByteCount(
        for kind: TestAttachmentKind
    ) -> Int? {
        switch kind {
        case .image:
            40_000_000
        case .text:
            512_000
        case .video, .other:
            nil
        }
    }
}
