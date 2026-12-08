import SwiftUI

/// Analyse d'une session : téléphone 3D, trace, position, courbes, moyennes,
/// spectre, spectrogramme et statistiques.
struct SessionDetailView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var data: SessionData? = nil
    @State private var failed = false
    @State private var cur = 0
    @State private var playing = false
    @State private var speedIdx = 2
    @State private var lastTick = Date()
    private let speeds: [Double] = [1, 2, 4, 10]
    private let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            SMHeader {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 22, weight: .semibold))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.flatMap { Mode.from($0.modeTag)?.label } ?? "Session").font(.system(size: 24, weight: .bold))
                    Text(dateText).font(.footnote).opacity(0.9)
                }
                Spacer()
                ShareLink(item: url) {
                    Text("Partager").font(.subheadline.bold())
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Color.white).foregroundColor(.smBlueDark)
                        .clipShape(Capsule())
                }
            }
            ScrollView {
                if let d = data {
                    content(d)
                } else {
                    Text(failed ? "Impossible de lire cette session (fichier vide ou abîmé)." : "Analyse de la session…")
                        .foregroundColor(.smMuted)
                        .padding(.top, 40)
                }
            }
        }
        .background(Color.smBg.ignoresSafeArea())
        .navigationBarHidden(true)
        .onAppear(perform: load)
        .onDisappear { playing = false }
        .onReceive(timer) { now in tick(now) }
    }

    private var dateText: String {
        let d = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "EEEE d MMMM yyyy · HH:mm"
        return f.string(from: d)
    }

    // MARK: contenu

    @ViewBuilder
    private func content(_ d: SessionData) -> some View {
        VStack(spacing: 16) {
          Group {
            // chiffres clés
            HStack(spacing: 8) {
                kpi(formatTime(d.duration), "Durée")
                kpi(formatTime(d.covered), "Données")
                kpi("\(Int(d.hz.rounded())) Hz", "Fréquence")
            }
            if !d.gapIdx.isEmpty {
                Text("⚠ \(d.gapIdx.count) interruption(s) : \(formatTime(d.duration - d.covered)) sans données. Elles sont marquées en pointillés orange et sautées pendant la lecture.")
                    .font(.subheadline)
                    .foregroundColor(Color(hex: 0x9A3412))
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0xFFF7ED))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }

            // 3D + lecture
            SMCard {
                title("Comportement du téléphone")
                Phone3DView(q: (d.quat[cur * 4], d.quat[cur * 4 + 1], d.quat[cur * 4 + 2], d.quat[cur * 4 + 3]))
                    .frame(height: 300)
                HStack(spacing: 10) {
                    Button { playing ? pause() : play(d) } label: {
                        Text(playing ? "❚❚ Pause" : "▶ Lecture").bold()
                            .padding(.horizontal, 16).frame(height: 44)
                            .background(Color.smBlue).foregroundColor(.white).clipShape(Capsule())
                    }
                    Slider(value: Binding(
                        get: { d.t[cur] / max(d.duration, 0.001) },
                        set: { seek(d.indexAtTime($0 * d.duration)) }))
                    Button { speedIdx = (speedIdx + 1) % speeds.count } label: {
                        Text("×\(Int(speeds[speedIdx]))").bold().foregroundColor(.smBlueDark)
                            .frame(width: 44, height: 44).background(Circle().fill(Color.smTint))
                    }
                }
                Text("\(formatTime(d.t[cur])) / \(formatTime(d.duration))")
                    .font(.footnote).foregroundColor(.smMuted)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }

            // trace
            SMCard {
                title("Évolution dans l'espace")
                note("Direction du haut du téléphone vue de dessus. Bleu = début, violet = maintenant.")
                TrailChart(data: d, cursor: cur).frame(height: 260)
            }

            // position
            SMCard {
                title("Position du téléphone")
                Text(d.mainShare >= 0.9 ? "Position stable ✓" : "⚠ Position changeante")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(d.mainShare >= 0.9 ? Color(hex: 0x16A34A) : Color(hex: 0xEA580C))
                note("\(Int(d.mainShare * 100)) % du temps : \(SessionData.posLabels[d.mainPos].lowercased())"
                     + (d.mainShare < 0.9 ? ". Le protocole demande de garder la même position toute la session." : "."))
                PositionBand(data: d, cursor: cur).frame(height: 28).padding(.top, 6)
                HStack(spacing: 10) {
                    ForEach(0..<SessionData.posShort.count, id: \.self) { k in
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3).fill(Color(hex: SessionData.posColors[k])).frame(width: 10, height: 10)
                            Text(SessionData.posShort[k]).font(.caption2).foregroundColor(.smMuted)
                        }
                    }
                }
                LineChart(x: d.tc, series: [ChartSeries(values: d.angleUp, color: .smBlue, width: 1.8),
                                            ChartSeries(values: d.angleScreen, color: Color(hex: 0x16A34A), width: 1.8)],
                          gaps: d.gapIdx, lo: 0, hi: 180, cursor: cur, onSeek: seek)
                    .frame(height: 150)
                note("Bleu : angle entre le haut du téléphone et le ciel (0° = debout). Vert : angle entre l'écran et le ciel (0° = à plat écran vers le haut). Courbes plates = position stable, comme le demande le protocole.")
            }

          }
          Group {
            // courbes
            SMCard {
                title("Accéléromètre (m/s²)")
                note("Rouge x · Vert y · Bleu z · Violet norme")
                LineChart(x: d.tc, series: [ChartSeries(values: d.ax, color: .axisX), ChartSeries(values: d.ay, color: .axisY),
                                            ChartSeries(values: d.az, color: .axisZ), ChartSeries(values: d.accNorm, color: .smViolet, width: 1.8)],
                          gaps: d.gapIdx, cursor: cur, onSeek: seek)
                    .frame(height: 200)
            }
            SMCard {
                title("Gyroscope (rad/s)")
                note("Rouge x · Vert y · Bleu z · Violet norme")
                LineChart(x: d.tc, series: [ChartSeries(values: d.gx, color: .axisX), ChartSeries(values: d.gy, color: .axisY),
                                            ChartSeries(values: d.gz, color: .axisZ), ChartSeries(values: d.gyroNorm, color: .smViolet, width: 1.8)],
                          gaps: d.gapIdx, cursor: cur, onSeek: seek)
                    .frame(height: 200)
            }
            SMCard {
                title("Moyennes glissantes (1 s)")
                note("Bleu : intensité accéléro · Orange : intensité gyro · Violet : moyenne des deux (ramenées entre 0 et 1)")
                LineChart(x: d.tc, series: [ChartSeries(values: d.meanAcc, color: .smBlue), ChartSeries(values: d.meanGyro, color: .smOrange),
                                            ChartSeries(values: d.meanBoth, color: .smViolet, width: 2.4)],
                          gaps: d.gapIdx, lo: -0.02, hi: 1.02, cursor: cur, onSeek: seek)
                    .frame(height: 200)
            }

            // spectre
            SMCard {
                title("Spectre : à quel rythme ça bouge ?")
                if d.specAcc == nil {
                    Text("Rythme : —").font(.system(size: 24, weight: .bold)).foregroundColor(.smBlue)
                    note("Il faut au moins 10 secondes d'enregistrement sans interruption.")
                } else {
                    Text(String(format: "Rythme dominant : %.2f Hz", d.peakHz).replacingOccurrences(of: ".", with: ","))
                        .font(.system(size: 24, weight: .bold)).foregroundColor(.smBlue)
                    note("soit environ \(Int(d.peakHz * 60)) répétitions par minute – \(kind(d.peakHz))")
                }
                SpectrumChart(data: d, current: d.currentSpectrum(at: cur)).frame(height: 200).padding(.top, 6)
                note("Bleu : accéléro (toute la session) · Orange : gyro · Violet pointillé : autour de l'instant affiché.\nRepères : marche ≈ 1,6–2,4 Hz (les pas), vélo ≈ 1–1,6 Hz (le pédalage), trottinette et transports : pas de pic net.")
            }

            // spectrogramme
            SMCard {
                title("Rythme au fil du temps (spectrogramme)")
                note("De gauche à droite : le temps. De bas en haut : le rythme (0 à 10 Hz). Jaune = mouvement très présent, bleu foncé = rien. À la marche, une ligne jaune vers 2 Hz = tes pas.")
                SpectrogramChart(data: d, cursor: cur).frame(height: 200).padding(.top, 6)
            }

            // statistiques
            SMCard {
                title("Statistiques par axe")
                Text(statsText(d)).font(.system(size: 12, design: .monospaced)).foregroundColor(.smNavy)
            }
          }
        }
        .padding(16)
    }

    private func kpi(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 20, weight: .bold)).foregroundColor(.smNavy).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.footnote).foregroundColor(.smMuted)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.smLine, lineWidth: 1))
    }

    private func title(_ s: String) -> some View {
        Text(s).font(.system(size: 17, weight: .bold)).foregroundColor(.smNavy)
    }

    private func note(_ s: String) -> some View {
        Text(s).font(.footnote).foregroundColor(.smMuted).fixedSize(horizontal: false, vertical: true)
    }

    private func kind(_ f: Double) -> String {
        if f >= 1.6 && f <= 2.4 { return "typique des pas de la marche" }
        if f >= 1 && f < 1.6 { return "compatible avec un pédalage ou une marche lente" }
        return "pas un rythme de marche"
    }

    private func statsText(_ d: SessionData) -> String {
        var s = "Signal".padding(toLength: 13, withPad: " ", startingAt: 0) + "     Moy.   É-type      Min      Max\n"
        for r in d.stats() {
            s += r.0.padding(toLength: 13, withPad: " ", startingAt: 0)
            s += String(format: " %8.2f %8.2f %8.2f %8.2f\n", r.1, r.2, r.3, r.4)
        }
        return s.trimmingCharacters(in: .newlines)
    }

    // MARK: lecture

    private func load() {
        guard data == nil else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let d = SessionData.load(url)
            _ = d?.spectrogram   // prépare l'image en arrière-plan
            DispatchQueue.main.async {
                if let d = d { data = d } else { failed = true }
            }
        }
    }

    private func seek(_ i: Int) {
        guard let d = data else { return }
        cur = min(max(0, i), d.n - 1)
    }

    private func play(_ d: SessionData) {
        if cur >= d.n - 1 { cur = 0 }
        lastTick = Date()
        playing = true
    }

    private func pause() { playing = false }

    private func tick(_ now: Date) {
        guard playing, let d = data else { return }
        let dt = now.timeIntervalSince(lastTick)
        lastTick = now
        var s = d.t[cur] + dt * speeds[speedIdx]
        for g in d.gapIdx where s > d.t[g - 1] && s < d.t[g] { s = d.t[g] }
        if s >= d.duration { cur = d.n - 1; playing = false; return }
        cur = d.indexAtTime(s)
    }
}
