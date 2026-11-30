import Foundation
import XCTest
@testable import MacInspectKit

final class SecurityAuditEvaluationTests: XCTestCase {
    typealias F = EvalFixtures

    private func security(_ change: (inout SecurityInfo) -> Void) -> [String: CheckResult] {
        var snapshot = F.healthySnapshot()
        change(&snapshot.security)
        return F.evaluate(snapshot)
    }

    private func nvme(_ smart: SMARTDetails?, smartctlAvailable: Bool = false) -> CheckResult? {
        var snapshot = F.healthySnapshot()
        snapshot.storage.devices[0].smart = smart
        snapshot.storage.smartctlAvailable = smartctlAvailable
        return F.evaluate(snapshot)["storage.nvmeHealth"]
    }

    func testDisabledProtectionsAreCriticalWarnings() throws {
        let sip = try XCTUnwrap(security { $0.sipEnabled = false }["security.sip"])
        XCTAssertEqual(sip.status, .warning)
        XCTAssertTrue(sip.isCritical)
        XCTAssertTrue(sip.limitations.contains(DiagnosticEvaluator.protectionsDisabledLimitation))

        for policy in ["Reduced Security", "Permissive Security"] {
            let boot = try XCTUnwrap(security { $0.secureBootPolicy = policy }["security.secureBoot"])
            XCTAssertEqual(boot.status, .warning, policy)
            XCTAssertTrue(boot.isCritical, policy)
            XCTAssertTrue(boot.limitations.contains(DiagnosticEvaluator.protectionsDisabledLimitation), policy)
        }

        let healthy = F.evaluate(F.healthySnapshot())
        XCTAssertEqual(healthy["security.sip"]?.status, .pass)
        XCTAssertEqual(healthy["security.secureBoot"]?.status, .pass)
        XCTAssertEqual(security { $0.gatekeeperEnabled = false }["security.gatekeeper"]?.isCritical, false)
    }

    func testDisabledSIPCapsDecisionWithoutDoNotBuy() throws {
        let results = Array(security { $0.sipEnabled = false }.values)
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: [], isSimulated: false)
        XCTAssertNotEqual(assessment.recommendation, .goodToConsider)
        XCTAssertNotEqual(assessment.recommendation, .doNotBuyYet)
        XCTAssertTrue(assessment.rationale.contains(PurchaseDecisionEngine.protectionsDisabledRationale))
        XCTAssertFalse(assessment.securityVerified)
    }

    func testUnreadableRemoteAccessIsNeverPass() throws {
        let partial = try XCTUnwrap(security { $0.remoteLoginEnabled = nil }["security.remoteManagement"])
        XCTAssertEqual(partial.status, .unknown)
        XCTAssertTrue(partial.summary.contains("Remote Login (SSH)"))
        XCTAssertEqual(security { $0.remoteLoginEnabled = nil; $0.screenSharingEnabled = true }["security.remoteManagement"]?.status, .warning)
        XCTAssertEqual(security { $0.remoteManagementEnabled = nil; $0.remoteLoginEnabled = nil; $0.screenSharingEnabled = nil }["security.remoteManagement"]?.status, .unknown)
        XCTAssertEqual(F.evaluate(F.healthySnapshot())["security.remoteManagement"]?.status, .pass)
    }

    func testProfilesCheck() throws {
        let none = try XCTUnwrap(F.evaluate(F.healthySnapshot())["security.profiles"])
        XCTAssertEqual(none.status, .pass)
        XCTAssertTrue(none.limitations.contains(DiagnosticEvaluator.hiddenProfilesLimitation))
        XCTAssertNotNil(none.recommendation)

        let named = try XCTUnwrap(security {
            $0.configurationProfileCount = 2
            $0.profileNames = ["Acme MDM", "Acme Wi-Fi"]
        }["security.profiles"])
        let profileEvidence = named.evidence.filter { $0.label == Redaction.profileLabel }
        XCTAssertEqual(profileEvidence.count, 2)
        XCTAssertTrue(profileEvidence.allSatisfy(\.isSensitive))
        XCTAssertEqual(Redaction.display(profileEvidence[0], privacy: .masked), "Redacted")
        XCTAssertEqual(Redaction.display(profileEvidence[0], privacy: .hidden), "Redacted")
        XCTAssertEqual(Redaction.display(profileEvidence[0], privacy: .full), "Acme MDM")
        XCTAssertEqual(Redaction.display(Evidence("Serial", "ABCDEFGH", isSensitive: true), privacy: .masked), "••••EFGH")
    }

    func testMissingSerialIsNotMasked() throws {
        var snapshot = F.healthySnapshot()
        snapshot.hardware.serialNumber = nil
        let identity = try XCTUnwrap(F.evaluate(snapshot)["hardware.identity"])
        let serial = try XCTUnwrap(identity.evidence.first { $0.label == "Serial number" })
        XCTAssertFalse(serial.isSensitive)
        XCTAssertEqual(Redaction.display(serial, privacy: .masked), "Not available")
    }

    func testSystemProfilerSMARTIsNotDoubleCounted() throws {
        let verified = try XCTUnwrap(nvme(SMARTDetails(overallPassed: true, source: "system_profiler")))
        XCTAssertEqual(verified.status, .notSupported)
        XCTAssertTrue(verified.summary.contains("aren't exposed by macOS"))
        let failing = try XCTUnwrap(nvme(SMARTDetails(overallPassed: false, source: "system_profiler")))
        XCTAssertEqual(failing.status, .notSupported)
        XCTAssertFalse(failing.isCritical)
        XCTAssertEqual(nvme(nil)?.status, .notSupported)
    }

    func testSmartctlPassCarriesTrustCaveat() throws {
        let pass = try XCTUnwrap(nvme(SMARTDetails(overallPassed: true, percentageUsed: 5, mediaErrors: 0, source: "smartctl 7.4"),
                                      smartctlAvailable: true))
        XCTAssertEqual(pass.status, .pass)
        XCTAssertTrue(pass.limitations.contains(DiagnosticEvaluator.smartctlTrustLimitation))
        XCTAssertTrue(pass.evidence.contains(Evidence("Source", "smartctl (third-party, user-installed)")))
        let worn = try XCTUnwrap(nvme(SMARTDetails(percentageUsed: 80, source: "smartctl 7.4"), smartctlAvailable: true))
        XCTAssertEqual(worn.status, .warning)
    }

    func testSmartctlAloneNeverProducesSSDPass() throws {
        var snapshot = F.healthySnapshot()
        snapshot.storage.devices[0].smartStatus = nil
        snapshot.storage.devices[0].smart = SMARTDetails(overallPassed: true, percentageUsed: 1, mediaErrors: 0, source: "smartctl 7.4")
        snapshot.storage.smartctlAvailable = true
        let results = F.evaluate(snapshot)
        XCTAssertEqual(results["storage.nvmeHealth"]?.status, .warning)
        XCTAssertEqual(results["storage.smart"]?.status, .unknown)
    }
}

