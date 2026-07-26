# TestLens

TestLens is a local-first macOS application for exploring Xcode test results and turning `.xcresult` bundles into polished, interactive HTML reports.

It gives developers and QA engineers a focused view of test health, failure activity, screenshots, hierarchy dumps, logs, and screen recordings—without uploading test data or requiring Xcode to read the exported report.

> **Project status:** TestLens is under active development. The native inspection workflow and website-report export are functional; distribution, CLI support, and direct CI integrations are planned.

## HTML report

TestLens exports a self-contained website bundle with run metrics, environment metadata, a searchable test hierarchy, failure details, and supported attachments.

![TestLens HTML report showing run metrics, environment information, and a collapsed test hierarchy](docs/images/testlens-html-report-overview.png)

*A responsive report overview with pass rate, status totals, duration, run context, search, filtering, and hierarchy controls.*

Report features include:

- Responsive desktop and mobile layouts.
- Automatic light and dark appearance.
- Passed, failed, skipped, duration, and pass-rate summaries.
- Device, operating system, architecture, and configuration metadata.
- Search and status filtering.
- Collapsed-by-default suites, tests, and attachments.
- Per-row disclosure plus **Expand all** and **Collapse all** controls.
- Failure messages, source locations, tags, and activity hierarchies.
- Safe image, text, and MP4 attachment previews.
- Keyboard navigation through suites, tests, and attachments.
- Readable test content when JavaScript is unavailable.
- Relative assets suitable for local use or publishing as a CI artifact.

### Attachment previews

Failed-test attachments remain grouped by type and collapsed until needed, keeping large reports easy to scan.

![Collapsed text, image, and video attachment rows in an exported TestLens report](docs/images/testlens-html-report-attachments.png)

Supported exported attachments:

- Screenshots and other image attachments.
- Hierarchy dumps, logs, and bounded plain-text files.
- MP4, MOV, and M4V recordings supported by the browser.

Oversized screenshots are resized and JPEG-compressed when doing so produces a smaller asset. Duplicate references to the same extracted file reuse one exported asset.

### HTML keyboard controls

| Key | Action |
| --- | --- |
| `Up` / `Down` | Move through visible hierarchy rows |
| `Right` | Expand the focused row or enter its first visible child |
| `Left` | Collapse the focused row or return to its parent |
| `Space` | Open or close the focused attachment preview |
| `Tab` / `Shift-Tab` | Move between visible test groups |
| `Home` / `End` | Move to the first or last visible row |

## Native macOS experience

The TestLens app provides the complete local workflow:

- Open an `.xcresult` using the file picker, drag and drop, or `Command-O`.
- Explore a built-in synthetic report without a fixture bundle.
- Browse run metrics and environment information.
- Search and filter tests in the sidebar.
- Inspect failure messages and the activity step associated with the failure.
- Navigate deeply nested activity hierarchies with the keyboard.
- Preview screenshots, text attachments, and screen recordings.
- Fit large screenshots to the available display while retaining a full-size option.
- Reset the current result and load another bundle.
- Export the complete result as a website report.

## Usage

1. Open `TestLens.xcodeproj` in Xcode.
2. Run the **TestLens** scheme.
3. Choose or drop an `.xcresult` bundle onto the import screen.
4. Select a test to inspect its result, failure activity, and attachments.
5. Choose **Export Website** and select a destination folder.
6. Open the generated `index.html` locally or publish the complete folder as a CI artifact.

An exported report has the following structure:

```text
TestLens Report/
├── index.html
├── report.css
├── report.js
└── assets/
    ├── screenshots
    ├── text attachments
    └── recordings
```

The report folder is portable, but all files must remain together for styles, interactions, and attachments to work.

## Requirements

- macOS 14 or later.
- Xcode with the schema-versioned `xcresulttool` `0.1.0` interface.
- Swift 6 toolchain for the reusable core package.

The first developer-tool release is intentionally not sandboxed because it launches Apple’s local `xcresulttool`. TestLens invokes `/usr/bin/xcrun` with a structured argument array and does not construct shell command strings from user-selected paths.

## Architecture

TestLens keeps parsing and report generation independent from the SwiftUI application:

```text
TestLens (SwiftUI macOS app)
├── App
├── Import
├── Explorer
├── Run Summary
└── Failure Details

TestLensCore (Swift Package)
├── Domain models
├── Structured process runner
├── xcresulttool provider
├── XCResult parser
├── Attachment policies
├── HTML report generator
└── Constrained report writer
```

The app consumes domain models and protocols from `TestLensCore`. SwiftUI views do not invoke `xcresulttool` or decode its JSON directly.

### Result processing

```text
.xcresult bundle
       ↓
xcresulttool provider
       ↓
stable TestLens domain model
       ↓
  ┌────┴────┐
  ↓         ↓
macOS UI   HTML website bundle
```

Only failed tests are enriched with detailed activities and exported attachments, keeping import work bounded while prioritizing the diagnostic information most likely to be useful.

## Security and privacy

TestLens treats imported result bundles as untrusted local input:

- Test data remains on the Mac.
- Imported strings are escaped before being inserted into HTML.
- Absolute source paths are reduced to filenames during parsing.
- Export paths are constrained to the selected report directory.
- Existing reports are not overwritten; a numbered directory is created.
- Imported attachment content is never executed.
- Image, text, and video assets are bounded by shared size policies.
- Videos use platform or browser media controls and never autoplay.
- Temporary extracted attachments are removed when the result is closed or replaced.

## Verification

The reusable core has an independent Swift Package test suite:

```sh
cd TestLensCore
swift test
```

App and UI tests live in `TestLensTests` and `TestLensUITests` and can be run from Xcode’s Test navigator.

Core tests cover parsing, malformed input, failed-test enrichment, attachment export, report generation, safe file writing, HTML escaping, keyboard behavior, deduplication, and screenshot optimization.

## Current scope and roadmap

Implemented:

- Native `.xcresult` import and exploration.
- Failure activity hierarchy.
- Native image, text, and video previews.
- Responsive website-bundle export.
- Attachment extraction, optimization, and deduplication.
- Native and HTML keyboard navigation.
- Local-first validation, escaping, and constrained output paths.

Planned:

- Portable single-file HTML reports for suitably sized results.
- A standalone command-line interface for CI.
- Jenkins and other CI publishing examples.
- Interactive screenshot and accessibility-hierarchy inspection.
- Richer recording metadata.
- Signed and notarized application releases.

See [Implementation Status](docs/IMPLEMENTATION_STATUS.md) for milestone-level progress and current technical decisions.

## Fixture policy

Parser tests use small synthetic JSON payloads matching Apple’s local schema. Real company result bundles, confidential screenshots, and `.xcresult` files must not be committed.

