import SwiftUI

struct CuringTimerView: View {
    @ObservedObject var timerManager = CuringTimerManager.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    
    let presets = [30, 60, 90, 120]
    
    private var isActiveOrPaused: Bool {
        timerManager.isRunning || timerManager.remainingSeconds > 0
    }
    
    var body: some View {
        VStack(spacing: 8) {
            // Compact Circular Timer Gauge (fits 40/41mm Watches without scrolling)
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(isLuminanceReduced ? 0.1 : 0.16), lineWidth: 7)
                    .frame(width: 80, height: 80)
                
                Circle()
                    .trim(from: 0, to: isActiveOrPaused ? timerManager.progress : 1.0)
                    .stroke(
                        Color.accentColor.opacity(isLuminanceReduced ? 0.55 : 1.0),
                        style: StrokeStyle(lineWidth: 7, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(isLuminanceReduced ? nil : .linear(duration: 0.45), value: timerManager.progress)
                    .frame(width: 80, height: 80)
                
                VStack(spacing: 1) {
                    Text(isActiveOrPaused ? timerManager.formattedRemainingTime : "\(timerManager.totalSeconds)s")
                        .font(.title3.weight(.heavy))
                        .monospacedDigit()
                        .opacity(isLuminanceReduced ? 0.8 : 1.0)
                    
                    Text(timerManager.isRunning ? "Lampada UV" : "Pronto")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Timer lampada UV: \(isActiveOrPaused ? timerManager.formattedRemainingTime : "\(timerManager.totalSeconds) secondi")")
            
            // Controls (hidden in Always-On dimmed state to avoid burn-in clutter)
            if !isLuminanceReduced {
                if timerManager.isRunning {
                    HStack(spacing: 10) {
                        Button(action: { timerManager.pause() }) {
                            Image(systemName: "pause.fill")
                                .font(.body)
                        }
                        .tint(.orange)
                        .accessibilityLabel("Metti in pausa")
                        
                        Button(action: { timerManager.stop() }) {
                            Image(systemName: "stop.fill")
                                .font(.body)
                        }
                        .tint(.red)
                        .accessibilityLabel("Ferma timer")
                    }
                } else if timerManager.remainingSeconds > 0 {
                    HStack(spacing: 10) {
                        Button(action: { timerManager.resume() }) {
                            Image(systemName: "play.fill")
                                .font(.body)
                        }
                        .tint(.green)
                        .accessibilityLabel("Riprendi timer")
                        
                        Button(action: { timerManager.stop() }) {
                            Image(systemName: "xmark")
                                .font(.body)
                        }
                        .tint(.gray)
                        .accessibilityLabel("Azzera timer")
                    }
                } else {
                    // Compact 2x2 Preset Grid when idle (fits 40/41mm without scrolling)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                        ForEach(presets, id: \.self) { seconds in
                            Button(action: {
                                timerManager.start(seconds: seconds)
                            }) {
                                Text("\(seconds)s")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                            }
                            .tint(timerManager.totalSeconds == seconds ? Color.accentColor : Color.white.opacity(0.16))
                            .accessibilityLabel("Avvia timer da \(seconds) secondi")
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 6)
        .navigationTitle("Timer UV")
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                timerManager.syncRemainingTime()
            }
        }
    }
}
