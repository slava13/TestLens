import Foundation

public struct ReportFile: Equatable, Sendable {
    public let relativePath: String
    public let contents: Data

    public init(relativePath: String, contents: Data) {
        self.relativePath = relativePath
        self.contents = contents
    }
}

public struct ReportBundle: Equatable, Sendable {
    public let files: [ReportFile]

    public init(files: [ReportFile]) {
        self.files = files
    }
}

public protocol ReportGenerating: Sendable {
    func generate(for run: TestRun) -> ReportBundle
}

public enum HTMLEscaper {
    public static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
}

public struct HTMLReportGenerator: ReportGenerating {
    public init() {}

    public func generate(for run: TestRun) -> ReportBundle {
        let attachmentAssets = prepareAttachmentAssets(for: run)
        return ReportBundle(
            files: [
                ReportFile(
                    relativePath: "index.html",
                    contents: Data(
                        renderHTML(
                            for: run,
                            attachmentAssets: attachmentAssets.presentations,
                            exportedAttachmentByteCount: attachmentAssets.totalByteCount
                        ).utf8
                    )
                ),
                ReportFile(
                    relativePath: "report.css",
                    contents: Data(Self.styles.utf8)
                ),
                ReportFile(
                    relativePath: "report.js",
                    contents: Data(Self.script.utf8)
                )
            ] + attachmentAssets.files
        )
    }

    private func renderHTML(
        for run: TestRun,
        attachmentAssets: [String: PreparedAttachmentAsset],
        exportedAttachmentByteCount: Int
    ) -> String {
        let counts = run.counts
        let resultClass = run.status.rawValue
        let generatedAt = ISO8601DateFormatter().string(from: Date())
        let duration = DurationFormatter.string(from: run.duration)
        let startTime = run.startedAt.map(DateFormatter.report.string(from:)) ?? "Not available"
        let suites = run.suites.map {
            renderSuite($0, attachmentAssets: attachmentAssets)
        }.joined(separator: "\n")
        let metadata = renderMetadata(run.environment)
        let attachmentSize = ByteCountFormatter.string(
            fromByteCount: Int64(exportedAttachmentByteCount),
            countStyle: .file
        )

        return """
        <!doctype html>
        <html lang="en">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <meta name="color-scheme" content="light dark">
          <title>\(HTMLEscaper.escape(run.name)) · TestLens</title>
          <link rel="stylesheet" href="report.css">
          <script src="report.js" defer></script>
        </head>
        <body>
          <header class="hero">
            <div class="hero__content">
              <div class="brand"><span class="brand__mark">TL</span> TestLens</div>
              <div class="result-pill result-pill--\(resultClass)">\(HTMLEscaper.escape(run.status.displayName))</div>
              <h1>\(HTMLEscaper.escape(run.name))</h1>
              <p class="hero__subtitle">\(HTMLEscaper.escape(run.environment.summary ?? run.sourceName))</p>
              <div class="hero__meta">
                <span>Started \(HTMLEscaper.escape(startTime))</span>
                <span>\(HTMLEscaper.escape(duration))</span>
                <span>\(counts.total) tests</span>
              </div>
            </div>
          </header>

          <main>
            <section class="metrics" aria-label="Run summary">
              \(metric(title: "Pass rate", value: PercentageFormatter.string(from: counts.passRate), tone: "accent"))
              \(metric(title: "Passed", value: String(counts.passed), tone: "passed"))
              \(metric(title: "Failed", value: String(counts.failed), tone: "failed"))
              \(metric(title: "Skipped", value: String(counts.skipped), tone: "skipped"))
              \(metric(title: "Duration", value: duration, tone: "neutral"))
            </section>

            \(metadata)

            <section class="results" aria-labelledby="results-title">
              <div class="section-heading">
                <div>
                  <p class="eyebrow">Test hierarchy</p>
                  <h2 id="results-title">Results</h2>
                </div>
                <div class="controls" role="search">
                  <label>
                    <span class="visually-hidden">Search tests</span>
                    <input id="test-search" type="search" placeholder="Search tests" autocomplete="off">
                  </label>
                  <label>
                    <span class="visually-hidden">Filter by status</span>
                    <select id="status-filter">
                      <option value="all">All statuses</option>
                      <option value="failed">Failed</option>
                      <option value="passed">Passed</option>
                      <option value="skipped">Skipped</option>
                      <option value="expectedFailure">Expected failures</option>
                      <option value="unknown">Unknown</option>
                    </select>
                  </label>
                  <div class="expansion-controls" aria-label="Hierarchy expansion controls">
                    <button id="expand-all" type="button">Expand all</button>
                    <button id="collapse-all" type="button">Collapse all</button>
                  </div>
                </div>
              </div>
              <p class="export-size">Attachment assets included in this report: \(HTMLEscaper.escape(attachmentSize))</p>
              <p class="keyboard-hint">Keyboard: Right opens a row, Up/Down navigates visible rows, Tab/Shift-Tab moves between tests, and Space toggles previews.</p>
              <p id="empty-filter" class="empty-filter" hidden>No tests match this filter.</p>
              <div id="test-results">
                \(suites)
              </div>
              <noscript><p class="noscript">Search and filtering require JavaScript. All results remain available below.</p></noscript>
            </section>
          </main>

          <footer>
            <span>Generated locally by TestLens</span>
            <span>\(HTMLEscaper.escape(generatedAt))</span>
          </footer>
        </body>
        </html>
        """
    }

