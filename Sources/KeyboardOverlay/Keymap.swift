import SwiftUI

// Miryoku (QMK), default options: Colemak-DH base, default nav, default clipboard.
// Source: miryoku_qmk/users/manna-harbour_miryoku/miryoku_babel/miryoku_layer_alternatives.h
//
// Key order (36 keys), as in the Miryoku layout macros without the U_NP positions:
//   0-9    top row        (left 0-4, right 5-9)
//   10-19  home row
//   20-29  bottom row
//   30-35  thumbs         (left 30-32, right 33-35)

enum LayerID: Int, CaseIterable {
    // Order and numbers must match MIRYOKU_LAYER_LIST in the firmware.
    case base = 0, extra, tap, button, nav, mouse, media, num, sym, fun

    var name: String {
        switch self {
        case .base: return "Base"
        case .extra: return "Extra"
        case .tap: return "Tap"
        case .button: return "Button"
        case .nav: return "Nav"
        case .mouse: return "Mouse"
        case .media: return "Media"
        case .num: return "Num"
        case .sym: return "Sym"
        case .fun: return "Fun"
        }
    }

    var color: Color {
        switch self {
        case .base, .extra, .tap: return Color(red: 0.62, green: 0.65, blue: 0.72)
        case .button: return Color(red: 0.85, green: 0.62, blue: 0.40)
        case .nav: return Color(red: 0.30, green: 0.78, blue: 0.85)
        case .mouse: return Color(red: 0.95, green: 0.80, blue: 0.30)
        case .media: return Color(red: 0.90, green: 0.45, blue: 0.80)
        case .num: return Color(red: 0.40, green: 0.58, blue: 0.98)
        case .sym: return Color(red: 0.45, green: 0.85, blue: 0.50)
        case .fun: return Color(red: 0.98, green: 0.45, blue: 0.42)
        }
    }

    /// Base-like layers are not "held"; the overlay can hide while one of them is active.
    var isBaseLike: Bool { self == .base || self == .extra || self == .tap }

    /// Index of the key that is held to reach this layer from Base.
    var heldKeyIndex: Int? {
        switch self {
        case .media: return 30
        case .nav: return 31
        case .mouse: return 32
        case .sym: return 33
        case .num: return 34
        case .fun: return 35
        case .button: return 20
        default: return nil
        }
    }
}

enum KeyRole {
    case normal          // regular key
    case modifier        // ⌘ ⌥ ⌃ ⇧ AltGr on a layer
    case layerSwitch     // double tap: set default layer / boot
    case none            // not used on this layer
}

struct KeyDef {
    var tap: String
    var hold: String? = nil
    var holdLayer: LayerID? = nil   // hold activates this layer
    var role: KeyRole = .normal
}

// MARK: - Helpers

private func k(_ tap: String) -> KeyDef { KeyDef(tap: tap) }
private func hm(_ tap: String, _ mod: String) -> KeyDef { KeyDef(tap: tap, hold: mod) }
private func lt(_ tap: String, _ layer: LayerID) -> KeyDef { KeyDef(tap: tap, hold: layer.name, holdLayer: layer) }
private func mod(_ m: String) -> KeyDef { KeyDef(tap: m, role: .modifier) }
private func td(_ layer: LayerID) -> KeyDef { KeyDef(tap: "→\(layer.name)", hold: "2× tippen", role: .layerSwitch) }
private let boot = KeyDef(tap: "Boot", hold: "2× tippen", role: .layerSwitch)
private let na = KeyDef(tap: "", role: .none)

private let cmd = "⌘", opt = "⌥", ctl = "⌃", sft = "⇧", algr = "AltGr"

// Shared rows
private let layerSelectLeft: [KeyDef] = [boot, td(.tap), td(.extra), td(.base), na]
private let layerSelectRight: [KeyDef] = [na, td(.base), td(.extra), td(.tap), boot]
private let modsLeft: [KeyDef] = [mod(cmd), mod(opt), mod(ctl), mod(sft), na]
private let modsRight: [KeyDef] = [na, mod(sft), mod(ctl), mod(opt), mod(cmd)]
private let clipboard: [KeyDef] = [k("Redo"), k("Paste"), k("Copy"), k("Cut"), k("Undo")]

private func alphaBase(_ top: [String], _ home: [String], _ bottom: [String]) -> [KeyDef] {
    let homeMods = [cmd, opt, ctl, sft, nil, nil, sft, ctl, opt, cmd]
    var keys: [KeyDef] = top.map(k)
    keys += home.enumerated().map { i, t in homeMods[i].map { hm(t, $0) } ?? k(t) }
    keys += bottom.enumerated().map { i, t in
        switch i {
        case 0, 9: return lt(t, .button)
        case 1, 8: return hm(t, algr)
        default: return k(t)
        }
    }
    keys += [lt("Esc", .media), lt("Space", .nav), lt("Tab", .mouse),
             lt("Enter", .sym), lt("Bksp", .num), lt("Del", .fun)]
    return keys
}

// MARK: - Layers

private func rows(_ parts: [KeyDef]...) -> [KeyDef] { parts.flatMap { $0 } }

private let baseLayer: [KeyDef] = alphaBase(
    ["Q", "W", "F", "P", "B", "J", "L", "U", "Y", "'"],
    ["A", "R", "S", "T", "G", "M", "N", "E", "I", "O"],
    ["Z", "X", "C", "D", "V", "K", "H", ",", ".", "/"])