final class SecurityAuditDecisionTests: XCTestCase {
    private func check(_ id: String, _ area: InspectionArea, _ status: TestStatus, critical: Bool = false) -> CheckResult {
        CheckResult(id: id, area: area, title: id, status: status, summary: "\(id) is \(status.label).", isCritical: critical)
    }

    private func clean() -> [CheckResult] {
        [
            check("security.activationLock", .security, .pass, critical: true),
            check("security.mdm", .security, .pass, critical: true),
            check("security.dep", .security, .pass, critical: true),
            check("security.sip", .security, .pass),
            check("battery.health", .battery, .pass)
        ]
    }

    private func assess(_ results: [CheckResult]) -> PurchaseAssessment {
        PurchaseDecisionEngine.assess(results: results, applicableManualTests: [], isSimulated: false)
    }

    func testCleanBaselineIsGoodToConsider() {
        XCTAssertEqual(assess(clean()).recommendation, .goodToConsider)
    }

    func testCriticalProtectionWarningIsBuyAfterVerification() {
        for id in ["security.sip", "security.secureBoot"] {
            let results = clean().filter { $0.id != id } + [check(id, .security, .warning, critical: true)]
            let assessment = assess(results)
            XCTAssertEqual(assessment.recommendation, .buyAfterVerification, id)
            XCTAssertTrue(assessment.rationale.contains(PurchaseDecisionEngine.protectionsDisabledRationale), id)
            XCTAssertFalse(assessment.securityVerified, id)
            XCTAssertTrue(assessment.criticalIssues.contains { $0.id == id }, id)
        }
    }

    func testProtectionFailureNeverForcesDoNotBuy() {
        let results = clean().filter { $0.id != "security.sip" } + [check("security.sip", .security, .fail, critical: true)]
        let assessment = assess(results)
        XCTAssertEqual(assessment.recommendation, .buyAfterVerification)
        XCTAssertTrue(assessment.criticalIssues.contains { $0.id == "security.sip" })
        XCTAssertTrue(assessment.rationale.contains(PurchaseDecisionEngine.protectionsDisabledRationale))
    }

    func testProtectionWarningKeepsWorseVerdicts() {
        let sip = check("security.sip", .security, .warning, critical: true)
        let negotiable = clean().filter { $0.id != "security.sip" && $0.id != "battery.health" }
            + [sip, check("battery.health", .battery, .fail)]
        XCTAssertEqual(assess(negotiable).recommendation, .negotiatePrice)
        let locked = clean().filter { $0.id != "security.sip" && $0.id != "security.activationLock" }
            + [sip, check("security.activationLock", .security, .fail, critical: true)]
        XCTAssertEqual(assess(locked).recommendation, .doNotBuyYet)
    }
}

