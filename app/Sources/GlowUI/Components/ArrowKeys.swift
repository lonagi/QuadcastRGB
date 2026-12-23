// SPDX-License-Identifier: GPL-2.0-only
import SwiftUI

/// Keyboard focus of something that is dragged with the pointer. Clicking gives it the arrow keys too,
/// but the ring appears only once the keyboard is really used.
struct ArrowKeyFocus: Equatable {
    var showsRing = false
    var isPointerDown = false
}

extension View {
    /// `move` gets steps of 0.01, or 0.1 with Shift: x to the right, y up.
    func arrowKeys(
        isFocused: FocusState<Bool>.Binding, state: Binding<ArrowKeyFocus>, isEnabled: Bool = true, move: @escaping (_ x: Double, _ y: Double) -> Void
    ) -> some View {
        focusable(isEnabled)
            .focused(isFocused)
            .focusEffectDisabled()
            .onChange(of: isFocused.wrappedValue) { _, focused in state.wrappedValue.showsRing = focused && !state.wrappedValue.isPointerDown }
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow], phases: [.down, .repeat]) { press in
                state.wrappedValue.showsRing = true
                let step = press.modifiers.contains(.shift) ? 0.1 : 0.01
                switch press.key {
                case .leftArrow: move(-step, 0)
                case .rightArrow: move(step, 0)
                case .upArrow: move(0, step)
                default: move(0, -step)
                }
                return .handled
            }
    }
}