    private func metric(title: String, value: String, tone: String) -> String {
        """
        <article class="metric metric--\(tone)">
          <p>\(HTMLEscaper.escape(title))</p>
          <strong>\(HTMLEscaper.escape(value))</strong>
        </article>
        """
    }

    private func renderMetadata(_ environment: TestEnvironment) -> String {
        let values: [(String, String?)] = [
            ("Device", environment.deviceName),
            ("Model", environment.modelName),
            ("Platform", environment.platform),
            ("OS", environment.osVersion),
            ("Architecture", environment.architecture),
            ("Configuration", environment.configurationName)
        ]
        let items = values.compactMap { label, value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return """
            <div><dt>\(HTMLEscaper.escape(label))</dt><dd>\(HTMLEscaper.escape(value))</dd></div>
            """
        }.joined(separator: "\n")

        guard !items.isEmpty else { return "" }
        return """
        <section class="metadata" aria-labelledby="environment-title">
          <p class="eyebrow">Environment</p>
          <h2 id="environment-title">Run context</h2>
          <dl>\(items)</dl>
        </section>
        """
    }

    private func renderSuite(
        _ suite: TestSuite,
        attachmentAssets: [String: PreparedAttachmentAsset]
    ) -> String {
        let nestedSuites = suite.suites.map {
            renderSuite($0, attachmentAssets: attachmentAssets)
        }.joined(separator: "\n")
        let tests = suite.tests.map {
            renderTest($0, attachmentAssets: attachmentAssets)
        }.joined(separator: "\n")
        let failedCount = suite.allTests.filter { $0.status == .failed }.count

        return """
        <details class="suite">
          <summary>
            <span>\(HTMLEscaper.escape(suite.name))</span>
            <span class="suite__counts">\(suite.allTests.count) tests\(failedCount > 0 ? " · \(failedCount) failed" : "")</span>
          </summary>
          <div class="suite__content">
            \(tests)
            \(nestedSuites)
          </div>
        </details>
        """
    }

    private func renderTest(
        _ test: TestCase,
        attachmentAssets: [String: PreparedAttachmentAsset]
    ) -> String {
        let status = test.status.rawValue
        let searchText = [
            test.name,
            test.failure?.message,
            test.tags.joined(separator: " ")
        ].compactMap { $0 }.joined(separator: " ").lowercased()
        let failure = renderFailure(test.failure)
        let tags = test.tags.isEmpty ? "" : """
        <div class="tags">\(test.tags.map { "<span>\(HTMLEscaper.escape($0))</span>" }.joined())</div>
        """
        let activities = renderActivities(test.activities)
        let attachments = renderAttachments(
            test.attachments,
            testIdentifier: test.id,
            attachmentAssets: attachmentAssets
        )

        return """
        <details class="test-card" data-test data-status="\(status)" data-search="\(HTMLEscaper.escape(searchText))">
          <summary class="test-card__heading">
            <span class="status-dot status-dot--\(status)" aria-hidden="true"></span>
            <div>
              <h3>\(HTMLEscaper.escape(test.name))</h3>
              <p>\(HTMLEscaper.escape(test.status.displayName)) · \(HTMLEscaper.escape(DurationFormatter.string(from: test.duration)))</p>
            </div>
          </summary>
          <div class="test-card__content">
            \(tags)
            \(failure)
            \(activities)
            \(attachments)
          </div>
        </details>
        """
    }

