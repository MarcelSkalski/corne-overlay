import SwiftUI

final class OverlayModel: ObservableObject {
    @Published var keyboardLayer: LayerID = .base     // reported by the keyboard
    @Published var defaultLayer: LayerID = .base
    @Published var previewLayer: LayerID? = nil       // manual override from the menu
    @Published var connected = false
    @Published var scale: CGFloat = 1.0
    @Published var hovering = false                   // mouse over the overlay: show resize grip

    var shownLayer: LayerID { previewLayer ?? keyboardLayer }
}

struct OverlayView: View {
    @ObservedObject var model: OverlayModel

    private var unit: CGFloat { 52 * model.scale }
    private var gap: CGFloat { 5 * model.scale }

    var body: some View {
        let layer = model.shownLayer
        let keys = keymap[layer] ?? []
        VStack(spacing: 8 * model.scale) {
            header(layer)
            HStack(alignment: .top, spacing: unit * 1.1) {
                half(keys, layer: layer, offset: 0, thumbs: [30, 31, 32], thumbsLeading: true)
                half(keys, layer: layer, offset: 5, thumbs: [33, 34, 35], thumbsLeading: false)
            }
        }
        .padding(12 * model.scale)
        .background(
            RoundedRectangle(cornerRadius: 14 * model.scale)
                .fill(Color.black.opacity(0.78))
                .overlay(RoundedRectangle(cornerRadius: 14 * model.scale)
                    .stroke(layer.color.opacity(0.7), lineWidth: 1.5))
        )
        .overlay(alignment: .bottomTrailing) {
            if model.hovering {
                // Matches InteractionView.gripSize (24 pt) in the bottom-right corner.
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.15)))
                    .padding(1)
            }
        }
        .fixedSize()
        .animation(.easeOut(duration: 0.08), value: layer)
    }

    private func header(_ layer: LayerID) -> some View {
        HStack(spacing: 8) {
            Text(layer.name.uppercased())
                .font(.system(size: 13 * model.scale, weight: .heavy, design: .rounded))
                .foregroundColor(.black)
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(Capsule().fill(layer.color))
            if let held = layer.heldKeyIndex, let key = keymap[.base]?[held] {
                Text("gehalten: \(key.tap)")
                    .font(.system(size: 11 * model.scale, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
            }
            if model.previewLayer != nil {
                Text("Vorschau")
                    .font(.system(size: 11 * model.scale, weight: .medium))
                    .foregroundColor(.orange)
            }
            Spacer()
            Circle()
                .fill(model.connected ? Color.green : Color.red)
                .frame(width: 7 * model.scale, height: 7 * model.scale)
            Text(model.connected ? "Corne" : "nicht verbunden")
                .font(.system(size: 10 * model.scale))
                .foregroundColor(.white.opacity(0.6))
        }
    }

    /// Five columns, three rows, plus three thumb keys.
    private func half(_ keys: [KeyDef], layer: LayerID, offset: Int, thumbs: [Int], thumbsLeading: Bool) -> some View {
        VStack(spacing: gap) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<5, id: \.self) { col in
                        let index = row * 10 + offset + col
                        keyView(keys, index: index, layer: layer)
                    }
                }
            }
            HStack(spacing: gap) {
                if thumbsLeading { Spacer().frame(width: 2 * (unit + gap) - gap) }
                ForEach(thumbs, id: \.self) { index in
                    keyView(keys, index: index, layer: layer)
                }
                if !thumbsLeading { Spacer().frame(width: 2 * (unit + gap) - gap) }
            }
            .padding(.top, gap)
        }
    }

    @ViewBuilder
    private func keyView(_ keys: [KeyDef], index: Int, layer: LayerID) -> some View {
        let key = index < keys.count ? keys[index] : KeyDef(tap: "", role: .none)
        let isHeld = layer.heldKeyIndex == index
        KeyCap(key: key, layerColor: layer.color, isHeld: isHeld, unit: unit, scale: model.scale)
    }
}

struct KeyCap: View {
    let key: KeyDef
    let layerColor: Color
    let isHeld: Bool
    let unit: CGFloat
    let scale: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7 * scale)
                .fill(fill)
            RoundedRectangle(cornerRadius: 7 * scale)
                .stroke(isHeld ? Color.white : borderColor, lineWidth: isHeld ? 2 : 1)
            VStack(spacing: 1) {
                Text(isHeld ? "●" : key.tap)
                    .font(.system(size: tapFontSize, weight: .semibold, design: .rounded))
                    .foregroundColor(tapColor)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
                if let hold = isHeld ? "gehalten" : key.hold {
                    Text(hold)
                        .font(.system(size: 9 * scale, weight: .bold))
                        .foregroundColor(holdColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            .padding(3 * scale)
        }
        .frame(width: unit, height: unit)
    }

    private var tapFontSize: CGFloat {
        let base: CGFloat = key.tap.count <= 2 ? 19 : (key.tap.count <= 5 ? 13 : 10)
        return base * scale
    }

    private var fill: Color {
        if isHeld { return layerColor.opacity(0.55) }
        switch key.role {
        case .none: return Color.white.opacity(0.03)
        case .modifier: return Color.white.opacity(0.10)
        case .layerSwitch: return Color.white.opacity(0.06)
        case .normal: return layerColor.opacity(0.22)
        }
    }

    private var borderColor: Color {
        key.role == .none ? Color.white.opacity(0.06) : layerColor.opacity(0.45)
    }

    private var tapColor: Color {
        if isHeld { return .white }
        switch key.role {
        case .none: return .clear
        case .modifier: return .white.opacity(0.75)
        case .layerSwitch: return .white.opacity(0.45)
        case .normal: return .white
        }
    }

    private var holdColor: Color {
        if isHeld { return .white }
        if let layer = key.holdLayer { return layer.color }
        if key.role == .layerSwitch { return .white.opacity(0.35) }
        return .white.opacity(0.55)
    }
}
