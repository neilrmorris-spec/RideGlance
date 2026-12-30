import SwiftUI

/// Pure black background: on an OLED iPhone, black pixels are switched off.
struct RideView: View {
    @ObservedObject var speed: SpeedMeter
    @ObservedObject var heart: HeartMonitor
    @AppStorage("showTenths") private var showTenths = false
    @State private var confirmForget = false

    var body: some View {
        GeometryReader { geo in
            let layout = geo.size.height > geo.size.width
                ? AnyLayout(VStackLayout(spacing: 0))
                : AnyLayout(HStackLayout(spacing: 0))
            layout {
                Readout(value: speedText, unit: "MPH", note: speed.note, color: .white)
                    .onTapGesture { showTenths.toggle() }
                Readout(value: heart.bpm.map { String($0) } ?? "--",
                        unit: "BPM", note: heart.note, color: .red)
                    .onLongPressGesture { confirmForget = true }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden()
        .confirmationDialog("Pair a different heart rate strap?",
                            isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget this strap and search") { heart.forgetStrap() }
        }
    }

    private var speedText: String {
        guard let tenths = speed.tenthsMPH else { return "--" }
        let mph = Double(tenths) / 10
        return showTenths ? String(format: "%.1f", mph) : String(Int(mph.rounded()))
    }
}

private struct Readout: View {
    let value: String
    let unit: String
    let note: String?
    let color: Color

    var body: some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 190, weight: .bold, design: .rounded).monospacedDigit())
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
