import SwiftUI

/// Animated audio level bars used in the nudge panel and onboarding mic test.
struct WaveformView: View {
    let levels: [Float]

    /// Number of bars to display
    var barCount: Int = 20

    /// Maximum height of a bar
    var maxHeight: CGFloat = 24

    /// Minimum height of a bar (idle state)
    var minHeight: CGFloat = 2

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<barCount, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(.primary.opacity(0.6))
                    .frame(width: 3, height: barHeight(for: index))
                    .animation(.spring(response: 0.15, dampingFraction: 0.6), value: levels)
            }
        }
    }

    private func barHeight(for index: Int) -> CGFloat {
        guard !levels.isEmpty else { return minHeight }

        // Map bar index to nearest audio level sample
        let levelIndex = Int(Float(index) / Float(barCount) * Float(levels.count))
        let clampedIndex = min(levelIndex, levels.count - 1)
        let level = CGFloat(levels[clampedIndex])

        // Clamp level to [0, 1] and map to bar height
        let normalized = min(max(level, 0), 1)
        return minHeight + normalized * (maxHeight - minHeight)
    }
}