final class SecurityAuditProbeTests: XCTestCase {
    func testCloudConfigMarkers() {
        XCTAssertEqual(SecurityProbe.cloudConfigState(entries: [".cloudConfigRecordFound"]), true)
        XCTAssertEqual(SecurityProbe.cloudConfigState(entries: [".cloudConfigHasActivationRecord", ".cloudConfigRecordNotFound"]), true)
        XCTAssertEqual(SecurityProbe.cloudConfigState(entries: [".cloudConfigRecordNotFound"]), false)
        XCTAssertEqual(SecurityProbe.cloudConfigState(entries: [".cloudConfigNoActivationRecord"]), false)
        XCTAssertNil(SecurityProbe.cloudConfigState(entries: []))
        XCTAssertNil(SecurityProbe.cloudConfigState(entries: ["com.apple.something.plist"]))
    }

    func testRemoteLoginExitCodes() {
        let loaded = CommandResult(exitCode: 0)
        let missing = CommandResult(exitCode: 113)
        let odd = CommandResult(exitCode: 5)
        let timedOut = CommandResult(timedOut: true)
        XCTAssertEqual(SecurityProbe.remoteLogin(services: nil, serviceResult: loaded), true)
        XCTAssertEqual(SecurityProbe.remoteLogin(services: nil, serviceResult: missing), false)
        XCTAssertNil(SecurityProbe.remoteLogin(services: nil, serviceResult: odd))
        XCTAssertNil(SecurityProbe.remoteLogin(services: nil, serviceResult: timedOut))
        XCTAssertNil(SecurityProbe.remoteLogin(services: ["com.apple.ftpd": false], serviceResult: timedOut))
        XCTAssertEqual(SecurityProbe.remoteLogin(services: ["com.openssh.sshd": false], serviceResult: loaded), false)
    }

    func testCommandResultExitCodeSemantics() {
        XCTAssertFalse(CommandResult().didComplete)
        XCTAssertFalse(CommandResult().truncated)
        let truncated = CommandResult(truncated: true)
        XCTAssertTrue(truncated.failureDescription("x").contains("size limit"))
        XCTAssertTrue(CommandResult(exitCode: 2).failureDescription("x").contains("code 2"))
    }

    func testCommandRunnerUsesFixedEnvironment() async {
        XCTAssertEqual(CommandRunner.environment["PATH"], "/usr/bin:/bin:/usr/sbin:/sbin")
        XCTAssertEqual(CommandRunner.environment.count, 3)
        let result = await CommandRunner.run(.pmsetThermal, timeout: 10)
        XCTAssertNil(result.launchError)
        XCTAssertFalse(result.truncated)
    }

    func testFanRPMSanitizing() {
        XCTAssertNil(SMCFanProbe.sanitizedRPM(nil))
        XCTAssertNil(SMCFanProbe.sanitizedRPM(.nan))
        XCTAssertNil(SMCFanProbe.sanitizedRPM(.infinity))
        XCTAssertEqual(SMCFanProbe.sanitizedRPM(-50), 0)
        XCTAssertEqual(SMCFanProbe.sanitizedRPM(1e12), 20_000)
        XCTAssertEqual(SMCFanProbe.sanitizedRPM(2_400), 2_400)
    }

    func testSmartctlTrustChecks() throws {
        let fileManager = FileManager.default
        let folder = fileManager.temporaryDirectory.appendingPathComponent("MacInspectSmartctlTest-\(UUID().uuidString)")
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o755])
        defer { try? fileManager.removeItem(at: folder) }
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        let binary = folder.appendingPathComponent("smartctl")
        XCTAssertTrue(fileManager.createFile(atPath: binary.path, contents: Data("#!/bin/sh\n".utf8)))
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        XCTAssertNil(SmartctlProbe.trustProblem(atPath: binary.path))

        try fileManager.setAttributes([.posixPermissions: 0o777], ofItemAtPath: binary.path)
        XCTAssertNotNil(SmartctlProbe.trustProblem(atPath: binary.path))
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)

        try fileManager.setAttributes([.posixPermissions: 0o777], ofItemAtPath: folder.path)
        XCTAssertNotNil(SmartctlProbe.trustProblem(atPath: binary.path))
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)

        let link = folder.appendingPathComponent("smartctl-link")
        try fileManager.createSymbolicLink(at: link, withDestinationURL: binary)
        XCTAssertNotNil(SmartctlProbe.trustProblem(atPath: link.path), "Links outside the Homebrew Cellar are rejected")
        let resolvedFolder = binary.resolvingSymlinksInPath().deletingLastPathComponent().path + "/"
        XCTAssertNil(SmartctlProbe.trustProblem(atPath: link.path, cellarPrefixes: [resolvedFolder]))

        XCTAssertNotNil(SmartctlProbe.trustProblem(atPath: folder.appendingPathComponent("missing").path))
        XCTAssertNotNil(SmartctlProbe.trustProblem(atPath: folder.path), "Directories are not regular files")
    }

    func testLiveProviderSmartctlIsOptIn() {
        XCTAssertFalse(LiveSnapshotProvider().allowThirdPartySmartctl)
        XCTAssertTrue(LiveSnapshotProvider(allowThirdPartySmartctl: true).allowThirdPartySmartctl)
    }
}

