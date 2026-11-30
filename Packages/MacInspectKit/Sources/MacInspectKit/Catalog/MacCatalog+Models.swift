import Foundation

extension MacCatalog {
    typealias Cores = MacModelSpec.CoreConfiguration
    typealias Ports = MacModelSpec.PortLayout

    static let t2Identifiers: Set<String> = [
        "MacBookAir8,1", "MacBookAir8,2", "MacBookAir9,1",
        "MacBookPro15,1", "MacBookPro15,2", "MacBookPro15,3", "MacBookPro15,4",
        "MacBookPro16,1", "MacBookPro16,2", "MacBookPro16,3", "MacBookPro16,4"
    ]

    private static func intel(_ cores: Int...) -> [Cores] {
        cores.map { Cores(cpuCores: $0) }
    }

    private static func apple(_ performance: Int, _ efficiency: Int, gpu: [Int]) -> [Cores] {
        gpu.map { Cores(cpuCores: performance + efficiency, performanceCores: performance, efficiencyCores: efficiency, gpuCores: $0) }
    }

    private static func thunderbolt(_ count: Int, magSafe: Bool = false) -> Ports {
        Ports(thunderboltOrUSBC: count, hdmi: false, sdCardReader: false, magSafe: magSafe)
    }

    private static func proPorts(thunderbolt count: Int) -> Ports {
        Ports(thunderboltOrUSBC: count, hdmi: true, sdCardReader: true, magSafe: true)
    }

    private static let proStorage = [512, 1024, 2048, 4096, 8192]
    private static let airStorage = [256, 512, 1024, 2048]

    private enum Issue {
        static let butterfly = "Butterfly keyboard (2016–2019): keys can stick, repeat or stop registering; Apple's former Keyboard Service Program covered it — test every key."
        static let flexgate = "Display flex cable wear ('flexgate', mainly 2016–2018 13\"/15\" models): uneven 'stage light' backlight at the bottom edge or backlight cutting out past ~40° lid angle."
        static let nonTouchBarSSD = "Apple ran an SSD service program for 128 GB / 256 GB units sold June 2017–June 2018 (drive failure / data loss risk); ask whether it was serviced."
        static let nonTouchBarBattery = "Apple ran a battery replacement program for 2016–2017 non-Touch Bar 13\" units with early battery failure."
        static let speakerPop = "Some units produce popping or crackling from the speakers; listen carefully during the speaker tests."
        static let airIntelFan = "The fan is not ducted to a heatsink; heavy throttling under sustained load is expected on this design."
        static let fanless = "Fanless design: performance drops under sustained load — expected behaviour, not a defect."
        static let singleNAND = "256 GB configurations use a single NAND package; SSD speeds are roughly half of 512 GB+ models — expected."
        static let miniLED = "Mini-LED panel: slight blooming around bright objects on black and the camera notch are normal, not defects."
    }

