import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var monitor = ThermalMonitor()
    @State private var refreshInterval: Double = 5
    @State private var showingShareSheet = false
    @State private var csvText = ""

    private let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    statusHeroCard
                    metricsGrid
                    historyChartCard
                    controlsCard
                    noteCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Nhiệt độ SE 2")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: monitor.refresh) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Cập nhật ngay")
                }
            }
            .sheet(isPresented: $showingShareSheet) {
                ShareSheet(items: [csvText])
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var statusHeroCard: some View {
        VStack(spacing: 12) {
            HStack {
                Label(monitor.deviceModel, systemImage: "iphone")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text(monitor.currentLevel.badgeText)
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(monitor.currentLevel.color.opacity(0.18))
                    .foregroundColor(monitor.currentLevel.color)
                    .clipShape(Capsule())
            }

            Image(systemName: monitor.currentLevel.iconName)
                .font(.system(size: 56, weight: .semibold))
                .foregroundColor(monitor.currentLevel.color)
                .padding(.top, 4)

            Text(monitor.currentLevel.title)
                .font(.largeTitle.bold())
                .foregroundColor(.primary)

            Text(monitor.currentLevel.detail)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)

            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.caption2)
                Text("Cập nhật lúc \(timeFormatter.string(from: monitor.lastUpdated))")
                    .font(.caption2)
            }
            .foregroundColor(.secondary)
            .padding(.top, 2)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(monitor.currentLevel.color.opacity(0.35), lineWidth: 1.5)
        )
    }

    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            metricTile(
                title: "Pin",
                value: monitor.batteryPercent >= 0 ? "\(monitor.batteryPercent)%" : "N/A",
                subtitle: monitor.batteryStateText,
                icon: monitor.isCharging ? "battery.100.bolt" : "battery.75",
                accent: monitor.isCharging ? .blue : .green
            )
            metricTile(
                title: "Đỉnh phiên này",
                value: monitor.peakLevel.title,
                subtitle: "Mức cao nhất",
                icon: "flame.fill",
                accent: monitor.peakLevel.color
            )
            metricTile(
                title: "Nguồn điện thấp",
                value: monitor.isLowPowerMode ? "Đang bật" : "Tắt",
                subtitle: "iOS \(monitor.iosVersion)",
                icon: "leaf.fill",
                accent: monitor.isLowPowerMode ? .orange : .secondary
            )
            metricTile(
                title: "Thời gian chạy",
                value: monitor.uptimeText,
                subtitle: "Từ lần khởi động",
                icon: "timer",
                accent: .purple
            )
        }
    }

    private func metricTile(title: String, value: String, subtitle: String, icon: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .foregroundColor(accent)
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
            }
            Text(value)
                .font(.headline)
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(subtitle)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }

    private var historyChartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Lịch sử mức nhiệt (\(monitor.history.count) mẫu)")
                    .font(.headline)
                Spacer()
                Button("Xóa") {
                    monitor.resetHistory()
                }
                .font(.caption.bold())
            }

            ThermalHistoryChart(samples: monitor.history)
                .frame(height: 150)

            HStack {
                ForEach(ThermalLevel.allCases) { level in
                    HStack(spacing: 4) {
                        Circle()
                            .fill(level.color)
                            .frame(width: 7, height: 7)
                        Text(level.title)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    if level != .critical {
                        Spacer(minLength: 4)
                    }
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(16)
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Thiết lập & xuất log")
                .font(.headline)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Chu kỳ cập nhật")
                        .font(.subheadline)
                    Spacer()
                    Text("\(Int(refreshInterval)) giây")
                        .font(.subheadline.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                Slider(value: $refreshInterval, in: 2...30, step: 1) { editing in
                    if !editing {
                        monitor.startTimer(interval: refreshInterval)
                    }
                }
            }

            Button {
                csvText = monitor.exportCSV()
                showingShareSheet = true
            } label: {
                Label("Chia sẻ log CSV", systemImage: "square.and.arrow.up")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(10)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(16)
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Lưu ý về cảm biến iOS", systemImage: "info.circle")
                .font(.subheadline.bold())
            Text("Trên iPhone chưa jailbreak, Apple chỉ cho phép ứng dụng đọc 4 mức nhiệt hệ thống qua ProcessInfo.thermalState (Bình thường / Hơi ấm / Nóng / Rất nóng), không cấp quyền đọc trực tiếp °C từ cảm biến pin/CPU.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }
}

struct ThermalHistoryChart: View {
    let samples: [ThermalSample]

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let usableHeight = max(height - 20, 1)

            ZStack {
                ForEach(0..<4, id: \.self) { level in
                    let y = usableHeight - (CGFloat(level) / 3.0) * usableHeight + 10
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: width, y: y))
                    }
                    .stroke(Color.gray.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }

                if samples.count >= 2 {
                    Path { path in
                        for (index, sample) in samples.enumerated() {
                            let x = CGFloat(index) / CGFloat(max(samples.count - 1, 1)) * width
                            let y = usableHeight - (CGFloat(sample.level.rawValue) / 3.0) * usableHeight + 10
                            if index == 0 {
                                path.move(to: CGPoint(x: x, y: y))
                            } else {
                                path.addLine(to: CGPoint(x: x, y: y))
                            }
                        }
                    }
                    .stroke(Color.orange, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                } else if let only = samples.first {
                    let y = usableHeight - (CGFloat(only.level.rawValue) / 3.0) * usableHeight + 10
                    Circle()
                        .fill(only.level.color)
                        .frame(width: 10, height: 10)
                        .position(x: width / 2, y: y)
                }
            }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
