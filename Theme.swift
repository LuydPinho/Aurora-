import SwiftUI
import UIKit

// MARK: - Cores

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }

    fileprivate var rgba: (r: Double, g: Double, b: Double, a: Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b), Double(a))
    }

    /// Mistura linear entre duas cores (equivalente ao `lerp` do Compose).
    func mix(_ other: Color, _ t: Double) -> Color {
        let x = rgba, y = other.rgba
        return Color(.sRGB,
                     red: x.r + (y.r - x.r) * t,
                     green: x.g + (y.g - x.g) * t,
                     blue: x.b + (y.b - x.b) * t,
                     opacity: x.a + (y.a - x.a) * t)
    }

    func withAlpha(_ a: Double) -> Color { let x = rgba; return Color(.sRGB, red: x.r, green: x.g, blue: x.b, opacity: a) }

    var luminance: Double { let x = rgba; return 0.2126 * x.r + 0.7152 * x.g + 0.0722 * x.b }

    static func hsv(_ h: Double) -> Color {
        let hh = ((h.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        return Color(hue: hh / 360, saturation: 0.72, brightness: 1)
    }
}

struct AuroraTheme: Identifiable {
    let name: String
    let a: Color
    let b: Color
    var id: String { name }
}

let THEMES: [AuroraTheme] = [
    AuroraTheme(name: "Aurora", a: Color(hex: 0x14E08A), b: Color(hex: 0x2D9CFF)),
    AuroraTheme(name: "Neon", a: Color(hex: 0xE83FD0), b: Color(hex: 0x7C4DFF)),
    AuroraTheme(name: "Ciano", a: Color(hex: 0x00E5FF), b: Color(hex: 0x2979FF)),
    AuroraTheme(name: "Pôr do sol", a: Color(hex: 0xFF7A3D), b: Color(hex: 0xF65A6E)),
    AuroraTheme(name: "Ouro", a: Color(hex: 0xFFD43B), b: Color(hex: 0xFF8A00)),
    AuroraTheme(name: "Matrix", a: Color(hex: 0x39FF14), b: Color(hex: 0x00BFA5)),
    AuroraTheme(name: "Sakura", a: Color(hex: 0xFF8FB8), b: Color(hex: 0xB388FF)),
    AuroraTheme(name: "Gelo", a: Color(hex: 0x9FD3FF), b: Color(hex: 0x7FF0E0))
]

// MARK: - Motor de temas (porta do applyTheme do Android)

final class ThemeStore: ObservableObject {
    private let d = UserDefaults.standard

    /// 0 = escuro, 1 = claro, 2 = sistema
    @Published var mode: Int { didSet { d.set(mode, forKey: "mode") } }
    /// índice em THEMES; qualquer valor fora da lista = cor personalizada
    @Published var theme: Int { didSet { d.set(theme, forKey: "theme") } }
    @Published var hue: Double { didSet { d.set(hue, forKey: "hue") } }
    @Published var amoled: Bool { didSet { d.set(amoled, forKey: "amoled") } }
    @Published var glass: Bool { didSet { d.set(glass, forKey: "glass") } }
    @Published var anim: Bool { didSet { d.set(anim, forKey: "anim") } }
    @Published var vinyl: Bool { didSet { d.set(vinyl, forKey: "vinyl") } }
    @Published var glow: Double { didSet { d.set(glow, forKey: "glow") } }
    /// 0 = discreto, 1 = normal, 2 = bem arredondado
    @Published var round: Int { didSet { d.set(round, forKey: "round") } }
    /// 0 = lista, 1 = grade
    @Published var layout: Int { didSet { d.set(layout, forKey: "layout") } }
    @Published var systemDark: Bool = true

    init() {
        func has(_ k: String) -> Bool { UserDefaults.standard.object(forKey: k) != nil }
        mode = d.integer(forKey: "mode")
        theme = d.integer(forKey: "theme")
        hue = has("hue") ? d.double(forKey: "hue") : 160
        amoled = d.bool(forKey: "amoled")
        glass = has("glass") ? d.bool(forKey: "glass") : true
        anim = has("anim") ? d.bool(forKey: "anim") : true
        vinyl = d.bool(forKey: "vinyl")
        glow = has("glow") ? d.double(forKey: "glow") : 0.6
        round = has("round") ? d.integer(forKey: "round") : 1
        layout = d.integer(forKey: "layout")
    }

    var dark: Bool { mode == 0 || (mode == 2 && systemDark) }
    var scheme: ColorScheme? { mode == 0 ? .dark : (mode == 1 ? .light : nil) }
    var rs: CGFloat { [0.45, 1, 1.4][min(max(round, 0), 2)] }
    func r(_ v: CGFloat) -> CGFloat { v * rs }

    private var baseA: Color { let c = THEMES.indices.contains(theme) ? THEMES[theme].a : Color.hsv(hue); return dark ? c : c.mix(.black, 0.28) }
    private var baseB: Color { let c = THEMES.indices.contains(theme) ? THEMES[theme].b : Color.hsv(hue + 45); return dark ? c : c.mix(.black, 0.22) }

    var accent: Color { baseA }
    var accent2: Color { baseB }
    var onAccent: Color { baseA.luminance > 0.5 ? Color(hex: 0x06141A) : .white }

    var bg: Color {
        dark ? (amoled ? .black : Color(hex: 0x070A12).mix(baseA, 0.06)) : Color(hex: 0xEFF3FF).mix(baseA, 0.08)
    }
    var chip: Color {
        dark ? Color(hex: 0x121A2B).mix(baseA, 0.10).withAlpha(glass ? 0.74 : 1)
             : Color.white.mix(baseA, 0.10).withAlpha(glass ? 0.86 : 1)
    }
    var chipText: Color { dark ? Color(hex: 0x9AA8BC).mix(baseA, 0.12) : Color(hex: 0x55637D) }
    var cream: Color { dark ? Color(hex: 0x0E1526).mix(baseA, 0.22) : Color(hex: 0xE4EAFF).mix(baseA, 0.25) }
    var ink: Color { dark ? .white : Color(hex: 0x111827) }
    var olive: Color { dark ? Color(hex: 0xB3BCCD) : Color(hex: 0x66728B) }
    var txt: Color { dark ? .white : Color(hex: 0x0B1220) }

    var gradient: LinearGradient { LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing) }
}

