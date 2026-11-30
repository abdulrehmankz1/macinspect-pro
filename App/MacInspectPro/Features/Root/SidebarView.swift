import SwiftUI
import MacInspectKit

/// Sidebar listing every section with its rolled-up status.
struct SidebarView: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        List(selection: $store.selection) {
            row(.guided)
            Section("Overview") {
                row(.dashboard)
            }
            Section("Inspection") {
                ForEach(SidebarItem.inspectionSections) { item in
                    row(item)
                }
            }
            Section("Results") {
                row(.report)
                row(.settings)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) { footer }
    }

    private func row(_ item: SidebarItem) -> some View {
        HStack(spacing: Spacing.sm) {
            Label(item.title, systemImage: item.systemImage)
            Spacer(minLength: Spacing.xs)
            trailing(for: item)
        }
        .accessibilityElement(children: .combine)
        .tag(item)
    }

    @ViewBuilder
    private func trailing(for item: SidebarItem) -> some View {
        if item.isInspectionArea {
            let status = store.status(for: item)
            StatusBadge(status: status, compact: true)
                .font(.caption)
                .animation(.easeInOut(duration: 0.2), value: status)
        } else if item == .guided {
            let progress = store.progress
            if progress.total > 0 {
                Text("\(progress.completed)/\(progress.total)")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            }
        } else if item == .report, store.hasInspectionData {
            Circle()
                .fill(store.assessment.recommendation.uiTint)
                .frame(width: 8, height: 8)
                .accessibilityLabel("Recommendation: \(store.assessment.recommendation.label)")
        }
    }

    private var footer: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: store.isDemoMode ? "theatermasks.fill" : "lock.laptopcomputer")
                .foregroundColor(store.isDemoMode ? .purple : .secondary)
            Text(store.isDemoMode ? "Demo Mode — simulated data" : "Local only — nothing is uploaded")
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
    }
}