final class SecurityAuditNumericTests: XCTestCase {
    func testDecimalAndClampedInt() {
        XCTAssertNil(ProfilerValue.firstDecimal(in: String(repeating: "9", count: 400)))
        XCTAssertEqual(ProfilerValue.firstDecimal(in: "59.94 Hz"), 59.94)
        XCTAssertNil(ProfilerValue.clampedInt(.nan, to: 0...100))
        XCTAssertNil(ProfilerValue.clampedInt(-.infinity, to: 0...100))
        XCTAssertEqual(ProfilerValue.clampedInt(1e300, to: 0...200), 200)
        XCTAssertEqual(ProfilerValue.clampedInt(-5, to: 0...200), 0)
        XCTAssertEqual(ProfilerValue.clampedInt(59.6, to: 0...1_000), 60)
    }

    func testBatteryRatioCannotTrap() {
        let info = BatteryRegistryParser.parse(["AppleRawCurrentCapacity": Int.max, "AppleRawMaxCapacity": 1])
        XCTAssertEqual(info.currentChargePercent, 100)
    }
}

final class SecurityAuditReportTests: XCTestCase {
    private func profile(_ id: String) throws -> DemoProfile {
        try XCTUnwrap(DemoProfiles.profile(id: id))
    }

    func testOwnershipWordingIsNotAnOverclaim() throws {
        var report = ReportTests.makeReport(DemoProfiles.all[0])
        let unclear = ReportTextBuilder.plainText(report)
        XCTAssertTrue(unclear.contains("Ownership & management (local indicators): Not clear — verification required"))
        XCTAssertFalse(unclear.contains("Ownership & management verified"))
        report.assessment.securityVerified = true
        let clear = ReportTextBuilder.plainText(report)
        XCTAssertTrue(clear.contains("No local red flags — still confirm by erase + online Setup Assistant"))
    }

    func testProfileNamesFollowPrivacy() throws {
        let managed = try profile("demo.mbp16-m1max")
        for privacy in [SerialPrivacy.masked, .hidden] {
            var report = ReportTests.makeReport(managed, privacy: privacy)
            report.results.append(CheckResult(
                id: "security.profiles", area: .security, title: "Configuration Profiles", status: .warning, summary: "3 installed.",
                evidence: managed.snapshot.security.profileNames.map { Evidence(Redaction.profileLabel, $0, isSensitive: true) }
            ))
            let text = ReportTextBuilder.plainText(report)
            XCTAssertFalse(text.contains("Northwind"), privacy.rawValue)
            XCTAssertTrue(text.contains("3 profiles installed"), privacy.rawValue)
            XCTAssertTrue(text.contains("Profile: Redacted"), privacy.rawValue)
        }
        let full = ReportTextBuilder.plainText(ReportTests.makeReport(managed, privacy: .full))
        XCTAssertTrue(full.contains("Northwind Labs MDM Enrollment"))
    }

    func testExtremeNumbersRenderSafely() throws {
        var report = ReportTests.makeReport(DemoProfiles.all[0])
        report.snapshot.battery.isPresent = true
        report.snapshot.battery.maxCapacitymAh = Int.max
        report.snapshot.battery.designCapacitymAh = 1
        report.snapshot.thermal = ThermalInfo(thermalState: .nominal, fanReadingSupported: true,
                                              fans: [FanReading(index: 0, currentRPM: .infinity), FanReading(index: 1, currentRPM: 1e300)])
        report.snapshot.displays = [DisplayInfo(name: "Color LCD", isBuiltIn: true, refreshRateHz: .nan)]
        let text = ReportTextBuilder.plainText(report)
        XCTAssertTrue(text.contains("200% ("))
        XCTAssertTrue(text.contains("Fan 1: Not available"))
        XCTAssertTrue(text.contains("Fan 2: 20000 RPM"))
    }

    func testBenchmarksAloneMarkReportSimulated() {
        var report = ReportTests.makeReport(DemoProfiles.all[0], simulated: false)
        XCTAssertFalse(report.isSimulated)
        report.benchmarks[0].isSimulated = true
        XCTAssertTrue(report.isSimulated)
    }
}