    private func renderFailure(_ failure: TestFailure?) -> String {
        guard let failure else { return "" }
        let location: String
        if let source = failure.sourceLocation {
            let suffix = source.line.map { ":\($0)" } ?? ""
            location = "<p class=\"source-location\">\(HTMLEscaper.escape(source.filename + suffix))</p>"
        } else {
            location = ""
        }

        return """
        <div class="failure">
          <p class="failure__label">Failure</p>
          <pre><code>\(HTMLEscaper.escape(failure.message))</code></pre>
          \(location)
        </div>
        """
    }

    private func renderActivities(_ activities: [TestActivity]) -> String {
        guard !activities.isEmpty else { return "" }
        return """
        <div class="activities">
          <p class="subsection-label">Activity hierarchy</p>
          <ol class="activity-tree">
            \(activities.map(renderActivity).joined())
          </ol>
        </div>
        """
    }

    private func renderActivity(_ activity: TestActivity) -> String {
        let failureClass = activity.isAssociatedWithFailure ? " activity-node--failed" : ""
        let failureLabel = activity.isAssociatedWithFailure
            ? "<strong>Failed here</strong>"
            : ""
        let attachmentNames = activity.attachmentNames.isEmpty
            ? ""
            : "<span class=\"activity-attachments\">📎 \(HTMLEscaper.escape(activity.attachmentNames.joined(separator: ", ")))</span>"
        let children = activity.children.isEmpty
            ? ""
            : "<ol>\(activity.children.map(renderActivity).joined())</ol>"

        return """
        <li class="activity-node\(failureClass)">
          <div><span>\(HTMLEscaper.escape(activity.title))</span>\(failureLabel)\(attachmentNames)</div>
          \(children)
        </li>
        """
    }

    private func renderAttachments(
        _ attachments: [TestAttachment],
        testIdentifier: String,
        attachmentAssets: [String: PreparedAttachmentAsset]
    ) -> String {
        guard !attachments.isEmpty else { return "" }
        let items = attachments.map { attachment -> String in
            let key = attachmentKey(
                testIdentifier: testIdentifier,
                attachmentIdentifier: attachment.id
            )
            guard let asset = attachmentAssets[key] else {
                return "<li>\(HTMLEscaper.escape(attachment.name))</li>"
            }

            if attachment.kind == .image {
                return """
                <li class="attachment-preview">
                  <details class="attachment-disclosure">
                    <summary>Image · \(HTMLEscaper.escape(attachment.name))</summary>
                    <figure>
                      <a href="\(HTMLEscaper.escape(asset.relativePath))" target="_blank" rel="noopener">
                        <img src="\(HTMLEscaper.escape(asset.relativePath))" alt="\(HTMLEscaper.escape(attachment.name))" loading="lazy">
                      </a>
                      <figcaption>Optimized for this report</figcaption>
                    </figure>
                    \(renderAttachmentActions(for: asset, openLabel: "Open image"))
                  </details>
                </li>
                """
            }

            if attachment.kind == .video {
                return """
                <li class="attachment-video">
                  <details class="attachment-disclosure">
                    <summary>Video · \(HTMLEscaper.escape(attachment.name))</summary>
                    <video controls preload="metadata">
                      <source src="\(HTMLEscaper.escape(asset.relativePath))" type="\(asset.mediaType ?? "video/mp4")">
                      Your browser cannot preview this video.
                    </video>
                    \(renderAttachmentActions(for: asset, openLabel: "Open video"))
                  </details>
                </li>
                """
            }

            let textPreview: String
            if let preview = asset.textPreview {
                textPreview = """
                <pre><code>\(HTMLEscaper.escape(preview))</code></pre>
                """
            } else {
                textPreview = ""
            }
            return """
            <li class="attachment-text">
              <details class="attachment-disclosure text-preview">
                <summary>Text · \(HTMLEscaper.escape(attachment.name))</summary>
                \(textPreview)
                \(renderAttachmentActions(for: asset, openLabel: "Open complete text attachment"))
              </details>
            </li>
            """
        }.joined()

        return """
        <div class="attachments">
          <p class="subsection-label">Attachments</p>
          <ul>\(items)</ul>
        </div>
        """
    }

    private func renderAttachmentActions(
        for asset: PreparedAttachmentAsset,
        openLabel: String
    ) -> String {
        let path = HTMLEscaper.escape(asset.relativePath)
        return """
        <div class="attachment-actions">
          <a class="attachment-open" href="\(path)" target="_blank" rel="noopener">\(openLabel)</a>
          <button class="attachment-reveal" type="button" data-attachment-path="\(path)">Reveal in Finder</button>
        </div>
        """
    }

