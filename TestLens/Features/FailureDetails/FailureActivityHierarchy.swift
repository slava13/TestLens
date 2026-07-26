import SwiftUI
import TestLensCore

struct FailureActivityHierarchy: View {
    let activities: [TestActivity]
    let previewableAttachmentNames: Set<String>
    @State private var expandedActivityRowIDs: Set<String>
    @FocusState private var focusedActivityRowID: String?

    init(
        activities: [TestActivity],
        previewableAttachmentNames: Set<String>
    ) {
        self.activities = activities
        self.previewableAttachmentNames = previewableAttachmentNames
        _expandedActivityRowIDs = State(
            initialValue: Set(
                Self.failurePathRowIDs(in: activities)
            )
        )
    }

    var body: some View {
        TestLensPanel {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label(
                        "Failure hierarchy",
                        systemImage: "point.3.connected.trianglepath.dotted"
                    )
                    .font(.title3.weight(.semibold))

                    Spacer()

                    Text("\(activityCount) steps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 6) {
                    ForEach(
                        Array(activities.enumerated()),
                        id: \.offset
                    ) { index, activity in
                        ActivityNodeView(
                            activity: activity,
                            path: [index],
                            parentActivityRowID: nil,
                            previewableAttachmentNames: previewableAttachmentNames,
                            expandedActivityRowIDs: $expandedActivityRowIDs,
                            focusedRow: $focusedActivityRowID,
                            moveFocus: moveFocus
                        )
                    }
                }
            }
        }
    }

    private var activityCount: Int {
        activities.reduce(0) { $0 + $1.descendantCount }
    }

    private func moveFocus(from rowID: String, offset: Int) {
        if let destination = KeyboardRowNavigator.destination(
            in: visibleActivityRowIDs,
            from: rowID,
            offset: offset
        ) {
            focusedActivityRowID = destination
        }
    }

    private var visibleActivityRowIDs: [String] {
        activities.enumerated().flatMap { index, activity -> [String] in
            visibleRows(for: activity, path: [index])
        }
    }

    private func visibleRows(
        for activity: TestActivity,
        path: [Int]
    ) -> [String] {
        let rowID = ActivityHierarchyRowID.activity(path: path)
        guard expandedActivityRowIDs.contains(rowID) else {
            return [rowID]
        }

        let childRows = activity.children.enumerated().flatMap {
            index,
            child in
            visibleRows(
                for: child,
                path: path + [index]
            )
        }
        return [rowID] + childRows
    }

    private static func failurePathRowIDs(
        in activities: [TestActivity],
        parentPath: [Int] = []
    ) -> [String] {
        activities.enumerated().flatMap { index, activity -> [String] in
            let path = parentPath + [index]
            guard activity.containsFailure else { return [] }

            let currentRow = activity.children.isEmpty
                ? []
                : [ActivityHierarchyRowID.activity(path: path)]
            return currentRow + failurePathRowIDs(
                in: activity.children,
                parentPath: path
            )
        }
    }
}

private struct ActivityNodeView: View {
    let activity: TestActivity
    let path: [Int]
    let parentActivityRowID: String?
    let previewableAttachmentNames: Set<String>
    @Binding var expandedActivityRowIDs: Set<String>
    let focusedRow: FocusState<String?>.Binding
    let moveFocus: (String, Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            focusableRow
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
                    } else if let parentActivityRowID {
                        focusedRow.wrappedValue = parentActivityRowID
                    } else {
                        return .ignored
                    }
                    return .handled
                }
                .accessibilityHint(accessibilityHint)

            if isExpanded {
                VStack(spacing: 5) {
                    ForEach(
                        Array(activity.children.enumerated()),
                        id: \.offset
                    ) { index, child in
                        ActivityNodeView(
                            activity: child,
                            path: path + [index],
                            parentActivityRowID: rowID,
                            previewableAttachmentNames: previewableAttachmentNames,
                            expandedActivityRowIDs: $expandedActivityRowIDs,
                            focusedRow: focusedRow,
                            moveFocus: moveFocus
                        )
                    }
                }
                .padding(.leading, 18)
                .padding(.top, 5)
            }
        }
    }

    @ViewBuilder
    private var focusableRow: some View {
        if hasChildren {
            Button {
                isExpanded.toggle()
            } label: {
                rowLabel
            }
        } else {
            rowLabel
                .focusable()
        }
    }

    private var rowLabel: some View {
        HStack(alignment: .top, spacing: 8) {
            if hasChildren {
                Image(
                    systemName: isExpanded
                        ? "chevron.down"
                        : "chevron.right"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 10)
                .padding(.top, 13)
                .accessibilityHidden(true)
            } else {
                Color.clear
                    .frame(width: 10, height: 1)
            }

            activityLabel
        }
        .contentShape(Rectangle())
        .overlay {
            if focusedRow.wrappedValue == rowID {
                RoundedRectangle(cornerRadius: 9)
                    .stroke(Color.accentColor, lineWidth: 2)
            }
        }
    }

    private var activityLabel: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(
                systemName: activity.isAssociatedWithFailure
                    ? "xmark.circle.fill"
                    : "checkmark.circle"
            )
            .foregroundStyle(
                activity.isAssociatedWithFailure
                    ? .red
                    : .secondary
            )
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(activity.title)
                    .font(
                        .subheadline.weight(
                            activity.isAssociatedWithFailure
                                ? .semibold
                                : .regular
                        )
                    )
                    .textSelection(.enabled)

                if !activity.attachmentNames.isEmpty {
                    Label(
                        attachmentDescription,
                        systemImage: "paperclip"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                }
            }

            Spacer(minLength: 8)

            if activity.isAssociatedWithFailure {
                Text("FAILED HERE")
                    .font(.caption2.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.red.opacity(0.1), in: Capsule())
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            activity.isAssociatedWithFailure
                ? Color.red.opacity(0.06)
                : Color.primary.opacity(0.025),
            in: RoundedRectangle(cornerRadius: 9)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            activity.isAssociatedWithFailure
                ? "\(activity.title), failure occurred here"
                : activity.title
        )
    }

    private var rowID: String {
        ActivityHierarchyRowID.activity(path: path)
    }

    private var firstChildRowID: String? {
        guard hasChildren else { return nil }
        return ActivityHierarchyRowID.activity(path: path + [0])
    }

    private var hasChildren: Bool {
        !activity.children.isEmpty
    }

    private var isExpanded: Bool {
        get { expandedActivityRowIDs.contains(rowID) }
        nonmutating set {
            if newValue {
                expandedActivityRowIDs.insert(rowID)
            } else {
                expandedActivityRowIDs.remove(rowID)
            }
        }
    }

    private var attachmentDescription: String {
        let names = activity.attachmentNames.joined(separator: ", ")
        let hasPreview = activity.attachmentNames.contains {
            previewableAttachmentNames.contains($0.lowercased())
        }
        return hasPreview
            ? "\(names) · Preview above"
            : "\(names) · Reference only"
    }

    private var accessibilityHint: String {
        hasChildren
            ? "Use the up and down arrow keys to navigate, and left and right to collapse or expand."
            : "Use the up and down arrow keys to navigate steps."
    }
}

private enum ActivityHierarchyRowID {
    static func activity(path: [Int]) -> String {
        "activity:\(path.map(String.init).joined(separator: "."))"
    }
}

private extension TestActivity {
    var descendantCount: Int {
        1 + children.reduce(0) { $0 + $1.descendantCount }
    }
}
