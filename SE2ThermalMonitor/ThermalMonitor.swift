import Foundation
import SwiftUI
import UIKit
import Combine

enum ThermalLevel: Int, CaseIterable, Identifiable {
    case nominal = 0
    case fair = 1
    case serious = 2
    case critical = 3

    var id: Int { rawValue }

    init(from state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .nominal
        }
    }

    var title: String {
        switch self {
        case .nominal: return "Bình thường"
        case .fair: return "Hơi ấm"
        case .serious: return "Nóng"
        case .critical: return "Rất nóng"
        }
    }

    var detail: String {
        switch self {
        case .nominal:
            return "Nhiệt độ hệ thống ổn định, iPhone SE 2 hoạt động ở hiệu năng tối đa."
        case .fair:
            return "Máy hơi ấm lên. Nên hạn chế vừa sạc vừa chơi game nặng."
        case .serious:
            return "Cảnh báo nóng! Hệ thống có thể giảm độ sáng và xung nhịp chip A13."
        case .critical:
            return "Quá nhiệt nghiêm trọng! Hãy tạm ngừng sử dụng, tháo ốp lưng và để máy nghỉ."
        }
    }

    var color: Color {
        switch self {
        case .nominal: return .green
        case .fair: return .yellow
        case .serious: return .orange
        case .critical: return .red
        }
    }

    var iconName: String {
        switch self {
        case .nominal: return "thermometer.snowflake"
        case .fair: return "thermometer"
        case .serious: return "flame.fill"
        case .critical: return "exclamationmark.triangle.fill"
        }
    }

    var badgeText: String {
        switch self {
        case .nominal: return "AN TOÀN"
        case .fair: return "ẤM NHẸ"
        case .serious: return "CẢNH BÁO"
        case .critical: return "NGUY HIỂM"
        }
    }
}

struct ThermalSample: Identifiable {
    let id = UUID()
    let timestamp: Date
    let level: ThermalLevel
    let batteryPercent: Int
    let isCharging: Bool
}

final class ThermalMonitor: ObservableObject {
    @Published var currentLevel: ThermalLevel = .nominal
    @Published var batteryPercent: Int = 0
    @Published var batteryStateText: String = "Không xác định"
    @Published var isCharging: Bool = false
    @Published var isLowPowerMode: Bool = false
    @Published var uptimeText: String = "0g 0p"
    @Published var lastUpdated: Date = Date()
    @Published var history: [ThermalSample] = []
    @Published var deviceModel: String = ""
    @Published var iosVersion: String = ""
    @Published var peakLevel: ThermalLevel = .nominal

    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private let maxSamples = 60

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        self.deviceModel = Self.hardwareIdentifier()
        self.iosVersion = UIDevice.current.systemVersion

        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refresh()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)
            .merge(with: NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification))
            .merge(with: NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refresh()
            }
            .store(in: &cancellables)

        refresh()
        startTimer(interval: 5.0)
    }

    deinit {
        timer?.invalidate()
    }

    func startTimer(interval: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func refresh() {
        let info = ProcessInfo.processInfo
        let level = ThermalLevel(from: info.thermalState)
        currentLevel = level
        if level.rawValue > peakLevel.rawValue {
            peakLevel = level
        }

        let rawBattery = UIDevice.current.batteryLevel
        batteryPercent = rawBattery >= 0 ? Int((rawBattery * 100).rounded()) : -1

        switch UIDevice.current.batteryState {
        case .charging:
            batteryStateText = "Đang sạc"
            isCharging = true
        case .full:
            batteryStateText = "Đầy pin"
            isCharging = true
        case .unplugged:
            batteryStateText = "Dùng pin"
            isCharging = false
        case .unknown:
            batteryStateText = "Không rõ"
            isCharging = false
        @unknown default:
            batteryStateText = "Không rõ"
            isCharging = false
        }

        isLowPowerMode = info.isLowPowerModeEnabled
        uptimeText = Self.formatUptime(info.systemUptime)
        lastUpdated = Date()

        let sample = ThermalSample(
            timestamp: lastUpdated,
            level: level,
            batteryPercent: max(0, batteryPercent),
            isCharging: isCharging
        )
        history.append(sample)
        if history.count > maxSamples {
            history.removeFirst(history.count - maxSamples)
        }
    }

    func resetHistory() {
        history.removeAll()
        peakLevel = currentLevel
        refresh()
    }

    func exportCSV() -> String {
        let formatter = ISO8601DateFormatter()
        var lines = ["timestamp,thermal_level_code,thermal_state,battery_percent,charging"]
        for sample in history {
            lines.append("\(formatter.string(from: sample.timestamp)),\(sample.level.rawValue),\(sample.level.title),\(sample.batteryPercent),\(sample.isCharging)")
        }
        return lines.joined(separator: "\n")
    }

    private static func formatUptime(_ seconds: TimeInterval) -> String {
        let totalMinutes = Int(seconds) / 60
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let minutes = totalMinutes % 60
        if days > 0 {
            return "\(days)n \(hours)g \(minutes)p"
        }
        return "\(hours)g \(minutes)p"
    }

    private static func hardwareIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machineMirror = Mirror(reflecting: systemInfo.machine)
        let identifier = machineMirror.children.reduce("") { acc, element in
            guard let value = element.value as? Int8, value != 0 else { return acc }
            return acc + String(UnicodeScalar(UInt8(value)))
        }
        if identifier == "iPhone12,8" {
            return "iPhone SE (2nd gen)"
        }
        return identifier.isEmpty ? "iPhone" : identifier
    }
}