    private func prepareAttachmentAssets(
        for run: TestRun
    ) -> PreparedAttachmentAssets {
        var presentations: [String: PreparedAttachmentAsset] = [:]
        var assetsBySourcePath: [String: PreparedAttachmentAsset] = [:]
        var files: [ReportFile] = []
        var index = 0
        var totalByteCount = 0

        for test in run.allTests {
            for attachment in test.attachments {
                let maximumByteCount =
                    AttachmentAssetPolicy.maximumExportByteCount(
                        for: attachment.kind
                    )
                guard let maximumByteCount,
                      let sourceURL = attachment.fileURL else {
                    continue
                }

                let attachmentKey = attachmentKey(
                    testIdentifier: test.id,
                    attachmentIdentifier: attachment.id
                )
                let sourceKey = [
                    attachment.kind.rawValue,
                    sourceURL.standardizedFileURL.path
                ].joined(separator: ":")
                if let existingAsset = assetsBySourcePath[sourceKey] {
                    presentations[attachmentKey] = existingAsset
                    continue
                }

                guard (attachment.byteCount ?? 0) <= maximumByteCount,
                      let sourceData = try? Data(
                        contentsOf: sourceURL,
                        options: .mappedIfSafe
                      ),
                      sourceData.count <= maximumByteCount else {
                    continue
                }

                index += 1
                let sourceName = sourceURL.deletingPathExtension().lastPathComponent
                let safeName = SafeFilename
                    .make(from: sourceName, fallback: "attachment")
                    .replacingOccurrences(of: " ", with: "-")
                let data: Data
                let extensionSuffix: String
                if attachment.kind == .text {
                    data = sourceData
                    extensionSuffix = ".txt"
                } else if attachment.kind == .image,
                          let optimized = ImageAssetOptimizer.optimizedJPEG(
                            from: sourceData,
                            maxPixelDimension: 1_600,
                            compressionQuality: 0.76
                          ),
                          optimized.count < sourceData.count {
                    data = optimized
                    extensionSuffix = ".jpg"
                } else {
                    data = sourceData
                    let fileExtension = sourceURL.pathExtension.lowercased()
                    extensionSuffix = fileExtension.isEmpty ? "" : ".\(fileExtension)"
                }
                let relativePath = "assets/\(index)-\(safeName)\(extensionSuffix)"
                let preparedAsset = PreparedAttachmentAsset(
                    relativePath: relativePath,
                    textPreview: attachment.kind == .text
                        ? String(decoding: data.prefix(32_000), as: UTF8.self)
                        : nil,
                    mediaType: attachment.kind == .video
                        ? videoMediaType(for: sourceURL)
                        : nil
                )
                presentations[attachmentKey] = preparedAsset
                assetsBySourcePath[sourceKey] = preparedAsset
                files.append(
                    ReportFile(relativePath: relativePath, contents: data)
                )
                totalByteCount += data.count
            }
        }
        return PreparedAttachmentAssets(
            presentations: presentations,
            files: files,
            totalByteCount: totalByteCount
        )
    }

    private func attachmentKey(
        testIdentifier: String,
        attachmentIdentifier: String
    ) -> String {
        "\(testIdentifier)\u{001F}\(attachmentIdentifier)"
    }

    private func videoMediaType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "mov":
            "video/quicktime"
        case "m4v":
            "video/x-m4v"
        default:
            "video/mp4"
        }
    }
}

private struct PreparedAttachmentAssets {
    let presentations: [String: PreparedAttachmentAsset]
    let files: [ReportFile]
    let totalByteCount: Int
}

private struct PreparedAttachmentAsset {
    let relativePath: String
    let textPreview: String?
    let mediaType: String?
}

private enum DurationFormatter {
    static func string(from duration: TimeInterval) -> String {
        guard duration.isFinite, duration >= 0 else { return "—" }
        if duration < 1 {
            return String(format: "%.0f ms", duration * 1_000)
        }
        if duration < 60 {
            return String(format: duration < 10 ? "%.2f s" : "%.1f s", duration)
        }
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return "\(minutes)m \(seconds)s"
    }
}

private enum PercentageFormatter {
    static func string(from value: Double) -> String {
        guard value.isFinite else { return "0%" }
        return String(format: "%.1f%%", value * 100)
    }
}

private extension DateFormatter {
    static var report: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }
}

