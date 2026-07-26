import SwiftUI
import TestLensCore

struct RunSummaryView: View {
    let run: TestRun
    let selectTest: (TestCase) -> Void
    @State private var expandedSuiteRowIDs: Set<String> = []
    @FocusState private var focusedHierarchyRowID: String?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    hero
                    metrics
                    environment
                    hierarchy
                }
                .padding(28)
                .frame(maxWidth: 1100, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: focusedHierarchyRowID) { _, rowID in
                guard let rowID else { return }
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo(rowID, anchor: .center)
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle(run.name)
    }

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [
                    Color(red: 0.18, green: 0.20, blue: 0.50),
                    Color(red: 0.09, green: 0.42, blue: 0.50)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(.white.opacity(0.08))
                .frame(width: 300, height: 300)
                .offset(x: 540, y: -100)

            VStack(alignment: .leading, spacing: 12) {
                StatusBadge(status: run.status)
                Text(run.name)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text(run.environment.summary ?? run.sourceName)
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2)

                HStack(spacing: 18) {
                    if let startedAt = run.startedAt {
                        Label(
                            TestLensFormatters.runDate.string(from: startedAt),
                            systemImage: "calendar"
                        )
                    }
                    Label(
                        TestLensFormatters.duration(run.duration),
                        systemImage: "clock"
                    )
                    Label("\(run.counts.total) tests", systemImage: "checklist")
                }
                .font(.caption)
                .foregroundStyle(.white.opacity(0.68))
            }
            .padding(28)
        }
        .frame(minHeight: 230)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.14), radius: 20, y: 10)
    }

    private var metrics: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 135), spacing: 12)],
            spacing: 12
        ) {
            MetricCard(
                title: "Pass rate",
                value: TestLensFormatters.percentage(run.counts.passRate),
                systemImage: "chart.bar.fill",
                color: .indigo
            )
            MetricCard(
                title: "Passed",
                value: String(run.counts.passed),
                systemImage: "checkmark.circle.fill",
                color: .green
            )
            MetricCard(
                title: "Failed",
                value: String(run.counts.failed),
                systemImage: "xmark.circle.fill",
                color: .red
            )
            MetricCard(
                title: "Skipped",
                value: String(run.counts.skipped),
                systemImage: "forward.circle.fill",
                color: .orange
            )
            MetricCard(
                title: "Duration",
                value: TestLensFormatters.duration(run.duration),
                systemImage: "timer",
                color: .cyan
            )
        }
    }

    @ViewBuilder
    private var environment: some View {
        let items = environmentItems
        if !items.isEmpty {
            TestLensPanel {
                VStack(alignment: .leading, spacing: 16) {
                    SectionTitle(
                        eyebrow: "Environment",
                        title: "Run context",
                        systemImage: "desktopcomputer"
                    )
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 160), alignment: .leading)],
                        alignment: .leading,
                        spacing: 18
                    ) {
                        ForEach(items, id: \.label) { item in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.label.uppercased())
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                Text(item.value)
                                    .font(.subheadline.weight(.medium))
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
            }
        }
    }

    private var hierarchy: some View {
        TestLensPanel {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(
                    eyebrow: "Test hierarchy",
                    title: "Suites and cases",
                    systemImage: "list.bullet.indent"
                )

                HStack(spacing: 8) {
                    Spacer()
                    Button("Expand All") {
                        expandedSuiteRowIDs = Set(allSuiteRowIDs)
                    }
                    .accessibilityIdentifier("expandAllSuitesButton")

                    Button("Collapse All") {
                        expandedSuiteRowIDs.removeAll()
                        focusedHierarchyRowID = rootSuiteRowIDs.first
                    }
                    .accessibilityIdentifier("collapseAllSuitesButton")
                }
                .buttonStyle(.borderless)

                ForEach(Array(run.suites.enumerated()), id: \.offset) { index, suite in
                    SuiteOutline(
                        suite: suite,
                        path: [index],
                        parentSuiteRowID: nil,
                        expandedSuiteRowIDs: $expandedSuiteRowIDs,
                        focusedRow: $focusedHierarchyRowID,
                        moveFocus: moveHierarchyFocus,
                        selectTest: selectTest
                    )
                }
            }
        }
    }

    private var environmentItems: [(label: String, value: String)] {
        [
            ("Device", run.environment.deviceName),
            ("Model", run.environment.modelName),
            ("Platform", run.environment.platform),
            ("OS", run.environment.osVersion),
            ("Architecture", run.environment.architecture),
            ("Configuration", run.environment.configurationName)
        ].compactMap { label, value in
            value.map { (label, $0) }
        }
    }

    private func moveHierarchyFocus(from rowID: String, offset: Int) {
        if let destination = KeyboardRowNavigator.destination(
            in: visibleHierarchyRowIDs,
            from: rowID,
            offset: offset
        ) {
            focusedHierarchyRowID = destination
        }
    }

    private var rootSuiteRowIDs: [String] {
        run.suites.indices.map {
            SuiteHierarchyRowID.suite(path: [$0])
        }
    }

    private var allSuiteRowIDs: [String] {
        run.suites.enumerated().flatMap { index, suite in
            suiteRowIDs(for: suite, path: [index])
        }
    }

    private var visibleHierarchyRowIDs: [String] {
        run.suites.enumerated().flatMap { index, suite in
            visibleHierarchyRows(for: suite, path: [index])
        }
    }

    private func suiteRowIDs(
        for suite: TestSuite,
        path: [Int]
    ) -> [String] {
        [SuiteHierarchyRowID.suite(path: path)]
            + suite.suites.enumerated().flatMap { index, childSuite in
                suiteRowIDs(
                    for: childSuite,
                    path: path + [index]
                )
            }
    }

    private func visibleHierarchyRows(
        for suite: TestSuite,
        path: [Int]
    ) -> [String] {
        let suiteRowID = SuiteHierarchyRowID.suite(path: path)
        guard expandedSuiteRowIDs.contains(suiteRowID) else {
            return [suiteRowID]
        }

        let testRows = suite.tests.indices.map {
            SuiteHierarchyRowID.test(suitePath: path, index: $0)
        }
        let childRows = suite.suites.enumerated().flatMap { index, childSuite in
            visibleHierarchyRows(
                for: childSuite,
                path: path + [index]
            )
        }
        return [suiteRowID] + testRows + childRows
    }
}

