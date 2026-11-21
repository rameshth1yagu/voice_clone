import SwiftUI

/// Round button that floats over the bottom-right corner of a list.
struct FloatingActionButton: View {
    let systemImage: String
    let accessibilityLabel: String
    var tint: Color = .accentColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(Circle().fill(tint))
                .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
        }
        .accessibilityLabel(accessibilityLabel)
        .padding(24)
    }
}

/// Circle with a person's initials.
struct AvatarView: View {
    let person: Person
    var size: CGFloat = 44

    var body: some View {
        Text(person.initials)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(color))
            .accessibilityHidden(true)
    }

    private var color: Color {
        let palette: [Color] = [.blue, .indigo, .purple, .pink, .orange, .teal, .green, .cyan]
        let hash = person.id.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        return palette[abs(hash) % palette.count]
    }
}

/// Simple bar meter for microphone level.
struct LevelMeter: View {
    let level: Float
    var bars = 24

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<bars, id: \.self) { index in
                let lit = Float(index) / Float(bars) < level
                Capsule()
                    .fill(lit ? Color.accentColor : Color.secondary.opacity(0.25))
                    .frame(width: 6, height: 10 + CGFloat(index % 6) * 5)
            }
        }
        .frame(height: 40)
        .animation(.linear(duration: 0.05), value: level)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Shows an alert whenever `message` is non-nil.
    func errorAlert(_ message: Binding<String?>) -> some View {
        alert("Something went wrong", isPresented: Binding(
            get: { message.wrappedValue != nil },
            set: { if !$0 { message.wrappedValue = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