private extension HTMLReportGenerator {
    static let styles = """
    :root {
      color-scheme: light dark;
      --background: #f5f7fb;
      --surface: rgba(255,255,255,.92);
      --surface-strong: #ffffff;
      --text: #172033;
      --muted: #687086;
      --border: #dfe4ef;
      --accent: #5b5ce2;
      --accent-soft: #ededff;
      --passed: #0f9f6e;
      --passed-soft: #e7f8f1;
      --failed: #dc3654;
      --failed-soft: #ffedf1;
      --skipped: #b57513;
      --skipped-soft: #fff5dc;
      --shadow: 0 18px 55px rgba(34, 43, 77, .09);
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      background: var(--background);
      color: var(--text);
      font: 15px/1.55 -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
    }
    .hero {
      padding: 54px 24px 92px;
      color: white;
      background:
        radial-gradient(circle at 82% 12%, rgba(113, 255, 211, .2), transparent 31%),
        linear-gradient(130deg, #20235d, #5054c8 58%, #236d8b);
    }
    .hero__content, main, footer { width: min(1120px, calc(100% - 40px)); margin: auto; }
    .brand { display: flex; align-items: center; gap: 10px; font-weight: 650; letter-spacing: .02em; }
    .brand__mark {
      display: grid; place-items: center; width: 34px; height: 34px; border-radius: 10px;
      background: rgba(255,255,255,.17); border: 1px solid rgba(255,255,255,.3); font-size: 12px;
    }
    .result-pill {
      display: inline-flex; margin-top: 42px; padding: 6px 10px; border-radius: 999px;
      background: rgba(255,255,255,.14); border: 1px solid rgba(255,255,255,.2); font-size: 13px;
    }
    .hero h1 { max-width: 760px; margin: 14px 0 4px; font-size: clamp(36px, 6vw, 66px); line-height: 1.05; letter-spacing: -.045em; }
    .hero__subtitle { max-width: 740px; margin: 12px 0 24px; color: rgba(255,255,255,.76); font-size: 17px; }
    .hero__meta { display: flex; flex-wrap: wrap; gap: 8px 24px; color: rgba(255,255,255,.72); }
    main { margin-top: -48px; }
    .metrics { display: grid; grid-template-columns: repeat(5, 1fr); gap: 12px; }
    .metric, .metadata, .results {
      background: var(--surface); border: 1px solid rgba(255,255,255,.56); box-shadow: var(--shadow); backdrop-filter: blur(18px);
    }
    .metric { min-width: 0; padding: 20px; border-radius: 18px; }
    .metric p { margin: 0 0 9px; color: var(--muted); font-size: 13px; }
    .metric strong { font-size: clamp(21px, 3vw, 30px); letter-spacing: -.035em; }
    .metric--passed strong { color: var(--passed); }
    .metric--failed strong { color: var(--failed); }
    .metric--skipped strong { color: var(--skipped); }
    .metric--accent strong { color: var(--accent); }
    .metadata, .results { margin-top: 20px; padding: 28px; border-radius: 22px; }
    .eyebrow { margin: 0; color: var(--accent); font-size: 12px; font-weight: 700; letter-spacing: .11em; text-transform: uppercase; }
    h2 { margin: 3px 0 20px; font-size: 26px; letter-spacing: -.025em; }
    .metadata dl { display: grid; grid-template-columns: repeat(3, 1fr); gap: 20px; margin: 0; }
    .metadata dl div { padding-left: 14px; border-left: 2px solid var(--border); }
    .metadata dt { color: var(--muted); font-size: 12px; }
    .metadata dd { margin: 3px 0 0; font-weight: 600; }
    .section-heading { display: flex; align-items: end; justify-content: space-between; gap: 24px; }
    .controls { display: flex; gap: 8px; margin-bottom: 20px; }
    input, select {
      min-height: 40px; padding: 8px 12px; color: var(--text); background: var(--surface-strong);
      border: 1px solid var(--border); border-radius: 10px; font: inherit;
    }
    button {
      min-height: 40px; padding: 8px 11px; color: var(--accent); background: var(--accent-soft);
      border: 1px solid color-mix(in srgb, var(--accent) 24%, transparent); border-radius: 10px;
      font: 600 13px/1 -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; cursor: pointer;
    }
    button:hover { filter: brightness(.98); }
    input { width: min(250px, 40vw); }
    input:focus, select:focus, button:focus { outline: 3px solid var(--accent-soft); border-color: var(--accent); }
    .expansion-controls { display: flex; gap: 6px; }
    .export-size { margin: -10px 0 4px; color: var(--muted); font-size: 12px; }
    .keyboard-hint { margin: 0 0 14px; color: var(--muted); font-size: 12px; }
    .suite { margin-top: 10px; border: 1px solid var(--border); border-radius: 14px; overflow: hidden; background: var(--surface-strong); }
    .suite[hidden] { display: none; }
    .suite > summary { display: flex; justify-content: space-between; gap: 12px; padding: 15px 17px; cursor: pointer; font-weight: 650; }
    .suite > summary:hover { background: var(--accent-soft); }
    .suite__counts { color: var(--muted); font-size: 13px; font-weight: 450; }
    .suite__content { padding: 0 12px 12px; }
    .suite .suite { margin-left: 14px; }
    .test-card { margin-top: 9px; border-radius: 12px; background: var(--background); border: 1px solid transparent; overflow: hidden; }
    .test-card[hidden] { display: none; }
    .test-card__heading { display: flex; gap: 11px; align-items: flex-start; padding: 15px; cursor: pointer; list-style: none; }
    .test-card__heading::-webkit-details-marker { display: none; }
    .test-card__heading::after { content: "+"; margin-left: auto; color: var(--muted); font-size: 20px; line-height: 1; }
    .test-card[open] > .test-card__heading::after { content: "−"; }
    .test-card__heading:hover { background: var(--accent-soft); }
    .test-card__content { padding: 0 15px 15px; }
    .test-card h3 { margin: 0; font-size: 15px; overflow-wrap: anywhere; }
    .test-card__heading p { margin: 2px 0 0; color: var(--muted); font-size: 12px; }
    .status-dot { flex: 0 0 auto; width: 9px; height: 9px; margin-top: 7px; border-radius: 50%; background: var(--muted); }
    .status-dot--passed { background: var(--passed); }
    .status-dot--failed { background: var(--failed); box-shadow: 0 0 0 4px var(--failed-soft); }
    .status-dot--skipped, .status-dot--expectedFailure { background: var(--skipped); }
    .failure { margin: 14px 0 0 20px; padding: 13px; border: 1px solid color-mix(in srgb, var(--failed) 22%, transparent); border-radius: 10px; background: var(--failed-soft); }
    .failure__label { margin: 0 0 6px; color: var(--failed); font-size: 11px; font-weight: 750; text-transform: uppercase; letter-spacing: .09em; }
    pre { margin: 0; white-space: pre-wrap; overflow-wrap: anywhere; font: 12px/1.55 ui-monospace, SFMono-Regular, Menlo, monospace; }
    .source-location { margin: 8px 0 0; color: var(--muted); font: 12px ui-monospace, SFMono-Regular, Menlo, monospace; }
    .tags { display: flex; gap: 5px; margin: 10px 0 0 20px; }
    .tags span { padding: 3px 7px; border-radius: 6px; background: var(--accent-soft); color: var(--accent); font-size: 11px; }
    .attachments { margin: 12px 0 0 20px; color: var(--muted); font-size: 12px; }
    .attachments p, .attachments ul { margin: 0; }
    .attachments ul { padding-left: 18px; }
    .attachments a { color: var(--accent); }
    .subsection-label { margin: 0 0 7px; color: var(--muted); font-size: 11px; font-weight: 750; letter-spacing: .08em; text-transform: uppercase; }
    .activities { margin: 14px 0 0 20px; }
    .activity-tree, .activity-tree ol { margin: 0; padding-left: 22px; list-style: none; }
    .activity-node { position: relative; margin: 5px 0; }
    .activity-node::before { content: ""; position: absolute; width: 7px; height: 7px; left: -15px; top: 8px; border-radius: 50%; background: var(--muted); }
    .activity-node > div { display: flex; flex-wrap: wrap; align-items: center; gap: 7px; padding: 5px 8px; border-radius: 7px; font-size: 12px; }
    .activity-node--failed > div { background: var(--failed-soft); }
    .activity-node--failed::before { background: var(--failed); }
    .activity-node strong { color: var(--failed); font-size: 10px; text-transform: uppercase; letter-spacing: .06em; }
    .activity-attachments { color: var(--muted); font-size: 11px; }
    .attachment-preview { list-style: none; margin: 10px 0 12px -18px; }
    .attachment-preview figure { margin: 10px 0 0; }
    .attachment-preview img { display: block; width: min(100%, 760px); max-height: 520px; object-fit: contain; border-radius: 9px; border: 1px solid var(--border); background: var(--surface-strong); }
    .attachment-preview figcaption { margin-top: 5px; color: var(--muted); }
    .attachment-preview a { display: inline-block; }
    .attachment-text, .attachment-video { margin: 8px 0; }
    .attachment-disclosure { border: 1px solid var(--border); border-radius: 8px; overflow: hidden; }
    .attachment-disclosure > summary { padding: 9px 11px; cursor: pointer; color: var(--accent); background: var(--surface-strong); font-weight: 600; }
    .attachment-disclosure > summary:focus { outline: 3px solid var(--accent-soft); outline-offset: -3px; }
    .text-preview pre { max-height: 260px; margin: 0; padding: 10px; overflow: auto; color: var(--text); background: var(--background); }
    .attachment-actions { display: flex; flex-wrap: wrap; align-items: center; gap: 7px; padding: 9px 11px; }
    .attachment-open { display: inline-block; }
    .attachment-reveal { padding: 7px 10px; font-size: 12px; }
    .attachment-reveal[hidden] { display: none; }
    .attachment-video video { display: block; width: min(100%, 800px); max-height: 520px; margin-top: 10px; background: #000; }
    .empty-filter, .noscript { padding: 20px; text-align: center; color: var(--muted); }
    footer { display: flex; justify-content: space-between; gap: 20px; padding: 32px 0 44px; color: var(--muted); font-size: 12px; }
    .visually-hidden { position: absolute; width: 1px; height: 1px; padding: 0; margin: -1px; overflow: hidden; clip: rect(0,0,0,0); white-space: nowrap; border: 0; }
    @media (max-width: 850px) {
      .metrics { grid-template-columns: repeat(2, 1fr); }
      .metric:first-child { grid-column: span 2; }
      .metadata dl { grid-template-columns: repeat(2, 1fr); }
      .section-heading { align-items: stretch; flex-direction: column; gap: 0; }
      .controls { flex-wrap: wrap; }
      .expansion-controls { width: 100%; }
      input { width: min(100%, 320px); }
    }
    @media (max-width: 540px) {
      .hero { padding-top: 30px; }
      .hero__content, main, footer { width: min(100% - 24px, 1120px); }
      .metrics { gap: 8px; }
      .metric, .metadata, .results { padding: 18px; border-radius: 16px; }
      .metadata dl { grid-template-columns: 1fr; }
      .controls, .controls label, input, select, .expansion-controls button { width: 100%; }
      footer { flex-direction: column; }
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --background: #10121a; --surface: rgba(29,32,45,.92); --surface-strong: #202330;
        --text: #f2f4fb; --muted: #a2a9bb; --border: #34394b; --accent: #a8a8ff;
        --accent-soft: #2d2e55; --passed: #62d7ad; --passed-soft: #153a31;
        --failed: #ff7690; --failed-soft: #431f2a; --skipped: #f0bd61; --skipped-soft: #3a301c;
        --shadow: 0 18px 55px rgba(0,0,0,.26);
      }
    }
    """

