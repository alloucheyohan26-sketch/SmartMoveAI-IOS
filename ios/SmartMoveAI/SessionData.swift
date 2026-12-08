import Foundation
import CoreGraphics

/// Une session lue depuis son CSV, avec tout ce qu'il faut pour l'afficher
/// (même calcul que l'appli Android et le visualiseur sur ordinateur).
final class SessionData {
    static let G: Float = 9.81
    static let NF = 512

    static let posLabels = ["Debout (haut du téléphone en haut)", "Tête en bas",
                            "À plat, écran vers le ciel", "À plat, écran vers le sol", "Sur le côté"]
    static let posShort = ["Debout", "Tête en bas", "À plat ↑", "À plat ↓", "Sur le côté"]
    static let posColors: [UInt32] = [0x2563EB, 0x7C3AED, 0x16A34A, 0xF59E0B, 0xEF4444]

    let url: URL
    let modeTag: String
    let n: Int
    let t: [Double]          // temps réel (s)
    let tc: [Float]          // temps "données" (s), trous retirés
    let ax: [Float], ay: [Float], az: [Float]
    let gx: [Float], gy: [Float], gz: [Float]
    let accNorm: [Float], gyroNorm: [Float]
    let meanAcc: [Float], meanGyro: [Float], meanBoth: [Float]
    let quat: [Float]        // w,x,y,z par mesure
    let gapIdx: [Int]
    let duration: Double
    let covered: Double
    let gyroCount: Int
    let hz: Double

    // position
    let posCat: [Int]
    let angleUp: [Float]
    let angleScreen: [Float]
    let mainPos: Int
    let mainShare: Double

    // spectres
    let specAcc: [Double]?
    let specGyro: [Double]?
    let peakHz: Double

    var durC: Float { max(tc[n - 1], 0.001) }

    // MARK: - Lecture