    // batteryDesignCapacitymAh values are approximate factory design capacities (Apple's Wh ÷ pack nominal voltage).
    static let intelMacBookPro: [MacModelSpec] = [
        MacModelSpec(
            modelIdentifiers: ["MacBookPro14,1"], marketingName: "MacBook Pro (13-inch, 2017, Two Thunderbolt 3 ports)",
            year: 2017, chipFamily: "Intel Core i5/i7 (Kaby Lake, dual-core)", isAppleSilicon: false,
            coreConfigurations: intel(2), memoryOptionsGB: [8, 16], storageOptionsGB: [128, 256, 512, 1024],
            ports: thunderbolt(2), hasTouchBar: false, hasTouchID: false, hasFans: true,
            knownIssues: [Issue.butterfly, Issue.flexgate, Issue.nonTouchBarSSD, Issue.nonTouchBarBattery], batteryDesignCapacitymAh: 4781
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookPro14,2"], marketingName: "MacBook Pro (13-inch, 2017, Four Thunderbolt 3 ports)",
            year: 2017, chipFamily: "Intel Core i5/i7 (Kaby Lake, dual-core)", isAppleSilicon: false,
            coreConfigurations: intel(2), memoryOptionsGB: [8, 16], storageOptionsGB: [256, 512, 1024],
            ports: thunderbolt(4), hasTouchBar: true, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.butterfly, Issue.flexgate], batteryDesignCapacitymAh: 4314
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookPro14,3"], marketingName: "MacBook Pro (15-inch, 2017)",
            year: 2017, chipFamily: "Intel Core i7 (Kaby Lake, quad-core)", isAppleSilicon: false,
            coreConfigurations: intel(4), memoryOptionsGB: [16], storageOptionsGB: [256, 512, 1024, 2048],
            ports: thunderbolt(4), hasTouchBar: true, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.butterfly, Issue.flexgate], batteryDesignCapacitymAh: 6667
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookPro15,2"], marketingName: "MacBook Pro (13-inch, 2018–2019, Four Thunderbolt 3 ports)",
            year: 2018, chipFamily: "Intel Core i5/i7 (Coffee Lake, quad-core)", isAppleSilicon: false,
            coreConfigurations: intel(4), memoryOptionsGB: [8, 16], storageOptionsGB: [256, 512, 1024, 2048],
            ports: thunderbolt(4), hasTouchBar: true, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.butterfly, Issue.flexgate], batteryDesignCapacitymAh: 5086
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookPro15,1", "MacBookPro15,3"], marketingName: "MacBook Pro (15-inch, 2018–2019)",
            year: 2018, chipFamily: "Intel Core i7/i9 (Coffee Lake, 6- or 8-core)", isAppleSilicon: false,
            coreConfigurations: intel(6, 8), memoryOptionsGB: [16, 32], storageOptionsGB: [256, 512, 1024, 2048, 4096],
            ports: thunderbolt(4), hasTouchBar: true, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.butterfly, Issue.flexgate], batteryDesignCapacitymAh: 7336
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookPro15,4"], marketingName: "MacBook Pro (13-inch, 2019, Two Thunderbolt 3 ports)",
            year: 2019, chipFamily: "Intel Core i5/i7 (Coffee Lake, quad-core)", isAppleSilicon: false,
            coreConfigurations: intel(4), memoryOptionsGB: [8, 16], storageOptionsGB: [128, 256, 512, 1024, 2048],
            ports: thunderbolt(2), hasTouchBar: true, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.butterfly], batteryDesignCapacitymAh: 5103
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookPro16,1", "MacBookPro16,4"], marketingName: "MacBook Pro (16-inch, 2019)",
            year: 2019, chipFamily: "Intel Core i7/i9 (Coffee Lake, 6- or 8-core)", isAppleSilicon: false,
            coreConfigurations: intel(6, 8), memoryOptionsGB: [16, 32, 64], storageOptionsGB: proStorage,
            ports: thunderbolt(4), hasTouchBar: true, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.speakerPop], batteryDesignCapacitymAh: 8790
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookPro16,2"], marketingName: "MacBook Pro (13-inch, 2020, Four Thunderbolt 3 ports)",
            year: 2020, chipFamily: "Intel Core i5/i7 (Ice Lake, quad-core)", isAppleSilicon: false,
            coreConfigurations: intel(4), memoryOptionsGB: [16, 32], storageOptionsGB: [512, 1024, 2048, 4096],
            ports: thunderbolt(4), hasTouchBar: true, hasTouchID: true, hasFans: true, batteryDesignCapacitymAh: 5103
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookPro16,3"], marketingName: "MacBook Pro (13-inch, 2020, Two Thunderbolt 3 ports)",
            year: 2020, chipFamily: "Intel Core i5/i7 (Coffee Lake, quad-core)", isAppleSilicon: false,
            coreConfigurations: intel(4), memoryOptionsGB: [8, 16], storageOptionsGB: [256, 512, 1024, 2048],
            ports: thunderbolt(2), hasTouchBar: true, hasTouchID: true, hasFans: true, batteryDesignCapacitymAh: 5103
        )
    ]

    static let intelMacBookAir: [MacModelSpec] = [
        MacModelSpec(
            modelIdentifiers: ["MacBookAir7,2"], marketingName: "MacBook Air (13-inch, Early 2015 / 2017)",
            year: 2017, chipFamily: "Intel Core i5/i7 (Broadwell, dual-core)", isAppleSilicon: false,
            coreConfigurations: intel(2), memoryOptionsGB: [4, 8], storageOptionsGB: [128, 256, 512],
            ports: Ports(thunderboltOrUSBC: 1, usbA: 2, hdmi: false, sdCardReader: true, magSafe: true),
            hasTouchBar: false, hasTouchID: false, hasFans: true, hasForceTouchTrackpad: false, batteryDesignCapacitymAh: 7150
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookAir8,1"], marketingName: "MacBook Air (Retina, 13-inch, 2018)",
            year: 2018, chipFamily: "Intel Core i5 (Amber Lake, dual-core)", isAppleSilicon: false,
            coreConfigurations: intel(2), memoryOptionsGB: [8, 16], storageOptionsGB: [128, 256, 512, 1024, 1536],
            ports: thunderbolt(2), hasTouchBar: false, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.butterfly], batteryDesignCapacitymAh: 4380
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookAir8,2"], marketingName: "MacBook Air (Retina, 13-inch, 2019)",
            year: 2019, chipFamily: "Intel Core i5 (Amber Lake, dual-core)", isAppleSilicon: false,
            coreConfigurations: intel(2), memoryOptionsGB: [8, 16], storageOptionsGB: [128, 256, 512, 1024],
            ports: thunderbolt(2), hasTouchBar: false, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.butterfly], batteryDesignCapacitymAh: 4380
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookAir9,1"], marketingName: "MacBook Air (Retina, 13-inch, 2020)",
            year: 2020, chipFamily: "Intel Core i3/i5/i7 (Ice Lake, dual- or quad-core)", isAppleSilicon: false,
            coreConfigurations: intel(2, 4), memoryOptionsGB: [8, 16], storageOptionsGB: airStorage,
            ports: thunderbolt(2), hasTouchBar: false, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.airIntelFan], batteryDesignCapacitymAh: 4380
        )
    ]

    static let appleSiliconMacBookPro: [MacModelSpec] = [
        MacModelSpec(
            modelIdentifiers: ["MacBookPro17,1"], marketingName: "MacBook Pro (13-inch, M1, 2020)",
            year: 2020, chipFamily: "M1", isAppleSilicon: true,
            coreConfigurations: apple(4, 4, gpu: [8]), memoryOptionsGB: [8, 16], storageOptionsGB: airStorage,
            ports: thunderbolt(2), hasTouchBar: true, hasTouchID: true, hasFans: true, batteryDesignCapacitymAh: 5103
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookPro18,3", "MacBookPro18,4"], marketingName: "MacBook Pro (14-inch, 2021)",
            year: 2021, chipFamily: "M1 Pro or M1 Max", isAppleSilicon: true,
            coreConfigurations: apple(6, 2, gpu: [14]) + apple(8, 2, gpu: [14, 16, 24, 32]),
            memoryOptionsGB: [16, 32, 64], storageOptionsGB: proStorage,
            ports: proPorts(thunderbolt: 3), hasTouchBar: false, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.miniLED], batteryDesignCapacitymAh: 6249
        ),
        MacModelSpec(
            modelIdentifiers: ["MacBookPro18,1", "MacBookPro18,2"], marketingName: "MacBook Pro (16-inch, 2021)",
            year: 2021, chipFamily: "M1 Pro or M1 Max", isAppleSilicon: true,
            coreConfigurations: apple(8, 2, gpu: [16, 24, 32]),
            memoryOptionsGB: [16, 32, 64], storageOptionsGB: proStorage,
            ports: proPorts(thunderbolt: 3), hasTouchBar: false, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.miniLED], batteryDesignCapacitymAh: 8693
        ),
        MacModelSpec(
            modelIdentifiers: ["Mac14,7"], marketingName: "MacBook Pro (13-inch, M2, 2022)",
            year: 2022, chipFamily: "M2", isAppleSilicon: true,
            coreConfigurations: apple(4, 4, gpu: [10]), memoryOptionsGB: [8, 16, 24], storageOptionsGB: airStorage,
            ports: thunderbolt(2), hasTouchBar: true, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.singleNAND], batteryDesignCapacitymAh: 5103
        ),
        MacModelSpec(
            modelIdentifiers: ["Mac14,5", "Mac14,9"], marketingName: "MacBook Pro (14-inch, 2023)",
            year: 2023, chipFamily: "M2 Pro or M2 Max", isAppleSilicon: true,
            coreConfigurations: apple(6, 4, gpu: [16]) + apple(8, 4, gpu: [19, 30, 38]),
            memoryOptionsGB: [16, 32, 64, 96], storageOptionsGB: proStorage,
            ports: proPorts(thunderbolt: 3), hasTouchBar: false, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.miniLED], batteryDesignCapacitymAh: 6249
        ),
        MacModelSpec(
            modelIdentifiers: ["Mac14,6", "Mac14,10"], marketingName: "MacBook Pro (16-inch, 2023)",
            year: 2023, chipFamily: "M2 Pro or M2 Max", isAppleSilicon: true,
            coreConfigurations: apple(8, 4, gpu: [19, 30, 38]),
            memoryOptionsGB: [16, 32, 64, 96], storageOptionsGB: proStorage,
            ports: proPorts(thunderbolt: 3), hasTouchBar: false, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.miniLED], batteryDesignCapacitymAh: 8693
        ),
        MacModelSpec(
            modelIdentifiers: ["Mac15,3"], marketingName: "MacBook Pro (14-inch, M3, Nov 2023)",
            year: 2023, chipFamily: "M3", isAppleSilicon: true,
            coreConfigurations: apple(4, 4, gpu: [10]), memoryOptionsGB: [8, 16, 24], storageOptionsGB: [512, 1024, 2048],
            ports: proPorts(thunderbolt: 2), hasTouchBar: false, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.miniLED], batteryDesignCapacitymAh: 6249
        ),
        MacModelSpec(
            modelIdentifiers: ["Mac15,6", "Mac15,8", "Mac15,10"], marketingName: "MacBook Pro (14-inch, M3 Pro or M3 Max, Nov 2023)",
            year: 2023, chipFamily: "M3 Pro or M3 Max", isAppleSilicon: true,
            coreConfigurations: apple(5, 6, gpu: [14]) + apple(6, 6, gpu: [18]) + apple(10, 4, gpu: [30]) + apple(12, 4, gpu: [40]),
            memoryOptionsGB: [18, 36, 48, 64, 96, 128], storageOptionsGB: proStorage,
            ports: proPorts(thunderbolt: 3), hasTouchBar: false, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.miniLED], batteryDesignCapacitymAh: 6323
        ),
        MacModelSpec(
            modelIdentifiers: ["Mac15,7", "Mac15,9", "Mac15,11"], marketingName: "MacBook Pro (16-inch, Nov 2023)",
            year: 2023, chipFamily: "M3 Pro or M3 Max", isAppleSilicon: true,
            coreConfigurations: apple(6, 6, gpu: [18]) + apple(10, 4, gpu: [30]) + apple(12, 4, gpu: [40]),
            memoryOptionsGB: [18, 36, 48, 64, 96, 128], storageOptionsGB: proStorage,
            ports: proPorts(thunderbolt: 3), hasTouchBar: false, hasTouchID: true, hasFans: true,
            knownIssues: [Issue.miniLED], batteryDesignCapacitymAh: 8693
        )
    ]

    static let appleSiliconMacBookAir: [MacModelSpec] = [
        MacModelSpec(
            modelIdentifiers: ["MacBookAir10,1"], marketingName: "MacBook Air (M1, 2020)",
            year: 2020, chipFamily: "M1", isAppleSilicon: true,
            coreConfigurations: apple(4, 4, gpu: [7, 8]), memoryOptionsGB: [8, 16], storageOptionsGB: airStorage,
            ports: thunderbolt(2), hasTouchBar: false, hasTouchID: true, hasFans: false,
            knownIssues: [Issue.fanless], batteryDesignCapacitymAh: 4382
        ),
        MacModelSpec(
            modelIdentifiers: ["Mac14,2"], marketingName: "MacBook Air (M2, 2022)",
            year: 2022, chipFamily: "M2", isAppleSilicon: true,
            coreConfigurations: apple(4, 4, gpu: [8, 10]), memoryOptionsGB: [8, 16, 24], storageOptionsGB: airStorage,
            ports: thunderbolt(2, magSafe: true), hasTouchBar: false, hasTouchID: true, hasFans: false,
            knownIssues: [Issue.fanless, Issue.singleNAND], batteryDesignCapacitymAh: 4614
        ),
        MacModelSpec(
            modelIdentifiers: ["Mac14,15"], marketingName: "MacBook Air (15-inch, M2, 2023)",
            year: 2023, chipFamily: "M2", isAppleSilicon: true,
            coreConfigurations: apple(4, 4, gpu: [10]), memoryOptionsGB: [8, 16, 24], storageOptionsGB: airStorage,
            ports: thunderbolt(2, magSafe: true), hasTouchBar: false, hasTouchID: true, hasFans: false,
            knownIssues: [Issue.fanless], batteryDesignCapacitymAh: 5833
        ),
        MacModelSpec(
            modelIdentifiers: ["Mac15,12"], marketingName: "MacBook Air (13-inch, M3, 2024)",
            year: 2024, chipFamily: "M3", isAppleSilicon: true,
            coreConfigurations: apple(4, 4, gpu: [8, 10]), memoryOptionsGB: [8, 16, 24], storageOptionsGB: airStorage,
            ports: thunderbolt(2, magSafe: true), hasTouchBar: false, hasTouchID: true, hasFans: false,
            knownIssues: [Issue.fanless], batteryDesignCapacitymAh: 4614
        ),
        MacModelSpec(
            modelIdentifiers: ["Mac15,13"], marketingName: "MacBook Air (15-inch, M3, 2024)",
            year: 2024, chipFamily: "M3", isAppleSilicon: true,
            coreConfigurations: apple(4, 4, gpu: [10]), memoryOptionsGB: [8, 16, 24], storageOptionsGB: airStorage,
            ports: thunderbolt(2, magSafe: true), hasTouchBar: false, hasTouchID: true, hasFans: false,
            knownIssues: [Issue.fanless], batteryDesignCapacitymAh: 5833
        )
    ]
}
