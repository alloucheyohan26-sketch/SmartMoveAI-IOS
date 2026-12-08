import SwiftUI

// MARK: - Courbes au fil du temps

struct ChartSeries {
    let values: [Float]
    let color: Color
    var width: CGFloat = 1.2
}

/// Graphique de courbes. Axe horizontal = temps de données (trous retirés).
/// Toucher le graphique déplace l'instant affiché.
struct LineChart: View {
    let x: [Float]
    let series: [ChartSeries]
    let gaps: [Int]
    let lo: Float
    let hi: Float
    let cursor: Int
    var onSeek: (Int) -> Void = { _ in }

    init(x: [Float], series: [ChartSeries], gaps: [Int], lo: Float? = nil, hi: Float? = nil,
         cursor: Int, onSeek: @escaping (Int) -> Void = { _ in }) {
        self.x = x; self.series = series; self.gaps = gaps; self.cursor = cursor; self.onSeek = onSeek
        var a = Float.greatestFiniteMagnitude, b = -Float.greatestFiniteMagnitude
        for s in series { for i in stride(from: 0, to: s.values.count, by: 3) { a = min(a, s.values[i]); b = max(b, s.values[i]) } }
        let pad = max((b - a) * 0.05, 0.01)
        self.lo = lo ?? (a - pad)
        self.hi = hi ?? (b + pad)
    }

    private let left: CGFloat = 38

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                guard let last = x.last, last > 0 else { return }
                let top: CGFloat = 6, bottom = size.height - 18
                let pw = size.width - left - 4, ph = bottom - top
                func X(_ v: Float) -> CGFloat { left + CGFloat(v / last) * pw }
                func Y(_ v: Float) -> CGFloat { top + CGFloat((hi - v) / (hi - lo)) * ph }

                for k in 0...4 {
                    let v = lo + (hi - lo) * Float(k) / 4
                    var p = Path(); p.move(to: CGPoint(x: left, y: Y(v))); p.addLine(to: CGPoint(x: size.width, y: Y(v)))
                    ctx.stroke(p, with: .color(.smLine), lineWidth: 1)
                    let label = hi - lo < 5 ? String(format: "%.1f", v) : String(Int(v))
                    ctx.draw(Text(label).font(.system(size: 10)).foregroundColor(.smMuted), at: CGPoint(x: 2, y: Y(v)), anchor: .leading)
                }
                for k in 0...4 {
                    let s = last * Float(k) / 4
                    ctx.draw(Text(formatTime(Double(s))).font(.system(size: 10)).foregroundColor(.smMuted),
                             at: CGPoint(x: min(X(s), size.width - 16), y: size.height - 7), anchor: .center)
                }
                for g in gaps {
                    var p = Path(); p.move(to: CGPoint(x: X(x[g]), y: top)); p.addLine(to: CGPoint(x: X(x[g]), y: bottom))
                    ctx.stroke(p, with: .color(.smOrange), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                let step = max(1, x.count / max(1, Int(pw * 1.5)))
                for s in series {
                    var p = Path()
                    var i = 0
                    while i < x.count {
                        let pt = CGPoint(x: X(x[i]), y: Y(min(hi, max(lo, s.values[i]))))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                        i += step
                    }
                    ctx.stroke(p, with: .color(s.color), style: StrokeStyle(lineWidth: s.width, lineJoin: .round))
                }
                let cx = X(x[min(cursor, x.count - 1)])
                var c = Path(); c.move(to: CGPoint(x: cx, y: top)); c.addLine(to: CGPoint(x: cx, y: bottom))
                ctx.stroke(c, with: .color(.smNavy), lineWidth: 1.5)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                guard let last = x.last, last > 0 else { return }
                let pw = geo.size.width - left - 4
                let v = Float((g.location.x - left) / pw) * last
                var a = 0, b = x.count - 1
                while a < b { let m = (a + b) / 2; if x[m] < v { a = m + 1 } else { b = m } }
                onSeek(a)
            })
        }
    }
}

// MARK: - Courbes en direct

