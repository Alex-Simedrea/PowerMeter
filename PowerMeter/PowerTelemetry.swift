import Foundation
import IOKit
import IOKit.ps

// MARK: - Models

struct SMCPowerSample: Sendable {
    let systemTotalWatts: Double?
    let chargerInputWatts: Double?
    let batteryPowerWatts: Double?
    let batteryCurrentMilliamps: Double?
    let batteryVoltageMillivolts: Double?
}

struct PowerTelemetryReading: Sendable {
    let chargerPowerMilliwatts: Double?
    let computerPowerMilliwatts: Double?
    let batteryPowerMilliwatts: Double?
    let batteryVoltageMillivolts: Double?
    let batteryAmperageMilliamps: Double?
    let batteryPercentage: Int?
    let isChargerConnected: Bool
    let isCharging: Bool
    let smc: SMCPowerSample?
}

enum BatteryFlowDirection: Sendable {
    case charging
    case discharging
    case idle
}

enum PowerScenario: Equatable, Sendable {
    /// Charger connected, battery idle (full or held at charge limit).
    case chargerHold
    /// Running on battery power (unplugged).
    case discharging
    /// Charger connected and actively charging the battery (1 -> 2 split).
    case charging
    /// Charger connected, but system load exceeds charger output so battery assists (2 -> 1 merge).
    case underpowered

    var title: String {
        switch self {
        case .chargerHold: "Plugged In"
        case .discharging: "On Battery"
        case .charging: "Charging"
        case .underpowered: "Underpowered Charger"
        }
    }

    var shortDescription: String {
        switch self {
        case .chargerHold: "Running directly from charger"
        case .discharging: "Running on battery power"
        case .charging: "Powering Mac & charging battery"
        case .underpowered: "Battery assisting charger"
        }
    }
}

struct PowerSnapshot: Sendable {
    let chargerWatts: Double?
    let computerWatts: Double?
    let batteryWatts: Double?
    let batteryPercentage: Int?
    let isChargerConnected: Bool
    let batteryFlowDirection: BatteryFlowDirection
    let updatedAt: Date
    let errorMessage: String?

    var scenario: PowerScenario {
        if isChargerConnected {
            switch batteryFlowDirection {
            case .charging:
                return .charging
            case .discharging:
                return .underpowered
            case .idle:
                return .chargerHold
            }
        } else {
            return .discharging
        }
    }

    static let loading = PowerSnapshot(
        chargerWatts: nil,
        computerWatts: nil,
        batteryWatts: nil,
        batteryPercentage: nil,
        isChargerConnected: false,
        batteryFlowDirection: .idle,
        updatedAt: .now,
        errorMessage: nil
    )

