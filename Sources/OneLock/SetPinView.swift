import SwiftUI

final class SetPinModel: ObservableObject {
    enum Step { case enter, confirm }

    @Published private(set) var step = Step.enter
    @Published private(set) var entered = ""
    @Published private(set) var message: String?
    @Published private(set) var shakes: CGFloat = 0

    let isFirstRun: Bool
    var done: () -> Void = {}
    private var first = ""
    private let store: PinStore

    init(isFirstRun: Bool, store: PinStore = .shared) {
        self.isFirstRun = isFirstRun
        self.store = store
    }

    var canContinue: Bool { step == .enter && entered.count >= PinStore.minLength }
    var dotCount: Int {
        step == .confirm ? first.count : max(PinStore.minLength, entered.count)
    }

    func press(_ digit: String) {
        let limit = step == .confirm ? first.count : PinStore.maxLength
        guard entered.count < limit else { return }
        entered.append(digit)
        message = nil
        if step == .confirm, entered.count == first.count {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in self?.check() }
        }
    }

    func delete() {
        guard !entered.isEmpty else { return }
        entered.removeLast()
    }

    func next() {
        guard canContinue else { return }
        first = entered
        entered = ""
        withAnimation(.easeOut(duration: T.mid)) { step = .confirm }
    }

    func back() {
        entered = ""
        first = ""
        withAnimation(.easeOut(duration: T.mid)) { step = .enter }
    }

    private func check() {
        if entered == first {
            store.setPin(first)
            done()
        } else {
            back()
            message = "Those didn't match. Start again."
            withAnimation(.linear(duration: 0.36)) { shakes += 1 }
        }
    }
}

struct SetPinView: View {
    @ObservedObject var model: SetPinModel

    private var title: String {
        switch model.step {
        case .enter: return model.isFirstRun ? "Create a PIN" : "New PIN"
        case .confirm: return "Enter it again"
        }
    }

    private var subtitle: String {
        switch model.step {
        case .enter: return "4 to 8 digits. Locked apps ask for it."
        case .confirm: return "Type the same PIN to confirm"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "lock.fill")
                .font(.system(size: 28, weight: .semibold))
                .frame(width: 64, height: 64)
                .background(Circle().fill(T.keyFill))

            Text(title)
                .font(T.title)
                .padding(.top, T.edge)
            Text(subtitle)
                .font(T.body)
                .foregroundStyle(.secondary)
                .padding(.top, T.xs)

            PinDots(count: model.dotCount, filled: model.entered.count)
                .modifier(Shake(shakes: model.shakes))
                .padding(.top, T.xl)

            Text(model.message ?? " ")
                .font(T.body)
                .foregroundStyle(T.error)
                .frame(height: 20)
                .padding(.top, T.m)

            Keypad(onDigit: model.press, onDelete: model.delete)
                .padding(.top, T.l)

            Group {
                if model.step == .enter {
                    Button("Continue", action: model.next)
                        .buttonStyle(InkButtonStyle())
                        .disabled(!model.canContinue)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Back", action: model.back)
                        .buttonStyle(QuietButtonStyle())
                }
            }
            .frame(width: Keypad.width)
            .frame(height: T.buttonHeight)
            .padding(.top, T.l)
        }
        .padding(.horizontal, T.xl)
        .padding(.top, T.l)
        .padding(.bottom, T.xl)
        .frame(width: 380)
    }
}
