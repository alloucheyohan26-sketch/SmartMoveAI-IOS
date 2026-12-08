import SwiftUI

// Couleurs SmartMove AI (les mêmes que l'appli Android)
extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
    static let smBlue = Color(hex: 0x2563EB)
    static let smBlueDark = Color(hex: 0x1D4ED8)
    static let smBlueLight = Color(hex: 0x3B82F6)
    static let smNavy = Color(hex: 0x0B1740)
    static let smBg = Color(hex: 0xF3F6FF)
    static let smMuted = Color(hex: 0x5B6890)
    static let smLine = Color(hex: 0xE2E8F8)
    static let smTint = Color(hex: 0xE8EEFF)
    static let smGreen = Color(hex: 0x22C55E)
    static let smRed = Color(hex: 0xEF4444)
    static let smOrange = Color(hex: 0xF59E0B)
    static let smViolet = Color(hex: 0x7C3AED)
    static let axisX = Color(hex: 0xEF4444)
    static let axisY = Color(hex: 0x16A34A)
    static let axisZ = Color(hex: 0x2563EB)
}

/// Les 4 modes : identifiant écrit dans le CSV (identique à Android), libellé, icône.
enum Mode: String, CaseIterable, Identifiable {
    case marche, velo, trottinette, transport

    var id: String { rawValue }

    var label: String {
        switch self {
        case .marche: return "Marche"
        case .velo: return "Vélo"
        case .trottinette: return "Trottinette"
        case .transport: return "Transports en commun"
        }
    }

    var symbol: String {
        switch self {
        case .marche: return "figure.walk"
        case .velo: return "bicycle"
        case .trottinette: return "scooter"
        case .transport: return "bus.fill"
        }
    }

    static func from(_ tag: String) -> Mode? { Mode(rawValue: tag) }
}

/// Carte blanche arrondie avec un fin contour
struct SMCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 6) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.smLine, lineWidth: 1))
    }
}

/// En-tête bleu dégradé
struct SMHeader<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        HStack(spacing: 14) { content }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [.smBlueDark, .smBlue, .smBlueLight],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .clipShape(UnevenRoundedCorners(radius: 32))
                    .ignoresSafeArea(edges: .top)
            )
            .foregroundColor(.white)
    }
}

/// Rectangle avec seulement les coins du bas arrondis
struct UnevenRoundedCorners: Shape {
    var radius: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: r.maxX - radius, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + radius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - radius), control: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Logo : épingle blanche avec un S bleu
struct LogoView: View {
    var size: CGFloat = 52
    var body: some View {
        ZStack {
            Circle().fill(Color.white)
            Text("S")
                .font(.system(size: size * 0.6, weight: .heavy, design: .rounded))
                .foregroundColor(.smBlueDark)
        }
        .frame(width: size, height: size)
    }
}

func formatTime(_ seconds: Double) -> String {
    let s = max(0, Int(seconds))
    if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) }
    return String(format: "%d:%02d", s / 60, s % 60)
}
