// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// The colours of a style: click to edit, drag to reorder, plus to add.
struct ColorRow: View {
    var title: LocalizedStringResource
    @Binding var colors: [RGB]
    var range: ClosedRange<Int>

    @State private var edited: Int?
    @State private var drag: (index: Int, distance: CGFloat)?

    private static let size: CGFloat = 32
    private static let step: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 13)).foregroundStyle(Theme.textPrimary)
            HStack(spacing: Self.step - Self.size) {
                ForEach(colors.indices, id: \.self) { index in
                    swatch(index)
                }
                if colors.count < range.upperBound {
                    Button(action: add) {
                        Label { Text(.ui("colors.add")) } icon: { Image(systemName: "plus") }
                    }
                    .buttonStyle(.glowIcon)
                    .frame(width: Self.size, height: Self.size)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Theme.textFaint.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .allowsHitTesting(false)
                    }
                    .help(Text(.ui("colors.add")))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(title))
    }

    private func swatch(_ index: Int) -> some View {
        Button { edited = index } label: { Text(.ui("colors.edit \(index + 1)")) }
            .buttonStyle(ColorSwatchStyle(color: colors[index], isOpen: edited == index))
            .frame(width: Self.size, height: Self.size)
            .popover(isPresented: Binding { edited == index } set: { if !$0, edited == index { edited = nil } }, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    ColorEditor(color: Binding { index < colors.count ? colors[index] : .black } set: { new in
                        if index < colors.count { colors[index] = new }
                    })
                    if canRemove {
                        Button { remove(index) } label: { Text(.ui("colors.remove")) }
                            .buttonStyle(.glowQuiet)
                            .padding([.horizontal, .bottom], 14)
                    }
                }
                .background(Theme.panel)
            }
            .contextMenu {
                if index > 0 { Button { move(index, to: index - 1) } label: { Text(.ui("colors.moveLeft")) } }
                if index < colors.count - 1 { Button { move(index, to: index + 1) } label: { Text(.ui("colors.moveRight")) } }
                if canRemove { Button(role: .destructive) { remove(index) } label: { Text(.ui("colors.remove")) } }
            }
            .offset(x: offset(of: index))
            .zIndex(drag?.index == index ? 1 : 0)
            .animation(drag == nil || drag?.index == index ? nil : .easeOut(duration: 0.15), value: dropIndex)
            .highPriorityGesture(colors.count > 1 ? reordering(index) : nil)
            .onDeleteCommand { if canRemove { remove(index) } }
            .help(Text(verbatim: "#" + colors[index].hex))
            .accessibilityLabel(Text(.ui("colors.edit \(index + 1)")))
            .accessibilityValue(Text(verbatim: colors[index].hex))
    }

    private var canRemove: Bool { colors.count > range.lowerBound }

    private func add() {
        colors.append(Palette.next(after: colors))
        edited = colors.count - 1
    }

    private func remove(_ index: Int) {
        edited = nil
        guard canRemove, colors.indices.contains(index) else { return }
        colors.remove(at: index)
    }

    private func move(_ index: Int, to target: Int) {
        guard index != target, colors.indices.contains(index), colors.indices.contains(target) else { return }
        var new = colors
        new.insert(new.remove(at: index), at: target)
        colors = new
    }

    // MARK: Dragging

    private func reordering(_ index: Int) -> some Gesture {
        DragGesture(minimumDistance: 5)
            .onChanged { drag = (index, $0.translation.width) }
            .onEnded { _ in
                let target = dropIndex
                drag = nil
                if let target { move(index, to: target) }
            }
    }

    /// Where the dragged colour would land now.
    private var dropIndex: Int? {
        drag.map { min(max($0.index + Int(($0.distance / Self.step).rounded()), 0), colors.count - 1) }
    }

    private func offset(of index: Int) -> CGFloat {
        guard let drag, let target = dropIndex else { return 0 }
        if index == drag.index {
            return min(max(drag.distance, -CGFloat(index) * Self.step), CGFloat(colors.count - 1 - index) * Self.step)
        }
        if index > drag.index, index <= target { return -Self.step }
        if index < drag.index, index >= target { return Self.step }
        return 0
    }
}

private struct ColorSwatchStyle: ButtonStyle {
    var color: RGB
    var isOpen: Bool

    func makeBody(configuration: Configuration) -> some View {
        PhaseReader(isPressed: configuration.isPressed) { phase in
            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            shape
                .fill(color.color)
                .overlay {
                    shape.strokeBorder(
                        .white.opacity(isOpen ? 0.95 : phase.contains(.hovered) ? 0.6 : 0.18), lineWidth: isOpen || phase.contains(.hovered) ? 2 : 1
                    )
                }
                .contentShape(shape)
                .focusRing(phase.contains(.focused), radius: 8)
        }
    }
}
