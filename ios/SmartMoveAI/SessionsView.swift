import SwiftUI

/// Liste des sessions enregistrées sur l'iPhone.
struct SessionsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var files: [URL] = []
    @State private var infos: [URL: String] = [:]

    var body: some View {
        VStack(spacing: 0) {
            SMHeader {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 22, weight: .semibold))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mes sessions").font(.system(size: 24, weight: .bold))
                    Text(files.isEmpty ? "Aucune session pour l'instant" : "\(files.count) session(s) · touche une session pour l'analyser")
                        .font(.subheadline).opacity(0.9)
                }
            }
            ScrollView {
                LazyVStack(spacing: 12) {
                    if files.isEmpty {
                        Text("Lance un enregistrement depuis l'écran d'accueil : il apparaîtra ici.")
                            .foregroundColor(.smMuted)
                            .padding(.top, 24)
                    }
                    ForEach(files, id: \.self) { url in
                        NavigationLink {
                            SessionDetailView(url: url)
                        } label: {
                            row(url)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
        }
        .background(Color.smBg.ignoresSafeArea())
        .navigationBarHidden(true)
        .onAppear(perform: load)
    }

    private func row(_ url: URL) -> some View {
        let tag = url.lastPathComponent.replacingOccurrences(of: "session_", with: "").components(separatedBy: "_").first ?? ""
        let mode = Mode.from(tag)
        return HStack(spacing: 14) {
            ZStack {
                Circle().fill(Color.smTint).frame(width: 52, height: 52)
                Image(systemName: mode?.symbol ?? "waveform.path")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.smBlueDark)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(mode?.label ?? url.lastPathComponent).font(.headline).foregroundColor(.smNavy)
                Text(infos[url] ?? "…").font(.footnote).foregroundColor(.smMuted)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundColor(.smBlue)
        }
        .padding(14)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.smLine, lineWidth: 1))
    }

    private func load() {
        let dir = Recorder.sessionsDir
        let list = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]))?
            .filter { $0.pathExtension == "csv" } ?? []
        func date(_ u: URL) -> Date {
            (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        files = list.sorted { date($0) > date($1) }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "fr_FR")
        fmt.dateFormat = "EEE d MMM · HH:mm"
        let current = files
        DispatchQueue.global(qos: .userInitiated).async {
            var out: [URL: String] = [:]
            for u in current {
                let d = fmt.string(from: date(u))
                if let info = SessionData.quickInfo(u) { out[u] = "\(d) · \(formatTime(info.1))" } else { out[u] = d }
            }
            DispatchQueue.main.async { infos = out }
        }
    }
}