    static func make(from reading: PowerTelemetryReading, at date: Date = .now) -> PowerSnapshot {
        let smc = reading.smc

        // Prefer live AppleSMC ADC sensors (sub-second updates); fall back to AppleSmartBattery IORegistry.
        let liveVoltage = smc?.batteryVoltageMillivolts ?? reading.batteryVoltageMillivolts
        let liveAmperage = smc?.batteryCurrentMilliamps ?? reading.batteryAmperageMilliamps

        let calculatedBatteryWatts: Double? = if let liveVoltage, let liveAmperage {
            abs(liveVoltage * liveAmperage) / 1_000_000
        } else {
            nil
        }

        let ioregBatteryWatts = reading.batteryPowerMilliwatts.map { abs($0) / 1_000 }
        let ioregComputerWatts = reading.computerPowerMilliwatts.map { max(0, $0) / 1_000 }
        let ioregChargerWatts = reading.chargerPowerMilliwatts.map { max(0, $0) / 1_000 }

        let chargerWatts: Double? = reading.isChargerConnected
            ? (smc?.chargerInputWatts.map { max(0, $0) } ?? ioregChargerWatts)
            : 0

        let rawComputerWatts = smc?.systemTotalWatts.map { max(0, $0) } ?? ioregComputerWatts

        // Determine live battery flow direction
        let direction: BatteryFlowDirection
        if !reading.isChargerConnected {
            direction = .discharging
        } else {
            let smcBattWatts = smc?.batteryPowerWatts.map { max(0, $0) }
            let chargerSurplus = (chargerWatts ?? 0) - (rawComputerWatts ?? 0)
            let chargerDeficit = (rawComputerWatts ?? 0) - (chargerWatts ?? 0)

            if let liveAmperage, liveAmperage < -60 {
                direction = .discharging
            } else if let smcBattWatts, smcBattWatts > 0.5, chargerDeficit > 0.5 {
                direction = .discharging
            } else if reading.isCharging || (liveAmperage ?? 0) > 60 || chargerSurplus > 0.8 {
                let candidateCharge = max(chargerSurplus, calculatedBatteryWatts ?? 0, ioregBatteryWatts ?? 0)
                direction = candidateCharge >= 0.15 ? .charging : .idle
            } else {
                direction = .idle
            }
        }

        // Compute live battery wattage for each flow direction
        let batteryWatts: Double?
        switch direction {
        case .charging:
            if let chargerWatts, let rawComputerWatts, chargerWatts > rawComputerWatts + 0.1 {
                batteryWatts = chargerWatts - rawComputerWatts
            } else if let calculatedBatteryWatts, calculatedBatteryWatts >= 0.1 {
                batteryWatts = calculatedBatteryWatts
            } else {
                batteryWatts = ioregBatteryWatts
            }

        case .discharging:
            if let smcBatt = smc?.batteryPowerWatts, smcBatt >= 0.1 {
                batteryWatts = smcBatt
            } else if reading.isChargerConnected,
                      let rawComputerWatts,
                      let chargerWatts,
                      rawComputerWatts > chargerWatts + 0.1 {
                batteryWatts = rawComputerWatts - chargerWatts
            } else if let calculatedBatteryWatts, calculatedBatteryWatts >= 0.1 {
                batteryWatts = calculatedBatteryWatts
            } else if let ioregBatteryWatts, ioregBatteryWatts >= 0.1 {
                batteryWatts = ioregBatteryWatts
            } else {
                batteryWatts = rawComputerWatts
            }

        case .idle:
            batteryWatts = 0
        }

        // While running on battery, if system load transiently reads 0, use live battery draw
        let effectiveComputerWatts: Double?
        if !reading.isChargerConnected,
           (rawComputerWatts ?? 0) < 0.1,
           let batteryWatts,
           batteryWatts >= 0.1 {
            effectiveComputerWatts = batteryWatts
        } else {
            effectiveComputerWatts = rawComputerWatts
        }

        return PowerSnapshot(
            chargerWatts: chargerWatts,
            computerWatts: effectiveComputerWatts,
            batteryWatts: batteryWatts,
            batteryPercentage: reading.batteryPercentage,
            isChargerConnected: reading.isChargerConnected,
            batteryFlowDirection: direction,
            updatedAt: date,
            errorMessage: nil
        )
    }

    static func unavailable(_ message: String, at date: Date = .now) -> PowerSnapshot {
        PowerSnapshot(
            chargerWatts: nil,
            computerWatts: nil,
            batteryWatts: nil,
            batteryPercentage: nil,
            isChargerConnected: false,
            batteryFlowDirection: .idle,
            updatedAt: date,
            errorMessage: message
        )
    }
}

enum PowerTelemetryError: LocalizedError {
    case batteryServiceUnavailable
    case propertyReadFailed(kern_return_t)
    case telemetryUnavailable

    var errorDescription: String? {
        switch self {
        case .batteryServiceUnavailable:
            "Battery telemetry is not available on this Mac."
        case let .propertyReadFailed(code):
            "Could not read battery telemetry (IOKit error \(code))."
        case .telemetryUnavailable:
            "Live power values are not available."
        }
    }
}

// MARK: - Live AppleSMC Hardware Sensor Reader