    static let script = """
    (() => {
      const search = document.querySelector('#test-search');
      const status = document.querySelector('#status-filter');
      const tests = [...document.querySelectorAll('[data-test]')];
      const empty = document.querySelector('#empty-filter');
      const expandAll = document.querySelector('#expand-all');
      const collapseAll = document.querySelector('#collapse-all');
      const rowSelector = '.suite > summary, .test-card > summary, .attachment-disclosure > summary';
      const revealButtons = [...document.querySelectorAll('.attachment-reveal')];

      const allRows = () => [...document.querySelectorAll(rowSelector)];
      const isNavigableRow = (row) => {
        if (row.closest('[hidden]')) return false;

        let ancestorDetails = row.parentElement?.parentElement?.closest('details');
        while (ancestorDetails) {
          if (!ancestorDetails.open) return false;
          ancestorDetails = ancestorDetails.parentElement?.closest('details');
        }
        return true;
      };
      const visibleRows = () => allRows().filter(isNavigableRow);
      const visibleTestRows = () => {
        return [...document.querySelectorAll('.test-card > summary')]
          .filter(isNavigableRow);
      };
      const selectKeyboardRow = (row) => {
        allRows().forEach((candidate) => candidate.tabIndex = candidate === row ? 0 : -1);
      };
      const focusKeyboardRow = (row) => {
        if (!row) return;
        selectKeyboardRow(row);
        row.focus({ preventScroll: true });
        row.scrollIntoView({ block: 'nearest', inline: 'nearest' });
      };
      const focusRelativeRow = (current, offset) => {
        const rows = visibleRows();
        const index = rows.indexOf(current);
        const targetIndex = index < 0
          ? (offset < 0 ? rows.length - 1 : 0)
          : Math.min(Math.max(index + offset, 0), rows.length - 1);
        focusKeyboardRow(rows[targetIndex]);
      };
      const focusRelativeTest = (currentTestRow, offset) => {
        const rows = visibleTestRows();
        const currentIndex = rows.indexOf(currentTestRow);
        const targetIndex = currentIndex + offset;
        if (currentIndex < 0 || targetIndex < 0 || targetIndex >= rows.length) {
          return false;
        }
        focusKeyboardRow(rows[targetIndex]);
        return true;
      };
      const refreshRovingTabIndex = () => {
        const activeRow = document.activeElement?.matches?.(rowSelector)
          ? document.activeElement
          : null;
        const rows = visibleRows();
        selectKeyboardRow(
          activeRow && isNavigableRow(activeRow)
            ? activeRow
            : rows[0]
        );
      };

      const applyFilters = () => {
        const query = search.value.trim().toLowerCase();
        const selectedStatus = status.value;
        let visible = 0;

        tests.forEach((test) => {
          const matchesText = !query || test.dataset.search.includes(query);
          const matchesStatus = selectedStatus === 'all' || test.dataset.status === selectedStatus;
          test.hidden = !(matchesText && matchesStatus);
          if ((query || selectedStatus !== 'all') && !test.hidden) test.open = false;
          if (!test.hidden) visible += 1;
        });

        document.querySelectorAll('.suite').forEach((suite) => {
          const hasVisibleTest = [...suite.querySelectorAll(':scope [data-test]')].some((test) => !test.hidden);
          suite.hidden = !hasVisibleTest;
          if ((query || selectedStatus !== 'all') && hasVisibleTest) suite.open = true;
        });

        empty.hidden = visible !== 0;
        refreshRovingTabIndex();
      };

      search.addEventListener('input', applyFilters);
      status.addEventListener('change', applyFilters);
      revealButtons.forEach((button) => {
        button.hidden = window.location.protocol !== 'file:';
      });
      expandAll.addEventListener('click', () => {
        document.querySelectorAll('.suite, .test-card, .attachment-disclosure').forEach((item) => {
          if (!item.hidden) item.open = true;
        });
        refreshRovingTabIndex();
      });
      collapseAll.addEventListener('click', () => {
        document.querySelectorAll('.suite, .test-card, .attachment-disclosure').forEach((item) => {
          item.open = false;
        });
        refreshRovingTabIndex();
      });

      const initialRow = visibleRows()[0];
      if (initialRow) selectKeyboardRow(initialRow);

      document.addEventListener('focusin', (event) => {
        if (event.target.matches(rowSelector)) selectKeyboardRow(event.target);
      });

      document.addEventListener('click', (event) => {
        if (!(event.target instanceof Element)) return;
        const button = event.target.closest('.attachment-reveal');
        if (!button || window.location.protocol !== 'file:') return;

        const attachmentURL = new URL(
          button.dataset.attachmentPath,
          window.location.href
        );
        if (attachmentURL.protocol !== 'file:') return;

        const deepLink = new URL('testlens://reveal');
        deepLink.searchParams.set('url', attachmentURL.href);
        window.location.href = deepLink.href;
      });

      document.addEventListener('keydown', (event) => {
        const currentTest = event.target?.closest?.('[data-test]');
        if (event.key === 'Tab' && currentTest) {
          const currentTestRow = currentTest.querySelector(':scope > summary');
          const moved = focusRelativeTest(
            currentTestRow,
            event.shiftKey ? -1 : 1
          );
          if (moved) event.preventDefault();
          return;
        }

        const row = event.target?.closest?.(rowSelector);
        if (!row) return;
        const details = row.parentElement;

        if (event.key === 'ArrowDown') {
          event.preventDefault();
          focusRelativeRow(row, 1);
        } else if (event.key === 'ArrowUp') {
          event.preventDefault();
          focusRelativeRow(row, -1);
        } else if (event.key === 'ArrowRight') {
          event.preventDefault();
          if (!details.open) {
            details.open = true;
          } else {
            const child = visibleRows().find((candidate) => {
              return candidate !== row && details.contains(candidate);
            });
            focusKeyboardRow(child);
          }
        } else if (event.key === 'ArrowLeft') {
          event.preventDefault();
          if (details.open) {
            details.open = false;
          } else {
            const parentDetails = details.parentElement.closest('.suite, .test-card, .attachment-disclosure');
            const parentRow = parentDetails?.querySelector(':scope > summary');
            focusKeyboardRow(parentRow);
          }
        } else if (event.key === ' ') {
          event.preventDefault();
          details.open = !details.open;
        } else if (event.key === 'Home') {
          event.preventDefault();
          focusKeyboardRow(visibleRows()[0]);
        } else if (event.key === 'End') {
          event.preventDefault();
          const rows = visibleRows();
          focusKeyboardRow(rows[rows.length - 1]);
        }
      });
    })();
    """
}