// MARK: - Estilos reutilizáveis

struct GlassCard: ViewModifier {
    @EnvironmentObject var th: ThemeStore
    var radius: CGFloat = 30
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: th.r(radius), style: .continuous)
        content.background(
            ZStack {
                if th.glass { shape.fill(.ultraThinMaterial) }
                shape.fill(th.chip)
            }
        )
        .overlay(shape.stroke(th.accent.opacity(th.glass ? 0.12 : 0), lineWidth: 1))
        .clipShape(shape)
    }
}

extension View {
    func glassCard(_ radius: CGFloat = 30) -> some View { modifier(GlassCard(radius: radius)) }
}

/// Fundo com "aurora" animada.
struct AuroraBackground: View {
    @EnvironmentObject var th: ThemeStore
    var body: some View {
        ZStack {
            th.bg
            if th.glow > 0.01 {
                if th.anim {
                    TimelineView(.animation(minimumInterval: 1 / 20)) { ctx in
                        blobs(ctx.date.timeIntervalSinceReferenceDate / 9)
                    }
                } else {
                    blobs(0)
                }
            }
        }
        .ignoresSafeArea()
    }

    private func blobs(_ t: Double) -> some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Circle().fill(th.accent).frame(width: w * 0.9)
                    .position(x: w * (0.25 + 0.15 * sin(t)), y: h * (0.12 + 0.05 * cos(t * 1.3)))
                Circle().fill(th.accent2).frame(width: w * 0.8)
                    .position(x: w * (0.80 + 0.12 * cos(t * 0.8)), y: h * (0.38 + 0.08 * sin(t * 1.1)))
                Circle().fill(th.accent).frame(width: w * 0.7)
                    .position(x: w * (0.30 + 0.10 * sin(t * 0.6 + 2)), y: h * (0.85 + 0.05 * cos(t)))
            }
            .blur(radius: 90)
            .opacity(th.glow * (th.dark ? 0.32 : 0.22))
        }
    }
}