private struct SMCKeyDataVers {
    var major: UInt8 = 0
    var minor: UInt8 = 0
    var build: UInt8 = 0
    var reserved: UInt8 = 0
    var release: UInt16 = 0
}

private struct SMCKeyDataPLimit {
    var version: UInt16 = 0
    var length: UInt16 = 0
    var cpuPLimit: UInt32 = 0
    var gpuPLimit: UInt32 = 0
    var memPLimit: UInt32 = 0
}

private struct SMCKeyDataKeyInfo {
    var dataSize: UInt32 = 0
    var dataType: UInt32 = 0
    var dataAttributes: UInt8 = 0
    var _pad0: UInt8 = 0
    var _pad1: UInt8 = 0
    var _pad2: UInt8 = 0
}

/// Exact 80-byte ABI layout expected by AppleSMC's kernel user client (selector 2).
private struct SMCKeyData {
    var key: UInt32 = 0
    var vers = SMCKeyDataVers()
    var pLimitData = SMCKeyDataPLimit()
    var keyInfo = SMCKeyDataKeyInfo()
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var _pad: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: (
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8
    ) = (
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0
    )
}

private final class AppleSMCReader {
    private static let kSMCUserClientOpen: UInt32 = 2
    private static let kSMCReadKey: UInt8 = 5
    private static let kSMCGetKeyInfo: UInt8 = 9

    nonisolated(unsafe) private var connection: io_connect_t = 0
    private var keyInfoCache: [UInt32: (size: UInt32, type: UInt32)] = [:]

    init() {
        open()
    }

    deinit {
        if connection != 0 {
            IOServiceClose(connection)
        }
    }

    private func open() {
        guard MemoryLayout<SMCKeyData>.stride == 80 else { return }
        let service = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceMatching("AppleSMC")
        )
        guard service != IO_OBJECT_NULL else { return }
        defer { IOObjectRelease(service) }

        var conn: io_connect_t = 0
        if IOServiceOpen(service, mach_task_self_, 0, &conn) == KERN_SUCCESS {
            connection = conn
        }
    }

    func readSample() -> SMCPowerSample? {
        if connection == 0 {
            open()
        }
        guard connection != 0 else { return nil }

        let pstr = readNumericKey("PSTR") // System total power (W)
        let pdtr = readNumericKey("PDTR") // DC-in / charger power (W)
        let ppbr = readNumericKey("PPBR") // Battery rail power (W)
        let b0ac = readNumericKey("B0AC") // Battery instantaneous current (mA, signed)
        let b0av = readNumericKey("B0AV") // Battery voltage (mV)

        guard pstr != nil || pdtr != nil || ppbr != nil else {
            return nil
        }

        return SMCPowerSample(
            systemTotalWatts: pstr,
            chargerInputWatts: pdtr,
            batteryPowerWatts: ppbr,
            batteryCurrentMilliamps: b0ac,
            batteryVoltageMillivolts: b0av
        )
    }

    private func readNumericKey(_ keyName: String) -> Double? {
        let key = fourCC(keyName)
        let info: (size: UInt32, type: UInt32)

        if let cached = keyInfoCache[key] {
            info = cached
        } else {
            var input = SMCKeyData()
            var output = SMCKeyData()
            input.key = key
            input.data8 = Self.kSMCGetKeyInfo
            var outSize = MemoryLayout<SMCKeyData>.stride
            let kr = IOConnectCallStructMethod(
                connection,
                Self.kSMCUserClientOpen,
                &input,
                MemoryLayout<SMCKeyData>.stride,
                &output,
                &outSize
            )
            guard kr == KERN_SUCCESS, output.result == 0, output.keyInfo.dataSize > 0 else {
                return nil
            }
            info = (output.keyInfo.dataSize, output.keyInfo.dataType)
            keyInfoCache[key] = info
        }

        var input = SMCKeyData()
        var output = SMCKeyData()
        input.key = key
        input.keyInfo.dataSize = info.size
        input.data8 = Self.kSMCReadKey
        var outSize = MemoryLayout<SMCKeyData>.stride

        let kr = IOConnectCallStructMethod(
            connection,
            Self.kSMCUserClientOpen,
            &input,
            MemoryLayout<SMCKeyData>.stride,
            &output,
            &outSize
        )
        guard kr == KERN_SUCCESS, output.result == 0 else {
            return nil
        }

        let size = Int(min(info.size, 32))
        let raw = withUnsafeBytes(of: output.bytes) { Array($0.prefix(size)) }

        switch info.type {
        case fourCC("flt ") where size == 4:
            let bits = UInt32(raw[0])
                | (UInt32(raw[1]) << 8)
                | (UInt32(raw[2]) << 16)
                | (UInt32(raw[3]) << 24)
            let value = Double(Float(bitPattern: bits))
            return value.isFinite ? value : nil

        case fourCC("sp78") where size == 2:
            let value = Int16(bitPattern: (UInt16(raw[0]) << 8) | UInt16(raw[1]))
            return Double(value) / 256.0

        case fourCC("si16") where size == 2:
            let value = Int16(bitPattern: UInt16(raw[0]) | (UInt16(raw[1]) << 8))
            return Double(value)

        case fourCC("ui16") where size == 2:
            let value = UInt16(raw[0]) | (UInt16(raw[1]) << 8)
            return Double(value)

        default:
            return nil
        }
    }

    private func fourCC(_ string: String) -> UInt32 {
        string.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }
}

