import SwiftUI

struct PinDots: View {
    let count: Int
    let filled: Int

    var body: some View {
        HStack(spacing: T.edge) {
            ForEach(0..<count, id: \.self) { i in
                Circle()
                    .fill(i < filled ? Color.primary : Color.clear)
                    .overlay(Circle().strokeBorder(i < filled ? Color.primary : T.dotRing, lineWidth: 1.5))
                    .frame(width: T.dot, height: T.dot)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: T.fast), value: filled)
        .animation(.easeOut(duration: T.mid), value: count)
        .accessibilityElement()
        .accessibilityLabel("\(filled) of \(count) digits entered")
    }
}

/// Horizontal shake for a wrong PIN. Animate `shakes` up by one.
struct Shake: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(shakes * .pi * 4), y: 0))
    }
}

struct KeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .frame(width: T.key, height: T.key)
            .background(Circle().fill(configuration.isPressed ? T.keyFillPressed : T.keyFill))
            .contentShape(Circle())
            .animation(.easeOut(duration: T.fast), value: configuration.isPressed)
    }
}

struct Keypad: View {
    var onDigit: (String) -> Void
    var onDelete: () -> Void

    private let rows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

    var body: some View {
        VStack(spacing: T.keyGapV) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: T.keyGapH) {
                    ForEach(row, id: \.self) { digit in key(digit) }
                }
            }
            HStack(spacing: T.keyGapH) {
                Color.clear.frame(width: T.key, height: T.key)
                key("0")
                Button(action: onDelete) {
                    Image(systemName: "delete.left")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(.secondary)
                        .frame(width: T.key, height: T.key)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete")
            }
        }
    }

    static var width: CGFloat { T.key * 3 + T.keyGapH * 2 }

    private func key(_ digit: String) -> some View {
        Button { onDigit(digit) } label: {
            Text(digit).font(T.keyFont)
        }
        .buttonStyle(KeyStyle())
    }
}

/// The one filled button on a screen: ink on the window background.
struct InkButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(T.label)
            .foregroundStyle(Color(nsColor: .windowBackgroundColor))
            .padding(.horizontal, T.edge)
            .frame(minHeight: T.buttonHeight)
            .background(RoundedRectangle(cornerRadius: T.radius).fill(Color.primary))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.3)
            .animation(.easeOut(duration: T.fast), value: configuration.isPressed)
            .animation(.easeOut(duration: T.fast), value: isEnabled)
    }
}

struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(T.body)
            .foregroundStyle(.secondary)
            .frame(minHeight: T.buttonHeight)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
