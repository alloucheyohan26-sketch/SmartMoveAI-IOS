import SwiftUI

/// Écran d'accueil : choix du mode, Commencer / Arrêter, suivi en direct.
struct HomeView: View {
    @EnvironmentObject var recorder: Recorder
    @State private var selected: Mode? = nil
    @State private var status = "Sélectionne un mode puis appuie sur Commencer"
    @State private var showError = false

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SMHeader {
                    LogoView(size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SmartMove AI").font(.system(size: 28, weight: .bold))
                        Text("L'IA au service de la mobilité intelligente").font(.subheadline).opacity(0.9)
                    }
                }

                Text("Choisis ton mode de déplacement")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.smNavy)
                    .padding(.horizontal, 24)
                    .padding(.top, 24)

                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(Mode.allCases) { m in
                        ModeCard(mode: m, selected: (recorder.mode ?? selected) == m)
                            .opacity(recorder.isRecording ? 0.5 : 1)
                            .onTapGesture {
                                guard !recorder.isRecording else { return }
                                selected = m
                                status = "Mode choisi : \(m.label)"
                            }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)

                if let mode = recorder.mode {
                    SMCard {
                        HStack {
                            Circle().fill(Color.smGreen).frame(width: 10, height: 10)
                            Text("Suivi en cours · \(mode.label)").font(.headline).foregroundColor(.smNavy)
                            Spacer()
                            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                                Text(formatTime(ctx.date.timeIntervalSince(recorder.startDate ?? ctx.date)))
                                    .font(.system(size: 26, weight: .bold).monospacedDigit())
                                    .foregroundColor(.smBlue)
                            }
                        }
                        LiveChart(acc: recorder.liveAcc, gyro: recorder.liveGyro)
                            .frame(height: 140)
                            .padding(.top, 8)
                        Text("Bleu : accéléromètre · Orange : gyroscope (6 dernières secondes)\nTu peux éteindre l'écran et mettre le téléphone dans la poche.")
                            .font(.footnote).foregroundColor(.smMuted)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                }

                Text(status)
                    .font(.subheadline)
                    .foregroundColor(.smMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.top, 16)

                Button(action: toggle) {
                    Text(recorder.isRecording ? "Arrêter l'enregistrement" : "Commencer  →")
                        .font(.system(size: 18, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(recorder.isRecording ? Color.smRed : Color.smBlue)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)

                NavigationLink {
                    SessionsView()
                } label: {
                    Text("Mes sessions et analyses")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .foregroundColor(.smBlueDark)
                        .overlay(Capsule().stroke(Color.smBlue, lineWidth: 1.5))
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
        }
        .background(Color.smBg.ignoresSafeArea())
        .navigationBarHidden(true)
        .alert("Impossible de démarrer l'enregistrement", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Les capteurs ne sont pas disponibles sur cet appareil.")
        }
    }

    private func toggle() {
        if recorder.isRecording {
            recorder.stop()
            status = "Session enregistrée ✓  Retrouve-la dans « Mes sessions »"
        } else {
            guard let m = selected else {
                status = "Choisis d'abord un mode de déplacement"
                return
            }
            if recorder.start(m) {
                status = "Tu peux éteindre l'écran : l'enregistrement continue."
            } else {
                showError = true
            }
        }
    }
}

struct ModeCard: View {
    let mode: Mode
    let selected: Bool
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Color.smTint).frame(width: 68, height: 68)
                Image(systemName: mode.symbol)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundColor(.smBlueDark)
            }
            Text(mode.label)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.smNavy)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 140)
        .padding(.vertical, 6)
        .background(selected ? Color.smTint : Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(selected ? Color.smBlue : Color.smLine, lineWidth: selected ? 2.5 : 1))
        .contentShape(Rectangle())
    }
}