struct LiveChart: View {
    let acc: [Float]
    let gyro: [Float]
    var body: some View {
        Canvas { ctx, size in
            func draw(_ v: [Float], _ color: Color, _ minScale: Float) {
                let m = max(minScale, v.max() ?? 0)
                var p = Path()
                for (k, val) in v.enumerated() {
                    let pt = CGPoint(x: CGFloat(k) / CGFloat(max(1, v.count - 1)) * size.width,
                                     y: 4 + (size.height - 8) * CGFloat(1 - val / m))
                    if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                ctx.stroke(p, with: .color(color), lineWidth: 2)
            }
            draw(acc, .smBlue, 12)
            draw(gyro, .smOrange, 6)
        }
        .background(Color.smBg)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Spectre de fréquences

struct SpectrumChart: View {
    let data: SessionData
    let current: [Double]?

    var body: some View {
        Canvas { ctx, size in
            guard let sa = data.specAcc else {
                ctx.draw(Text("Pas assez de données continues (10 s minimum).").font(.caption).foregroundColor(.smMuted),
                         at: CGPoint(x: size.width / 2, y: size.height / 2))
                return
            }
            let fmax = min(10, data.hz / 2)
            let df = data.hz / Double(SessionData.NF)
            let kmax = min(sa.count - 1, Int(fmax / df))
            let left: CGFloat = 34, top: CGFloat = 8, bottom = size.height - 18
            let pw = size.width - left - 4, ph = bottom - top
            func X(_ f: Double) -> CGFloat { left + CGFloat(f / fmax) * pw }
            func Y(_ v: Double) -> CGFloat { top + CGFloat(1 - v) * ph }

            for k in 0...4 {
                var p = Path(); p.move(to: CGPoint(x: left, y: Y(Double(k) / 4))); p.addLine(to: CGPoint(x: size.width, y: Y(Double(k) / 4)))
                ctx.stroke(p, with: .color(.smLine), lineWidth: 1)
            }
            var f = 0
            while Double(f) <= fmax {
                ctx.draw(Text("\(f) Hz").font(.system(size: 10)).foregroundColor(.smMuted),
                         at: CGPoint(x: min(X(Double(f)), size.width - 16), y: size.height - 7))
                f += 2
            }
            ctx.draw(Text("fort").font(.system(size: 10)).foregroundColor(.smMuted), at: CGPoint(x: 2, y: top + 6), anchor: .leading)
            ctx.draw(Text("faible").font(.system(size: 10)).foregroundColor(.smMuted), at: CGPoint(x: 2, y: bottom - 4), anchor: .leading)

            func curve(_ p: [Double], _ color: Color, _ w: CGFloat, fill: Bool, dashed: Bool) {
                guard kmax >= 2 else { return }
                var m = 1e-12
                for k in 1...kmax { m = max(m, p[k]) }
                var path = Path()
                path.move(to: CGPoint(x: X(df), y: Y(p[1] / m)))
                for k in 2...kmax { path.addLine(to: CGPoint(x: X(Double(k) * df), y: Y(p[k] / m))) }
                ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: w, lineJoin: .round, dash: dashed ? [5, 4] : []))
                if fill {
                    path.addLine(to: CGPoint(x: X(Double(kmax) * df), y: bottom))
                    path.addLine(to: CGPoint(x: X(df), y: bottom))
                    path.closeSubpath()
                    ctx.fill(path, with: .color(color.opacity(0.12)))
                }
            }
            if let g = data.specGyro { curve(g, .smOrange, 1.3, fill: false, dashed: false) }
            curve(sa, .smBlue, 2, fill: true, dashed: false)
            if let c = current { curve(c, .smViolet, 1.5, fill: false, dashed: true) }

            if data.peakHz > 0 {
                let x = X(data.peakHz)
                var p = Path(); p.move(to: CGPoint(x: x, y: top)); p.addLine(to: CGPoint(x: x, y: bottom))
                ctx.stroke(p, with: .color(.smBlue), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                ctx.draw(Text(String(format: "%.2f Hz", data.peakHz)).font(.system(size: 11, weight: .bold)).foregroundColor(.smBlue),
                         at: CGPoint(x: min(x + 4, size.width - 50), y: top + 8), anchor: .leading)
            }
        }
    }
}

// MARK: - Spectrogramme

struct SpectrogramChart: View {
    let data: SessionData
    let cursor: Int

    var body: some View {
        Canvas { ctx, size in
            guard let sg = data.spectrogram else {
                ctx.draw(Text("Pas assez de données continues.").font(.caption).foregroundColor(.smMuted),
                         at: CGPoint(x: size.width / 2, y: size.height / 2))
                return
            }
            let left: CGFloat = 34, bottom = size.height - 18
            let rect = CGRect(x: left, y: 0, width: size.width - left, height: bottom)
            ctx.draw(Image(decorative: sg.image, scale: 1).interpolation(.none).resizable(), in: rect)
            ctx.draw(Text("0 Hz").font(.system(size: 10)).foregroundColor(.smMuted), at: CGPoint(x: 2, y: bottom - 6), anchor: .leading)
            ctx.draw(Text("\(Int(sg.fmax)) Hz").font(.system(size: 10)).foregroundColor(.smMuted), at: CGPoint(x: 2, y: 8), anchor: .leading)
            for k in 0...4 {
                let s = data.durC * Float(k) / 4
                ctx.draw(Text(formatTime(Double(s))).font(.system(size: 10)).foregroundColor(.smMuted),
                         at: CGPoint(x: min(left + rect.width * CGFloat(k) / 4, size.width - 16), y: size.height - 7))
            }
            let x = left + rect.width * CGFloat(data.tc[min(cursor, data.n - 1)] / data.durC)
            var p = Path(); p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: bottom))
            ctx.stroke(p, with: .color(.white), lineWidth: 2)
        }
    }
}

