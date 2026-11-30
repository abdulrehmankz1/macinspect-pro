import SwiftUI

/// Standard detail-screen frame: simulated-data banner, title block and padded content.
struct ScreenScaffold<Content: View>: View {
    @EnvironmentObject private var store: InspectionStore
    let title: String
    var subtitle: String?
    var scrolls = true
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            if store.isDemoMode {
                SimulatedDataBanner()
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            if scrolls {
                ScrollView { page.frame(maxWidth: .infinity, alignment: .topLeading) }
            } else {
                page.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.isDemoMode)
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle(title)
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title)
                    .font(.system(size: 26, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.callout)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content
        }
        .padding(.horizontal, Spacing.xxl)
        .padding(.vertical, Spacing.xl)
    }
}

/// Small uppercase heading that separates groups of cards.
struct SectionTitle: View {
    let text: String
    var systemImage: String?

    var body: some View {
        HStack(spacing: Spacing.xs) {
            if let systemImage { Image(systemName: systemImage) }
            Text(text.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.6)
        }
        .foregroundColor(.secondary)
        .accessibilityAddTraits(.isHeader)
    }
}
