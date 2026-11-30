import SwiftUI
import MacInspectKit

struct SecurityView: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        ScreenScaffold(title: "Security", subtitle: "Ownership, device management and system protections. Critical items dominate the recommendation.") {
            OwnershipVerificationCard()
            if let security = store.snapshot?.security {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: Spacing.lg, alignment: .top)], spacing: Spacing.lg) {
                    ownershipFacts(security)
                    protectionFacts(security)
                }
            }
            ResultListView(area: .security)
        }
    }

    private func ownershipFacts(_ security: SecurityInfo) -> some View {
        InspectorCard(title: "Ownership & Management", systemImage: "person.badge.key") {
            EvidenceRow(label: "Activation Lock (local indicator)", value: Format.flag(security.activationLockEnabled, yes: "Enabled", no: "Not enabled"))
            EvidenceRow(label: "MDM enrolled", value: Format.flag(security.mdmEnrolled))
            EvidenceRow(label: "Automated enrolment (DEP)", value: Format.flag(security.depEnrolled))
            EvidenceRow(label: "Cloud configuration record", value: Format.flag(security.cloudConfigRecordPresent, yes: "Present", no: "None"))
            EvidenceRow(label: "Configuration profiles", value: security.configurationProfileCount.map { "\($0)" } ?? Format.unavailable)
            ForEach(security.profileNames, id: \.self) { name in
                Text("• \(name)").font(.caption).foregroundColor(.secondary)
            }
            EvidenceRow(label: "Remote Management", value: Format.flag(security.remoteManagementEnabled, yes: "On", no: "Off"))
            EvidenceRow(label: "Remote Login (SSH)", value: Format.flag(security.remoteLoginEnabled, yes: "On", no: "Off"))
            EvidenceRow(label: "Screen Sharing", value: Format.flag(security.screenSharingEnabled, yes: "On", no: "Off"))
        }
    }

    private func protectionFacts(_ security: SecurityInfo) -> some View {
        InspectorCard(title: "System Protections", systemImage: "lock.shield") {
            EvidenceRow(label: "System Integrity Protection", value: Format.flag(security.sipEnabled, yes: "Enabled", no: "Disabled"))
            EvidenceRow(label: "Gatekeeper", value: Format.flag(security.gatekeeperEnabled, yes: "Enabled", no: "Disabled"))
            EvidenceRow(label: "FileVault", value: Format.flag(security.fileVaultEnabled, yes: "On", no: "Off"))
            EvidenceRow(label: "Secure Boot policy", value: security.secureBootPolicy ?? "Not readable without Recovery")
            EvidenceRow(label: "Secure Enclave", value: Format.flag(security.hasSecureEnclaveChip, yes: "Present", no: "Not present"))
            Text("A firmware password (Intel) or reduced Secure Boot policy can only be confirmed from macOS Recovery.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