// MARK: - Bande de position

struct PositionBand: View {
    let data: SessionData
    let cursor: Int
    var body: some View {
        Canvas { ctx, size in
            var px: CGFloat = 0
            while px < size.width {
                let i = data.indexAtDataTime(Float(px / size.width) * data.durC)
                ctx.fill(Path(CGRect(x: px, y: 0, width: 3, height: size.height)),
                         with: .color(Color(hex: SessionData.posColors[data.posCat[i]])))
                px += 3
            }
            let x = size.width * CGFloat(data.tc[min(cursor, data.n - 1)] / data.durC)
            var p = Path(); p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
            ctx.stroke(p, with: .color(.smNavy), lineWidth: 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Trace dans l'espace

struct TrailChart: View {
    let data: SessionData
    let cursor: Int
    var body: some View {
        Canvas { ctx, size in
            let c = min(size.width, size.height) / 2
            let r = c * 0.92
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)), with: .color(.smBg))
            for f in [1.0, 0.66, 0.33] {
                let rr = r * f
                ctx.stroke(Path(ellipseIn: CGRect(x: center.x - rr, y: center.y - rr, width: 2 * rr, height: 2 * rr)),
                           with: .color(.smLine), lineWidth: 1)
            }
            let step = max(1, data.n / 2500)
            var i = step
            while i <= cursor && i < data.n {
                let a = data.upVector(i - step), b = data.upVector(i)
                var p = Path()
                p.move(to: CGPoint(x: center.x + CGFloat(a.0) * r, y: center.y - CGFloat(a.1) * r))
                p.addLine(to: CGPoint(x: center.x + CGFloat(b.0) * r, y: center.y - CGFloat(b.1) * r))
                let f = Double(i) / Double(data.n)
                ctx.stroke(p, with: .color(Color(hue: (220 + f * 50) / 360, saturation: 0.75, brightness: 0.92)
                                            .opacity(b.2 >= 0 ? 1 : 0.5)),
                           lineWidth: b.2 >= 0 ? 2.5 : 1.2)
                i += step
            }
            let u = data.upVector(min(cursor, data.n - 1))
            let pt = CGPoint(x: center.x + CGFloat(u.0) * r, y: center.y - CGFloat(u.1) * r)
            ctx.fill(Path(ellipseIn: CGRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12)), with: .color(.smViolet))
        }
    }
}
