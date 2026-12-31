import SwiftUI

/// Pure black background: on an OLED iPhone, black pixels are switched off.
struct RideView: View {
    @ObservedObject var speed: SpeedMeter
    @ObservedObject var heart: HeartMonitor
    @AppStorage("showTenths") private var showTenths = false
    @State private var confirmForget = false

    var body: some View {
        VStack(spacing: 0) {
            TopStrip()
            readouts
        }
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden()
        .confirmationDialog("Pair a different heart rate strap?",
                            isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget this strap and search") { heart.forgetStrap() }
        }
    }

    private var readouts: some View {
        GeometryReader { geo in
            // Speed gets two thirds of the screen, heart rate one third.
            let tall = geo.size.height > geo.size.width
            let layout = tall
                ? AnyLayout(VStackLayout(spacing: 0))
                : AnyLayout(HStackLayout(spacing: 0))
            layout {
                Readout(value: speedText, unit: "MPH", note: speed.note, color: .white, size: 250)
                    .frame(width: tall ? geo.size.width : geo.size.width * 0.64,
                           height: tall ? geo.size.height * 0.66 : geo.size.height)
                    .onTapGesture { showTenths.toggle() }
                Readout(value: heart.bpm.map { String($0) } ?? "--",
                        unit: "BPM", note: heart.note, color: .red, size: 110)
                    .frame(width: tall ? geo.size.width : geo.size.width * 0.36,
                           height: tall ? geo.size.height * 0.34 : geo.size.height)
                    .onLongPressGesture { confirmForget = true }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var speedText: String {
        guard let tenths = speed.tenthsMPH else { return "--" }
        let mph = Double(tenths) / 10
        return showTenths ? String(format: "%.1f", mph) : String(Int(mph.rounded()))
    }
}

/// Time of day on the left, stopwatch on the right.
/// Tap the stopwatch to start or pause. The reset button only shows while paused.
private struct TopStrip: View {
    // Saved as plain numbers, so the stopwatch keeps time while the app is closed.
    @AppStorage("stopwatchBanked") private var banked = 0.0   // seconds from earlier stretches
    @AppStorage("stopwatchStarted") private var started = 0.0 // 0 means not running

    private var running: Bool { started > 0 }

    var body: some View {
        HStack(spacing: 4) {
            TimelineView(.everyMinute) { context in
                Text(context.date, style: .time)
            }
            Spacer(minLength: 8)
            if !running && banked > 0 {
                Button { banked = 0 } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(width: 48, height: 52)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Reset stopwatch")
            }
            Button(action: toggle) {
                HStack(spacing: 8) {
                    Image(systemName: running ? "pause.fill" : "play.fill")
                        .font(.system(size: 18))
                    stopwatch
                }
                .frame(minWidth: 110, minHeight: 52, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(running ? "Pause stopwatch" : "Start stopwatch")
        }
        .font(.system(size: 28, weight: .medium, design: .rounded).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .buttonStyle(.plain)
        .foregroundColor(Color(white: 0.75))
        .padding(.horizontal, 20)
        .frame(height: 52)
    }

    @ViewBuilder private var stopwatch: some View {
        if running {
            // Redraws once a second, only while running.
            TimelineView(.periodic(from: Date(timeIntervalSince1970: started - banked), by: 1)) { context in
                Text(Self.format(banked + context.date.timeIntervalSince1970 - started))
            }
        } else {
            Text(Self.format(banked))
        }
    }

    private func toggle() {
        let now = Date().timeIntervalSince1970
        if running {
            banked += max(0, now - started)
            started = 0
        } else {
            started = now
        }
    }

    private static func format(_ seconds: Double) -> String {
        let total = Int(max(0, seconds) + 0.05)
        let (h, m, s) = (total / 3600, total / 60 % 60, total % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

private struct Readout: View {
    let value: String
    let unit: String
    let note: String?
    let color: Color
    let size: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: size, weight: .medium, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .foregroundColor(color)
            Text(note ?? unit)
                .font(.system(size: 22, weight: .semibold))
                .multilineTextAlignment(.center)
                .foregroundColor(.gray)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
