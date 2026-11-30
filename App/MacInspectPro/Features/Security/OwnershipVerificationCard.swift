import SwiftUI
import MacInspectKit

/// Explains the only reliable way to prove the Mac is free of Activation Lock and device management.
struct OwnershipVerificationCard: View {
    private let steps: [(title: String, detail: String)] = [
        ("Seller removes the Mac from their Apple Account",
         "On the Mac: System Settings › Apple Account › Sign Out, with Find My turned off. Or remotely at icloud.com/find › Remove This Device."),
        ("Erase the Mac",
         "Use Erase All Content and Settings (macOS 12+ on Apple Silicon or T2 Macs), or erase the disk and reinstall from macOS Recovery."),
        ("Complete Setup Assistant online",
         "Connect to Wi-Fi during setup so Apple's activation servers are checked. Do this in front of the seller, before paying."),
        ("Watch for two screens",
         "A \"Remote Management\" screen means the Mac is enrolled in an organisation's MDM. An \"Activation Lock\" prompt asking for the previous owner's Apple Account means it is still locked. Do not buy if either appears.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "lock.trianglebadge.exclamationmark")
                    .font(.system(size: 20))
                    .foregroundColor(.red)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Spacing.xs) {
                        Text("Ownership verification").font(.headline)
                        TagLabel.critical
                    }
                    Text("Activation Lock and MDM enrolment can only be fully verified outside this app. Local indicators can look clean while the Mac is still tied to someone else.")
                        .font(.callout)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: Spacing.md) {
                ForEach(steps.indices, id: \.self) { index in
                    HStack(alignment: .top, spacing: Spacing.md) {
                        Text("\(index + 1)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .frame(width: 22, height: 22)
                            .background(Color.red.opacity(0.85), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(steps[index].title).font(.callout.weight(.semibold))
                            Text(steps[index].detail)
                                .font(.callout)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Text("An organisation can still assign the Mac through Apple Business or School Manager after you buy it. Ask for proof of purchase and, for ex-corporate Macs, written confirmation that it was released.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.06), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Color.red.opacity(0.3))
        )
    }
}