private struct MetricCard: View {
    let title: String
    let value: String
    let systemImage: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: systemImage)
                    .foregroundStyle(color)
                Spacer()
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.system(size: 27, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(color.opacity(0.18), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value)")
    }
}

private struct SectionTitle: View {
    let eyebrow: String
    let title: String
    let systemImage: String

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(eyebrow.uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(.tint)
                Text(title)
                    .font(.title3.weight(.semibold))
            }
            Spacer()
            Image(systemName: systemImage)
                .foregroundStyle(.tertiary)
        }
    }
}

private struct SuiteOutline: View {
    let suite: TestSuite
    let path: [Int]
    let parentSuiteRowID: String?
    @Binding var expandedSuiteRowIDs: Set<String>
    let focusedRow: FocusState<String?>.Binding
    let moveFocus: (String, Int) -> Void
    let selectTest: (TestCase) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            suiteButton

            if isExpanded {
                VStack(spacing: 5) {
                    ForEach(
                        Array(suite.tests.enumerated()),
                        id: \.offset
                    ) { index, test in
                        testButton(test, index: index)
                    }

                    ForEach(
                        Array(suite.suites.enumerated()),
                        id: \.offset
                    ) { index, childSuite in
                        SuiteOutline(
                            suite: childSuite,
                            path: path + [index],
                            parentSuiteRowID: rowID,
                            expandedSuiteRowIDs: $expandedSuiteRowIDs,
                            focusedRow: focusedRow,
                            moveFocus: moveFocus,
                            selectTest: selectTest
                        )
                        .padding(.leading, 12)
                    }
                }
                .padding(.leading, 12)
                .padding(.top, 6)
                .padding(.bottom, 10)
            }
        }
        .background(
            Color.primary.opacity(0.025),
            in: RoundedRectangle(cornerRadius: 11)
        )
    }

    private var suiteButton: some View {
        Button {
            guard hasChildren else { return }
            isExpanded.toggle()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 10)

                Text(suite.name)
                    .font(.subheadline.weight(.semibold))

                Spacer()

                Text("\(suite.allTests.count) tests")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if suite.containsFailures {
                    Circle()
                        .fill(.red)
                        .frame(width: 7, height: 7)
                        .accessibilityLabel("Contains failures")
                }
            }
            .padding(12)
            .contentShape(Rectangle())
            .overlay {
                if focusedRow.wrappedValue == rowID {
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(Color.accentColor, lineWidth: 2)
                        .padding(2)
                }
            }
        }
        .buttonStyle(.plain)
        .focused(focusedRow, equals: rowID)
        .id(rowID)
        .onKeyPress(.upArrow) {
            moveFocus(rowID, -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            moveFocus(rowID, 1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            guard hasChildren else { return .ignored }
            if isExpanded {
                focusedRow.wrappedValue = firstChildRowID
            } else {
                isExpanded = true
            }
            return .handled
        }
        .onKeyPress(.leftArrow) {
            if isExpanded {
                isExpanded = false
            } else if let parentSuiteRowID {
                focusedRow.wrappedValue = parentSuiteRowID
            } else {
                return .ignored
            }
            return .handled
        }
        .accessibilityLabel(
            "\(suite.name), \(suite.allTests.count) tests"
        )
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .accessibilityHint(
            "Use the up and down arrow keys to navigate, and left and right to collapse or expand."
        )
    }

    private func testButton(
        _ test: TestCase,
        index: Int
    ) -> some View {
        let testRowID = SuiteHierarchyRowID.test(
            suitePath: path,
            index: index
        )

        return Button {
            selectTest(test)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: test.status.systemImage)
                    .foregroundStyle(test.status.color)
                Text(test.name)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Spacer()
                Text(TestLensFormatters.duration(test.duration))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.quaternary)
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused(focusedRow, equals: testRowID)
        .id(testRowID)
        .onKeyPress(.upArrow) {
            moveFocus(testRowID, -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            moveFocus(testRowID, 1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            selectTest(test)
            return .handled
        }
        .onKeyPress(.leftArrow) {
            focusedRow.wrappedValue = rowID
            return .handled
        }
        .accessibilityLabel(
            "\(test.name), \(test.status.displayName), \(TestLensFormatters.duration(test.duration))"
        )
    }

    private var rowID: String {
        SuiteHierarchyRowID.suite(path: path)
    }

    private var firstChildRowID: String? {
        if !suite.tests.isEmpty {
            return SuiteHierarchyRowID.test(suitePath: path, index: 0)
        }
        guard !suite.suites.isEmpty else { return nil }
        return SuiteHierarchyRowID.suite(path: path + [0])
    }

    private var hasChildren: Bool {
        !suite.tests.isEmpty || !suite.suites.isEmpty
    }

    private var isExpanded: Bool {
        get { expandedSuiteRowIDs.contains(rowID) }
        nonmutating set {
            if newValue {
                expandedSuiteRowIDs.insert(rowID)
            } else {
                expandedSuiteRowIDs.remove(rowID)
            }
        }
    }
}

private enum SuiteHierarchyRowID {
    static func suite(path: [Int]) -> String {
        "suite:\(encoded(path))"
    }

    static func test(suitePath: [Int], index: Int) -> String {
        "test:\(encoded(suitePath)).\(index)"
    }

    private static func encoded(_ path: [Int]) -> String {
        path.map(String.init).joined(separator: ".")
    }
}
