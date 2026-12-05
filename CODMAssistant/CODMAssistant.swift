import SwiftUI
import Network
import Combine

@main
struct CODMAssistantApp: App {
    var body: some Scene {
        WindowGroup { MainView() }
    }
}

struct MainView: View {
    var body: some View {
        TabView {
            DashboardView()
                .tabItem { Label("Сеть", systemImage: "wifi") }
            AimTrainerView()
                .tabItem { Label("Тренировка", systemImage: "scope") }
            SensitivityView()
                .tabItem { Label("Чувствительность", systemImage: "slider.horizontal.3") }
            GuideView()
                .tabItem { Label("Профиль", systemImage: "person.crop.circle") }
        }
        .tint(.green)
    }
}

@MainActor
final class NetworkStatus: ObservableObject {
    @Published var connection = "Проверка…"
    @Published var interface = "—"
    @Published var latency: Double?
    @Published var isTesting = false

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "codm.network.monitor")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                self?.connection = path.status == .satisfied ? "Подключено" : "Нет соединения"
                if path.usesInterfaceType(.wifi)
 { self?.interface = "Wi-Fi" }
                else if path.usesInterfaceType(.cellular)
 { self?.interface = "Сотовая сеть" }
                else { self?.interface = "Неизвестно" }
            }
        }
        monitor.start(queue: queue)
    }

    func testLatency() async {
        isTesting = true
        defer { isTesting = false }

        guard let url = URL(string: "https://www.cloudflare.com/cdn-cgi/trace") else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let start = Date()
        do {
            _ = try await URLSession.shared.data(for: request)
            latency = Date().timeIntervalSince(start) * 1000
        } catch {
            latency = nil
        }
    }

    deinit { monitor.cancel() }
}

struct DashboardView: View {
    @StateObject private var network = NetworkStatus()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("CODM ASSISTANT")
                            .font(.caption.weight(.bold))
                            .tracking(2)
                            .foregroundStyle(.green)
                        Text("Контроль соединения")
                            .font(.largeTitle.bold())
                        Text("Проверяй стабильность сети перед матчем Battle Royale.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 12) {
                        MetricCard(title: "Соединение", value: network.connection, icon: "wifi")
                        MetricCard(title: "Тип сети", value: network.interface, icon: "antenna.radiowaves.left.and.right")
                    }

                    MetricCard(
                        title: "HTTP-задержка до Cloudflare",
                        value: network.latency.map { String(format: "%.0f мс", $0) } ?? "Нет замера",
                        icon: "speedometer"
                    )

                    Button {
                        Task { await network.testLatency() }
                    } label: {
                        HStack {
                            if network.isTesting { ProgressView().tint(.black) }
                            Text(network.isTesting ? "Измеряем…" : "Проверить соединение")
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.green)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .font(.headline)
                    }
                    .disabled(network.isTesting)