private let extraLayer: [KeyDef] = alphaBase(
    ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
    ["A", "S", "D", "F", "G", "H", "J", "K", "L", "'"],
    ["Z", "X", "C", "V", "B", "N", "M", ",", ".", "/"])

private let tapLabels: [String] = [
    "Q", "W", "F", "P", "B", "J", "L", "U", "Y", "'",
    "A", "R", "S", "T", "G", "M", "N", "E", "I", "O",
    "Z", "X", "C", "D", "V", "K", "H", ",", ".", "/",
    "Esc", "Space", "Tab", "Enter", "Bksp", "Del"]
private let tapLayer: [KeyDef] = tapLabels.map(k)

private let clipboardLeft: [KeyDef] = [k("Undo"), k("Cut"), k("Copy"), k("Paste"), k("Redo")]
private let buttonMods: [KeyDef] = [mod(cmd), mod(opt), mod(ctl), mod(sft), na, na, mod(sft), mod(ctl), mod(opt), mod(cmd)]
private let buttonThumbs: [KeyDef] = [k("Mitte"), k("Links"), k("Rechts"), k("Rechts"), k("Links"), k("Mitte")]
private let buttonLayer: [KeyDef] = rows(clipboardLeft, clipboard, buttonMods, clipboardLeft, clipboard, buttonThumbs)

private let navHome: [KeyDef] = [k("Caps Word"), k("←"), k("↓"), k("↑"), k("→")]
private let navBottom: [KeyDef] = [na, mod(algr), td(.num), td(.nav), na, k("Ins"), k("Home"), k("PgDn"), k("PgUp"), k("End")]
private let navThumbs: [KeyDef] = [na, na, na, k("Enter"), k("Bksp"), k("Del")]
private let navLayer: [KeyDef] = rows(layerSelectLeft, clipboard, modsLeft, navHome, navBottom, navThumbs)

private let mouseHome: [KeyDef] = [na, k("Maus ←"), k("Maus ↓"), k("Maus ↑"), k("Maus →")]
private let mouseBottom: [KeyDef] = [na, mod(algr), td(.sym), td(.mouse), na, na, k("Rad ←"), k("Rad ↓"), k("Rad ↑"), k("Rad →")]
private let mouseThumbs: [KeyDef] = [na, na, na, k("R-Klick"), k("L-Klick"), k("M-Klick")]
private let mouseLayer: [KeyDef] = rows(layerSelectLeft, clipboard, modsLeft, mouseHome, mouseBottom, mouseThumbs)

private let mediaTop: [KeyDef] = [k("RGB an/aus"), k("RGB Modus"), k("Farbe +"), k("Sätt. +"), k("Hell +")]
private let mediaHome: [KeyDef] = [na, k("⏮"), k("Leiser"), k("Lauter"), k("⏭")]
private let mediaBottom: [KeyDef] = [na, mod(algr), td(.fun), td(.media), na, k("Output Auto"), na, na, na, na]
private let mediaThumbs: [KeyDef] = [na, na, na, k("⏹"), k("⏯"), k("Stumm")]
private let mediaLayer: [KeyDef] = rows(layerSelectLeft, mediaTop, modsLeft, mediaHome, mediaBottom, mediaThumbs)

private let numTop: [KeyDef] = [k("["), k("7"), k("8"), k("9"), k("]")]
private let numHome: [KeyDef] = [k(";"), k("4"), k("5"), k("6"), k("=")]
private let numBottom: [KeyDef] = [k("`"), k("1"), k("2"), k("3"), k("\\"), na, td(.num), td(.nav), mod(algr), na]
private let numThumbs: [KeyDef] = [k("."), k("0"), k("-"), na, na, na]
private let numLayer: [KeyDef] = rows(numTop, layerSelectRight, numHome, modsRight, numBottom, numThumbs)

private let symTop: [KeyDef] = [k("{"), k("&"), k("*"), k("("), k("}")]
private let symHome: [KeyDef] = [k(":"), k("$"), k("%"), k("^"), k("+")]
private let symBottom: [KeyDef] = [k("~"), k("!"), k("@"), k("#"), k("|"), na, td(.sym), td(.mouse), mod(algr), na]
private let symThumbs: [KeyDef] = [k("("), k(")"), k("_"), na, na, na]
private let symLayer: [KeyDef] = rows(symTop, layerSelectRight, symHome, modsRight, symBottom, symThumbs)

private let funTop: [KeyDef] = [k("F12"), k("F7"), k("F8"), k("F9"), k("PrtSc")]
private let funHome: [KeyDef] = [k("F11"), k("F4"), k("F5"), k("F6"), k("ScrLk")]
private let funBottom: [KeyDef] = [k("F10"), k("F1"), k("F2"), k("F3"), k("Pause"), na, td(.fun), td(.media), mod(algr), na]
private let funThumbs: [KeyDef] = [k("Menü"), k("Space"), k("Tab"), na, na, na]
private let funLayer: [KeyDef] = rows(funTop, layerSelectRight, funHome, modsRight, funBottom, funThumbs)

let keymap: [LayerID: [KeyDef]] = [
    .base: baseLayer, .extra: extraLayer, .tap: tapLayer, .button: buttonLayer,
    .nav: navLayer, .mouse: mouseLayer, .media: mediaLayer,
    .num: numLayer, .sym: symLayer, .fun: funLayer,
]
