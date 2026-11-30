import XCTest
@testable import MacInspectKit

final class ParsingTestsCommands: XCTestCase {
    func testCsrutil() {
        XCTAssertEqual(CsrutilParser.parse("System Integrity Protection status: enabled.\n"), true)
        XCTAssertEqual(CsrutilParser.parse("System Integrity Protection status: disabled."), false)
        XCTAssertEqual(CsrutilParser.parse("""
        System Integrity Protection status: unknown (Custom Configuration).

        Configuration:
            Apple Internal: disabled
            Kext Signing: disabled
        """), false)
        XCTAssertNil(CsrutilParser.parse(""))
        XCTAssertNil(CsrutilParser.parse("csrutil: command not found"))
    }

    func testFdesetup() {
        XCTAssertEqual(FdesetupParser.parse("FileVault is On.\n"), true)
        XCTAssertEqual(FdesetupParser.parse("FileVault is Off."), false)
        XCTAssertEqual(FdesetupParser.parse("FileVault is Off, but will be enabled after the next restart."), false)
        XCTAssertEqual(FdesetupParser.parse("FileVault is On.\nEncryption in progress: Percent completed = 42.1"), true)
        XCTAssertNil(FdesetupParser.parse("Error: unexpected"))
    }

    func testSpctl() {
        XCTAssertEqual(SpctlParser.parse("assessments enabled\n"), true)
        XCTAssertEqual(SpctlParser.parse("assessments disabled"), false)
        XCTAssertNil(SpctlParser.parse(""))
    }

    func testProfilesEnrollment() throws {
        let unmanaged = try XCTUnwrap(ProfilesStatusParser.parse("Enrolled via DEP: No\nMDM enrollment: No\n"))
        XCTAssertEqual(unmanaged.depEnrolled, false)
        XCTAssertEqual(unmanaged.mdmEnrolled, false)
        XCTAssertNil(unmanaged.mdmUserApproved)

        let managed = try XCTUnwrap(ProfilesStatusParser.parse("""
        Enrolled via DEP: Yes
        MDM enrollment: Yes (User Approved)
        MDM server: https://mdm.example.com/checkin
        """))
        XCTAssertEqual(managed.depEnrolled, true)
        XCTAssertEqual(managed.mdmEnrolled, true)
        XCTAssertEqual(managed.mdmUserApproved, true)

        XCTAssertNil(ProfilesStatusParser.parse(""))
        XCTAssertNil(ProfilesStatusParser.parse("profiles: command requires root"))
    }

    func testPmsetTherm() {
        XCTAssertEqual(PmsetThermParser.parse("""
        CPU Power notify
        \tCPU_Scheduler_Limit \t= 100
        \tCPU_Available_CPUs \t= 8
        \tCPU_Speed_Limit \t= 72
        """), 72)
        XCTAssertNil(PmsetThermParser.parse("""
        Note: No thermal warning level has been recorded
        Note: No performance warning level has been recorded
        Note: No CPU power status has been recorded
        """))
        XCTAssertNil(PmsetThermParser.parse("CPU_Speed_Limit = abc"))
    }

    func testLaunchctlDisabledModernAndLegacy() {
        let modern = LaunchctlDisabledParser.parse("""
        disabled services = {
        \t"com.apple.ftpd" => disabled
        \t"com.openssh.sshd" => enabled
        \t"com.apple.screensharing" => disabled
        }
        """)
        XCTAssertEqual(modern["com.openssh.sshd"], true)
        XCTAssertEqual(modern["com.apple.screensharing"], false)
        XCTAssertEqual(modern["com.apple.ftpd"], false)

        let legacy = LaunchctlDisabledParser.parse("""
        disabled services = {
        \t"com.openssh.sshd" => true
        \t"com.apple.screensharing" => false
        }
        """)
        XCTAssertEqual(legacy["com.openssh.sshd"], false)
        XCTAssertEqual(legacy["com.apple.screensharing"], true)

        XCTAssertTrue(LaunchctlDisabledParser.parse("").isEmpty)
        XCTAssertTrue(LaunchctlDisabledParser.parse("=> enabled\ngarbage").isEmpty)
    }

    func testAllowlistValidation() {
        XCTAssertTrue(AllowedCommand.isValidBSDDisk("disk0"))
        XCTAssertTrue(AllowedCommand.isValidBSDDisk("disk12"))
        XCTAssertFalse(AllowedCommand.isValidBSDDisk("disk"))
        XCTAssertFalse(AllowedCommand.isValidBSDDisk("disk0s1"))
        XCTAssertFalse(AllowedCommand.isValidBSDDisk("disk0; rm -rf /"))
        XCTAssertNil(AllowedCommand.smartctlHealth(.homebrewAppleSilicon, bsdDevice: "../etc").invocation)
        XCTAssertNil(AllowedCommand.systemProfiler([], detailLevel: .basic).invocation)

        let profiler = AllowedCommand.systemProfiler([.hardware, .power], detailLevel: .basic).invocation
        XCTAssertEqual(profiler?.executable, "/usr/sbin/system_profiler")
        XCTAssertEqual(profiler?.arguments, ["-json", "-detailLevel", "basic", "SPHardwareDataType", "SPPowerDataType"])
        XCTAssertEqual(AllowedCommand.csrutilStatus.invocation?.arguments, ["status"])
        XCTAssertEqual(AllowedCommand.smartctlHealth(.homebrewIntel, bsdDevice: "disk0").invocation?.arguments, ["-a", "-j", "disk0"])
    }

    func testWiFiNameMapping() {
        XCTAssertEqual(WiFiProbe.phyModeName(6), "802.11ax")
        XCTAssertNil(WiFiProbe.phyModeName(0))
        XCTAssertEqual(WiFiProbe.bandName(1), "2.4 GHz")
        XCTAssertEqual(WiFiProbe.bandName(3), "6 GHz")
        XCTAssertNil(WiFiProbe.bandName(0))
    }
}