                    Text("Это время HTTP-ответа от Cloudflare, а не ping игрового сервера CODM. Для сравнения делай несколько замеров в одинаковых условиях.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding()
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

struct MetricCard: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.green)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .minimumScaleFactor(0.75)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 105, alignment: .leading)
        .padding()
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct AimTrainerView: View {
    @State private var active = false
    @State private var startTime: Date?
    @State private var lastTime: Double?
    @State private var bestTime: Double?
    @State private var message = "Нажми «Старт», затем быстро нажми на появившуюся мишень."
    @State private var target = CGPoint(x: 0.5, y: 0.5)
    @State private var roundID = UUID()

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Text("Тренировка реакции")
                    .font(.largeTitle.bold())
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                HStack {
                    score("Последняя", lastTime)
                    score("Лучшая", bestTime)
                }

                GeometryReader { geo in
                    ZStack {
                        RoundedRectangle(cornerRadius: 20)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))

                        if active && startTime != nil {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 54, height: 54)
                                .overlay(Circle().stroke(.white, lineWidth: 3))
                                .position(x: target.x * geo.size.width, y: target.y * geo.size.height)
                                .onTapGesture { hit() }
                        } else if !active {
                            Text("ПОЛЕ ТРЕНИРОВКИ")
                                .font(.caption.bold())
                                .tracking(2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(height: 340)

                Button("Старт") { startRound() }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(active ? Color.gray : Color.green)
                    .foregroundStyle(.black)
                    .font(.headline)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .disabled(active)

                Text("Это отдельная тренировка касаний, она не взаимодействует с CODM.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .background(Color(uiColor: .systemGroupedBackground))
        }
    }

    func score(_ title: String, _ value: Double?) -> some View {
        VStack {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value.map { String(format: "%.0f мс", $0) } ?? "—")
                .font(.title3.bold())
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    func startRound() {
        active = true
        startTime = nil
        message = "Приготовься…"
        let currentID = UUID()
        roundID = currentID
        let delay = Double.random(in: 1.0...3.0)

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard active, roundID == currentID else { return }
            target = CGPoint(x: Double.random(in: 0.15...0.85), y: Double.random(in: 0.15...0.85))
            startTime = Date()
            message = "ЖМИ!"
        }
    }

    func hit() {
        guard let startTime else { return }
        let result = Date().timeIntervalSince(startTime) * 1000
        lastTime = result
        bestTime = min(bestTime ?? result, result)
        active = false
        self.startTime = nil
        message = String(format: "Результат: %.0f мс. Повтори попытку!", result)
    }
}

struct SensitivityView: View {
    @AppStorage("cameraSensitivity") private var camera = 75.0
    @AppStorage("adsSensitivity") private var ads = 65.0
    @AppStorage("gyroSensitivity") private var gyro = 120.0

    var body: some View {
        NavigationStack {
            Form {
                Section("Твои значения") {
                    sensitivityRow("Камера", value: $camera, range: 1...300)
                    sensitivityRow("ADS", value: $ads, range: 1...300)
                    sensitivityRow("Гироскоп", value: $gyro, range: 1...300)
                }

                Section {
                    Button("Сбросить примерные значения") {
                        camera = 75
                        ads = 65
                        gyro = 120
                    }
                }

                Section("Как подбирать") {
                    Text("Меняй только один параметр за раз. Проведи 3–5 тренировочных боёв, затем решай, оставить ли изменение. Эти значения сохраняются в помощнике и автоматически не применяются к игре.")
                }
            }
            .navigationTitle("Sensitivity Lab")
        }
    }

    func sensitivityRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value.wrappedValue))")
                    .monospacedDigit()
                    .foregroundStyle(.green)
            }
            Slider(value: value, in: range, step: 1)
                .tint(.green)
        }
        .padding(.vertical, 4)
    }
}

struct GuideView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Игровой профиль") {
                    LabeledContent("Игра", value: "Call of Duty: Mobile")
                    LabeledContent("Режим", value: "Battle Royale")
                    LabeledContent("Камера", value: "TPP")
                    LabeledContent("Цель", value: "Низкая задержка + стабильность")
                }

                Section("Перед матчем") {
                    Label("Подключись к стабильному Wi-Fi", systemImage: "wifi")
                    Label("Закрой тяжёлые фоновые загрузки", systemImage: "arrow.down.circle")
                    Label("Проверь соединение несколько раз", systemImage: "speedometer")
                    Label("Не меняй VPN-сервер посреди матча", systemImage: "lock.shield")
                }

                Section("DNS для ручного теста") {
                    Text("216.146.35.35")
                        .font(.system(.body, design: .monospaced))
                    Text("216.146.36.35")
                        .font(.system(.body, design: .monospaced))
                    Text("Это DNS-адреса для отдельной ручной настройки сети. Приложение не меняет DNS iPhone автоматически.")
                }

                Section("Ограничения iOS") {
                    Text("Приложение не читает память CODM, не меняет игровые файлы и не получает внутренний FPS, ping или статистику регистрации урона. Оно не гарантирует улучшение попаданий.")
                }
            }
            .navigationTitle("Профиль")
        }
    }
}