// MARK: - Combined Telemetry Reader

final class PowerTelemetryReader {
    private let smcReader = AppleSMCReader()

    func read() throws -> PowerTelemetryReading {
        let service = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceMatching("AppleSmartBattery")
        )

        guard service != IO_OBJECT_NULL else {
            throw PowerTelemetryError.batteryServiceUnavailable
        }
        defer { IOObjectRelease(service) }

        var unmanagedProperties: Unmanaged<CFMutableDictionary>?
        let result = IORegistryEntryCreateCFProperties(
            service,
            &unmanagedProperties,
            kCFAllocatorDefault,
            0
        )

        guard result == KERN_SUCCESS,
              let properties = unmanagedProperties?.takeRetainedValue() as? [String: Any] else {
            throw PowerTelemetryError.propertyReadFailed(result)
        }

        let smcSample = smcReader.readSample()
        let powerTelemetry = properties["PowerTelemetryData"] as? [String: Any]
        let chargerPower = number(in: powerTelemetry, key: "SystemPowerIn")
        let computerPower = number(in: powerTelemetry, key: "SystemLoad")
        let batteryPower = number(in: powerTelemetry, key: "BatteryPower")
        let voltage = number(in: properties, key: "Voltage")
            ?? number(in: properties, key: "AppleRawBatteryVoltage")
        let amperage = number(in: properties, key: "InstantAmperage")
            ?? number(in: properties, key: "Amperage")

        guard smcSample != nil
            || computerPower != nil
            || batteryPower != nil
            || (voltage != nil && amperage != nil) else {
            throw PowerTelemetryError.telemetryUnavailable
        }

        return PowerTelemetryReading(
            chargerPowerMilliwatts: chargerPower,
            computerPowerMilliwatts: computerPower,
            batteryPowerMilliwatts: batteryPower,
            batteryVoltageMillivolts: voltage,
            batteryAmperageMilliamps: amperage,
            batteryPercentage: integer(in: properties, key: "CurrentCapacity"),
            isChargerConnected: boolean(in: properties, key: "ExternalConnected"),
            isCharging: boolean(in: properties, key: "IsCharging"),
            smc: smcSample
        )
    }

    private func number(in dictionary: [String: Any]?, key: String) -> Double? {
        (dictionary?[key] as? NSNumber)?.doubleValue
    }

    private func integer(in dictionary: [String: Any], key: String) -> Int? {
        (dictionary[key] as? NSNumber)?.intValue
    }

    private func boolean(in dictionary: [String: Any], key: String) -> Bool {
        (dictionary[key] as? NSNumber)?.boolValue ?? false
    }
}

