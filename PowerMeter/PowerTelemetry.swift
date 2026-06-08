import Foundation
import IOKit

struct PowerTelemetryReading: Sendable {
    let chargerPowerMilliwatts: Double?
    let computerPowerMilliwatts: Double?
    let batteryPowerMilliwatts: Double?
    let batteryVoltageMillivolts: Double?
    let batteryAmperageMilliamps: Double?
    let batteryPercentage: Int?
    let isChargerConnected: Bool
    let isCharging: Bool
}

enum BatteryFlowDirection: Sendable {
    case charging
    case discharging
    case idle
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
        let directBatteryPower = reading.batteryPowerMilliwatts.map(abs)
        let calculatedBatteryPower: Double?

        if let voltage = reading.batteryVoltageMillivolts,
           let amperage = reading.batteryAmperageMilliamps {
            calculatedBatteryPower = abs(voltage * amperage / 1_000)
        } else {
            calculatedBatteryPower = nil
        }

        let batteryPower = directBatteryPower ?? calculatedBatteryPower
        let direction: BatteryFlowDirection

        if let batteryPower, batteryPower < 100 {
            direction = .idle
        } else if let amperage = reading.batteryAmperageMilliamps, amperage < 0 {
            direction = .discharging
        } else if reading.isCharging {
            direction = .charging
        } else if !reading.isChargerConnected,
                  batteryPower != nil {
            direction = .discharging
        } else {
            direction = .idle
        }

        return PowerSnapshot(
            chargerWatts: reading.isChargerConnected
                ? reading.chargerPowerMilliwatts.map { max(0, $0) / 1_000 }
                : 0,
            computerWatts: reading.computerPowerMilliwatts.map { max(0, $0) / 1_000 },
            batteryWatts: batteryPower.map { $0 / 1_000 },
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

struct PowerTelemetryReader: Sendable {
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

        let powerTelemetry = properties["PowerTelemetryData"] as? [String: Any]
        let chargerPower = number(in: powerTelemetry, key: "SystemPowerIn")
        let computerPower = number(in: powerTelemetry, key: "SystemLoad")
        let batteryPower = number(in: powerTelemetry, key: "BatteryPower")
        let voltage = number(in: properties, key: "Voltage")
            ?? number(in: properties, key: "AppleRawBatteryVoltage")
        let amperage = number(in: properties, key: "InstantAmperage")
            ?? number(in: properties, key: "Amperage")

        guard computerPower != nil || batteryPower != nil || (voltage != nil && amperage != nil) else {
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
            isCharging: boolean(in: properties, key: "IsCharging")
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

@MainActor
final class PowerTelemetryProvider: ObservableObject {
    @Published private(set) var snapshot = PowerSnapshot.loading

    private let reader = PowerTelemetryReader()
    private var pollingTask: Task<Void, Never>?

    init() {
        refresh()
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.refresh()
            }
        }
    }

    deinit {
        pollingTask?.cancel()
    }

    private func refresh() {
        do {
            snapshot = .make(from: try reader.read())
        } catch {
            snapshot = .unavailable(
                (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            )
        }
    }
}
