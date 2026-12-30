import SwiftUI

/// Something on this Mac that has to be put right before a device can use it, with the buttons that do it.
struct ServerWarning<Actions: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let actions: Actions

    init(_ title: String, detail: String, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.detail = detail
        self.actions = actions()
    }

    var body: some View {
        HStack(alignment: .top, spacing: ServerLayout.rowSpacing) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.title2)
                .accessibilityLabel("Warning")
            VStack(alignment: .leading, spacing: ServerLayout.rowSpacing) {
                VStack(alignment: .leading, spacing: ServerLayout.captionSpacing) {
                    Text(title)
                        .fontWeight(.semibold)
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: ServerLayout.rowSpacing) {
                    actions
                }
            }
        }
        .padding(ServerLayout.sectionSpacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(ServerLayout.warningTint), in: .rect(cornerRadius: ServerLayout.rowSpacing))
    }
}