// MARK: - Telemetry Provider

@MainActor
final class PowerTelemetryProvider: ObservableObject {
    @Published private(set) var snapshot = PowerSnapshot.loading

    private let reader = PowerTelemetryReader()
    private var pollingTask: Task<Void, Never>?
    nonisolated(unsafe) private var powerSourceRunLoopSource: CFRunLoopSource?

    private var hasPublishedInitial = false
    private var lastPublishedAt: Date = .distantPast
    private var settlingUntil: Date = .distantPast
    private var sampleBuffer: [PowerSnapshot] = []

    private let sampleInterval: Duration = .milliseconds(500)
    private let steadyPublishInterval: TimeInterval = 3.0
    private let settlingPublishInterval: TimeInterval = 0.75
    private let maxBufferedSamples = 6

    init() {
        sample(forceImmediate: true)
        installPowerSourceObserver()
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: self?.sampleInterval ?? .milliseconds(500))
                guard !Task.isCancelled else { return }
                self?.sample(forceImmediate: false)
            }
        }
    }

    deinit {
        pollingTask?.cancel()
        if let source = powerSourceRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
        }
    }

    func refresh() {
        sample(forceImmediate: false)
    }

    private func sample(forceImmediate: Bool) {
        let now = Date()
        let latest: PowerSnapshot
        do {
            latest = .make(from: try reader.read(), at: now)
        } catch {
            latest = .unavailable(
                (error as? LocalizedError)?.errorDescription ?? error.localizedDescription,
                at: now
            )
        }

        let scenarioChanged = !hasPublishedInitial
            || latest.scenario != snapshot.scenario
            || latest.errorMessage != snapshot.errorMessage
        let percentageChanged = latest.batteryPercentage != snapshot.batteryPercentage

        if scenarioChanged || forceImmediate {
            sampleBuffer = [latest]
            snapshot = latest
            hasPublishedInitial = true
            lastPublishedAt = now
            if scenarioChanged {
                // Allow a brief quick settle right after plug/unplug so USB-PD / ADC rails converge fast
                settlingUntil = now.addingTimeInterval(2.0)
            }
            return
        }

        // Accumulate samples for the current scenario
        sampleBuffer.append(latest)
        if sampleBuffer.count > maxBufferedSamples {
            sampleBuffer.removeFirst(sampleBuffer.count - maxBufferedSamples)
        }

        let requiredInterval = now < settlingUntil ? settlingPublishInterval : steadyPublishInterval
        let elapsed = now.timeIntervalSince(lastPublishedAt)

        if percentageChanged || elapsed >= requiredInterval {
            snapshot = averagedSnapshot(latest: latest, samples: sampleBuffer)
            lastPublishedAt = now
        }
    }

    private func averagedSnapshot(latest: PowerSnapshot, samples: [PowerSnapshot]) -> PowerSnapshot {
        guard !samples.isEmpty else { return latest }

        func average(_ values: [Double?]) -> Double? {
            let valid = values.compactMap { $0 }
            guard !valid.isEmpty else { return nil }
            return valid.reduce(0, +) / Double(valid.count)
        }

        return PowerSnapshot(
            chargerWatts: average(samples.map(\.chargerWatts)),
            computerWatts: average(samples.map(\.computerWatts)),
            batteryWatts: average(samples.map(\.batteryWatts)),
            batteryPercentage: latest.batteryPercentage,
            isChargerConnected: latest.isChargerConnected,
            batteryFlowDirection: latest.batteryFlowDirection,
            updatedAt: latest.updatedAt,
            errorMessage: latest.errorMessage
        )
    }

    private func installPowerSourceObserver() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let provider = Unmanaged<PowerTelemetryProvider>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in
                provider.sample(forceImmediate: false)
            }
        }, context)?.takeRetainedValue() else {
            return
        }

        powerSourceRunLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
    }
}
