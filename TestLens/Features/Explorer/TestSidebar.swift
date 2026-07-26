import SwiftUI
import TestLensCore

struct TestSidebar: View {
    @ObservedObject var model: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            runHeader
            Divider()
            filters
            testList
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .navigationTitle("TestLens")
    }

    private var runHeader: some View {
        Button {
            model.showRunSummary()
        } label: {
            HStack(alignment: .top, spacing: 11) {
                Image(systemName: "scope")
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 32, height: 32)
                    .background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))

                VStack(alignment: .leading, spacing: 4) {
                    Text(model.run?.name ?? "Test run")
                        .font(.headline)
                        .lineLimit(2)
                    if let run = model.run {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(run.status.color)
                                .frame(width: 7, height: 7)
                            Text("\(run.counts.total) tests · \(TestLensFormatters.duration(run.duration))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(14)
        .accessibilityLabel("Show run summary")
        .accessibilityIdentifier("runSummaryButton")
    }

    private var filters: some View {
        VStack(spacing: 9) {
            TextField("Search tests", text: $model.searchText)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Search tests")

            Picker("Status", selection: $model.statusFilter) {
                ForEach(AppViewModel.StatusFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("Filter by status")
        }
        .padding(12)
    }

    @ViewBuilder
    private var testList: some View {
        if model.filteredTests.isEmpty {
            ContentUnavailableView {
                Label("No matching tests", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("Try another search or status filter.")
            }
        } else {
            List(selection: $model.selectedTestID) {
                ForEach(model.filteredTests) { test in
                    TestSidebarRow(test: test)
                        .tag(test.id)
                }
            }
            .listStyle(.sidebar)
            .accessibilityLabel("Test cases")
        }
    }
}

private struct TestSidebarRow: View {
    let test: TestCase

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: test.status.systemImage)
                .foregroundStyle(test.status.color)
                .imageScale(.small)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(test.name)
                    .font(.subheadline)
                    .lineLimit(2)
                Text(TestLensFormatters.duration(test.duration))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(test.name), \(test.status.displayName)")
    }
}