    static func load(_ url: URL) -> SessionData? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        var aT: [Int64] = [], aX: [Float] = [], aY: [Float] = [], aZ: [Float] = []
        var wT: [Int64] = [], wX: [Float] = [], wY: [Float] = [], wZ: [Float] = []
        var mode = ""
        var first = true
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            if first { first = false; continue }
            let p = line.split(separator: ",", omittingEmptySubsequences: false)
            if p.count < 6 { continue }
            guard let ts = Int64(p[2]),
                  let x = Float(p[3].trimmingCharacters(in: .whitespacesAndNewlines)),
                  let y = Float(p[4].trimmingCharacters(in: .whitespacesAndNewlines)),
                  let z = Float(p[5].trimmingCharacters(in: .whitespacesAndNewlines)) else { continue }
            mode = String(p[0])
            if p[1] == "gyroscope" { wT.append(ts); wX.append(x); wY.append(y); wZ.append(z) }
            else { aT.append(ts); aX.append(x); aY.append(y); aZ.append(z) }
        }
        if aT.count < 10 { return nil }
        return SessionData(url: url, mode: mode, aT: aT, aX: aX, aY: aY, aZ: aZ, wT: wT, wX: wX, wY: wY, wZ: wZ)
    }

    /// Mode et durée lus rapidement (pour la liste)
    static func quickInfo(_ url: URL) -> (String, Double)? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        let head = h.readData(ofLength: 300)
        let size = (try? h.seekToEnd()) ?? 0
        let start = size > 400 ? size - 400 : 0
        try? h.seek(toOffset: start)
        let tail = h.readDataToEndOfFile()
        guard let hs = String(data: head, encoding: .utf8), let ts = String(data: tail, encoding: .utf8) else { return nil }
        let hl = hs.split(separator: "\n")
        let tl = ts.split(separator: "\n")
        guard hl.count >= 2, let lastLine = tl.last else { return nil }
        let a = hl[1].split(separator: ","), b = lastLine.split(separator: ",")
        guard a.count >= 3, b.count >= 3, let t0 = Int64(a[2]), let t1 = Int64(b[2]) else { return nil }
        return (String(a[0]), Double(t1 - t0) / 1e9)
    }

    private init(url: URL, mode: String, aT: [Int64], aX: [Float], aY: [Float], aZ: [Float],
                 wT: [Int64], wX: [Float], wY: [Float], wZ: [Float]) {
        self.url = url
        self.modeTag = mode
        let n = aT.count
        self.n = n
        let t0 = aT[0]
        var t = [Double](repeating: 0, count: n)
        var gx = [Float](repeating: 0, count: n), gy = gx, gz = gx
        var j = 0
        for i in 0..<n {
            t[i] = Double(aT[i] - t0) / 1e9
            while j + 1 < wT.count && wT[j + 1] <= aT[i] { j += 1 }
            if !wT.isEmpty { gx[i] = wX[j]; gy[i] = wY[j]; gz[i] = wZ[j] }
        }
        self.t = t
        self.ax = aX; self.ay = aY; self.az = aZ
        self.gx = gx; self.gy = gy; self.gz = gz
        self.gyroCount = wT.count

        // trous et temps "données"
        var gaps: [Int] = []
        var tc = [Float](repeating: 0, count: n)
        var covered = 0.0
        for i in 1..<n {
            let d = t[i] - t[i - 1]
            if d > 1 { gaps.append(i); tc[i] = tc[i - 1] + 0.02 }
            else { covered += d; tc[i] = tc[i - 1] + Float(d) }
        }
        self.gapIdx = gaps
        self.tc = tc
        self.covered = covered
        self.duration = t[n - 1]

        // normes + moyennes glissantes 1 s
        var an = [Float](repeating: 0, count: n), wn = an, ia = an
        for i in 0..<n {
            an[i] = (aX[i] * aX[i] + aY[i] * aY[i] + aZ[i] * aZ[i]).squareRoot()
            wn[i] = (gx[i] * gx[i] + gy[i] * gy[i] + gz[i] * gz[i]).squareRoot()
            ia[i] = abs(an[i] - SessionData.G)
        }
        self.accNorm = an
        self.gyroNorm = wn
        func roll(_ v: [Float]) -> [Float] {
            var o = [Float](repeating: 0, count: n)
            var s = 0.0
            var k = 0
            for i in 0..<n {
                s += Double(v[i])
                while t[i] - t[k] > 1 { s -= Double(v[k]); k += 1 }
                o[i] = Float(s / Double(i - k + 1))
            }
            return o
        }
        let ma = roll(ia), mw = roll(wn)
        let maxA = max(ma.max() ?? 1, 1e-6), maxW = max(mw.max() ?? 1, 1e-6)
        let mA = ma.map { $0 / maxA }, mW = mw.map { $0 / maxW }
        self.meanAcc = mA
        self.meanGyro = mW
        self.meanBoth = zip(mA, mW).map { ($0 + $1) / 2 }

        // orientation : filtre de Mahony
        var q = [Float](repeating: 0, count: n * 4)
        var q0: Float = 1, q1: Float = 0, q2: Float = 0, q3: Float = 0
        do {
            let m = max(an[0], 1e-3)
            let vx = aX[0] / m, vy = aY[0] / m, vz = aZ[0] / m
            let ux = vy, uy = -vx
            let s = (ux * ux + uy * uy).squareRoot()
            if s > 1e-6 {
                let ang = atan2(s, vz) / 2
                q0 = cos(ang); q1 = ux / s * sin(ang); q2 = uy / s * sin(ang)
            }
        }
        for i in 0..<n {
            var dt: Float = i > 0 ? Float(t[i] - t[i - 1]) : 0
            if dt > 0.2 { dt = 0.02 }
            var wx = gx[i], wy = gy[i], wz = gz[i]
            let am = an[i]
            if am > 1 {
                let x = aX[i] / am, y = aY[i] / am, z = aZ[i] / am
                let vx = 2 * (q1 * q3 - q0 * q2)
                let vy = 2 * (q0 * q1 + q2 * q3)
                let vz = q0 * q0 - q1 * q1 - q2 * q2 + q3 * q3
                let k: Float = abs(am - SessionData.G) < 3 ? 2 : 0.3
                wx += k * (y * vz - z * vy); wy += k * (z * vx - x * vz); wz += k * (x * vy - y * vx)
            }
            let h = 0.5 * dt
            let a0 = q0 - h * (q1 * wx + q2 * wy + q3 * wz)
            let a1 = q1 + h * (q0 * wx + q2 * wz - q3 * wy)
            let a2 = q2 + h * (q0 * wy - q1 * wz + q3 * wx)
            let a3 = q3 + h * (q0 * wz + q1 * wy - q2 * wx)
            let m = (a0 * a0 + a1 * a1 + a2 * a2 + a3 * a3).squareRoot()
            q0 = a0 / m; q1 = a1 / m; q2 = a2 / m; q3 = a3 / m
            q[i * 4] = q0; q[i * 4 + 1] = q1; q[i * 4 + 2] = q2; q[i * 4 + 3] = q3
        }
        self.quat = q

        // fréquence d'échantillonnage
        var dts: [Double] = []
        let step = max(1, n / 2000)
        var ii = 1
        while ii < n { dts.append(t[ii] - t[ii - 1]); ii += step }
        dts.sort()
        let med = dts.isEmpty ? 0.02 : dts[dts.count / 2]
        let hz = med > 0 ? 1 / med : 50
        self.hz = hz

        // position (gravité lissée)
        let sx = roll(aX), sy = roll(aY), sz = roll(aZ)
        var cat = [Int](repeating: 0, count: n)
        var aUp = [Float](repeating: 0, count: n), aSc = aUp
        var count = [Int](repeating: 0, count: 5)
        for i in 0..<n {
            let m = max((sx[i] * sx[i] + sy[i] * sy[i] + sz[i] * sz[i]).squareRoot(), 1e-3)
            let x = sx[i] / m, y = sy[i] / m, z = sz[i] / m
            aUp[i] = acos(min(1, max(-1, y))) * 180 / .pi
            aSc[i] = acos(min(1, max(-1, z))) * 180 / .pi
            let c: Int
            if abs(y) >= abs(x) && abs(y) >= abs(z) { c = y > 0 ? 0 : 1 }
            else if abs(z) >= abs(x) { c = z > 0 ? 2 : 3 }
            else { c = 4 }
            cat[i] = c
            count[c] += 1
        }
        var best = 0
        for c in 0..<5 where count[c] > count[best] { best = c }
        self.posCat = cat
        self.angleUp = aUp
        self.angleScreen = aSc
        self.mainPos = best
        self.mainShare = Double(count[best]) / Double(n)

        // spectres moyens (Welch)
        func contiguous(_ a: Int, _ size: Int) -> Bool {
            a >= 0 && a + size <= n && t[a + size - 1] - t[a] < Double(size) / hz * 1.5
        }
        func welch(_ v: [Float]) -> [Double]? {
            let nf = SessionData.NF
            var acc = [Double](repeating: 0, count: nf / 2)
            var c = 0
            var a = 0
            while a + nf <= n {
                if contiguous(a, nf) {
                    let p = SessionData.power(v, a, nf)
                    for k in 0..<acc.count { acc[k] += p[k] }
                    c += 1
                }
                a += nf / 2
            }
            return c == 0 ? nil : acc.map { $0 / Double(c) }
        }
        let sA = welch(an)
        self.specAcc = sA
        self.specGyro = welch(wn)
        var peak = 0.0
        if let sp = sA {
            let df = hz / Double(SessionData.NF)
            let k0 = Int((0.5 / df).rounded(.up))
            let k1 = min(sp.count - 1, Int(5 / df))
            var bv = -1.0
            if k0 <= k1 {
                for k in k0...k1 where sp[k] > bv { bv = sp[k]; peak = Double(k) * df }
            }
        }
        self.peakHz = peak
    }

    // MARK: - Outils

    func indexAtTime(_ s: Double) -> Int {
        var a = 0, b = n - 1
        while a < b { let m = (a + b) / 2; if t[m] < s { a = m + 1 } else { b = m } }
        return a
    }

    func indexAtDataTime(_ v: Float) -> Int {
        var a = 0, b = n - 1
        while a < b { let m = (a + b) / 2; if tc[m] < v { a = m + 1 } else { b = m } }
        return a
    }

    func contiguous(_ a: Int, _ size: Int = SessionData.NF) -> Bool {
        a >= 0 && a + size <= n && t[a + size - 1] - t[a] < Double(size) / hz * 1.5
    }

    /// Spectre autour de l'instant i (null si interruption)
    func currentSpectrum(at i: Int) -> [Double]? {
        let nf = SessionData.NF
        guard n >= nf else { return nil }
        let a = min(max(0, i - nf / 2), n - nf)
        return contiguous(a) ? SessionData.power(accNorm, a, nf) : nil
    }

    /// Statistiques : libellé, moyenne, écart-type, min, max
    func stats() -> [(String, Double, Double, Double, Double)] {
        func st(_ l: String, _ v: [Float]) -> (String, Double, Double, Double, Double) {
            var s = 0.0, s2 = 0.0, lo = Double.greatestFiniteMagnitude, hi = -Double.greatestFiniteMagnitude
            for f in v { let x = Double(f); s += x; s2 += x * x; lo = min(lo, x); hi = max(hi, x) }
            let m = s / Double(v.count)
            return (l, m, max(0, s2 / Double(v.count) - m * m).squareRoot(), lo, hi)
        }
        return [st("Accéléro x", ax), st("Accéléro y", ay), st("Accéléro z", az), st("Accéléro |a|", accNorm),
                st("Gyro x", gx), st("Gyro y", gy), st("Gyro z", gz), st("Gyro |ω|", gyroNorm)]
    }

    /// Direction du haut du téléphone dans le monde (pour la trace)
    func upVector(_ i: Int) -> (Float, Float, Float) {
        let q0 = quat[i * 4], q1 = quat[i * 4 + 1], q2 = quat[i * 4 + 2], q3 = quat[i * 4 + 3]
        return (2 * (q1 * q2 - q0 * q3), q0 * q0 - q1 * q1 + q2 * q2 - q3 * q3, 2 * (q2 * q3 + q0 * q1))
    }

    // MARK: - Spectrogramme (image)

    lazy var spectrogram: (image: CGImage, fmax: Double)? = {
        let size = 256, hop = 64
        guard self.n >= size else { return nil }
        let df = self.hz / Double(size)
        let kmax = min(size / 2 - 1, Int(10 / df))
        var cols: [[Float]] = []
        var a = 0
        while a + size <= self.n {
            if self.contiguous(a, size) {
                let p = SessionData.power(self.accNorm, a, size)
                cols.append((0..<kmax).map { Float(log(1e-9 + p[$0 + 1])) })
            }
            a += hop
        }
        guard !cols.isEmpty else { return nil }
        let mx = cols.flatMap { $0 }.max() ?? 0
        let lo = mx - 9
        let w = cols.count, h = kmax
        var px = [UInt8](repeating: 255, count: w * h * 4)
        let stops: [(Double, Double, Double)] = [(11, 23, 64), (37, 99, 235), (34, 211, 238), (253, 224, 71)]
        for c in 0..<w {
            for r in 0..<h {
                let v = Double(min(1, max(0, (cols[c][r] - lo) / 9))) * 3
                let i = min(Int(v), 2), f = v - Double(i)
                let s0 = stops[i], s1 = stops[i + 1]
                let o = ((h - 1 - r) * w + c) * 4
                px[o] = UInt8(s0.0 + (s1.0 - s0.0) * f)
                px[o + 1] = UInt8(s0.1 + (s1.1 - s0.1) * f)
                px[o + 2] = UInt8(s0.2 + (s1.2 - s0.2) * f)
                px[o + 3] = 255
            }
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(px) as CFData),
              let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                                space: cs, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return nil }
        return (img, Double(kmax) * df)
    }()

    // MARK: - FFT

    static func power(_ v: [Float], _ start: Int, _ size: Int) -> [Double] {
        var re = [Double](repeating: 0, count: size), im = re
        var m = 0.0
        for k in 0..<size { m += Double(v[start + k]) }
        m /= Double(size)
        for k in 0..<size {
            re[k] = (Double(v[start + k]) - m) * (0.5 - 0.5 * cos(2 * Double.pi * Double(k) / Double(size - 1)))
        }
        fft(&re, &im)
        return (0..<size / 2).map { re[$0] * re[$0] + im[$0] * im[$0] }
    }

    static func fft(_ re: inout [Double], _ im: inout [Double]) {
        let n = re.count
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 { j ^= bit; bit >>= 1 }
            j ^= bit
            if i < j { re.swapAt(i, j); im.swapAt(i, j) }
        }
        var len = 2
        while len <= n {
            let ang = -2 * Double.pi / Double(len)
            let wr = cos(ang), wi = sin(ang)
            var i = 0
            while i < n {
                var cr = 1.0, ci = 0.0
                for k in 0..<(len / 2) {
                    let a = i + k, b = a + len / 2
                    let xr = re[b] * cr - im[b] * ci
                    let xi = re[b] * ci + im[b] * cr
                    re[b] = re[a] - xr; im[b] = im[a] - xi
                    re[a] += xr; im[a] += xi
                    let ncr = cr * wr - ci * wi
                    ci = cr * wi + ci * wr
                    cr = ncr
                }
                i += len
            }
            len <<= 1
        }
    }
}
