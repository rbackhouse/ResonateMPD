//
//  Settings.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/24/25.
//

import SwiftUI

struct Settings: View {
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @Binding var isShowingSheet: Bool
    @StateObject private var settingsModel = SettingsModel()
    @State var isShowingAlbumArtSheet = false
    @State var isShowingOutputsSheet = false

    var body: some View {
        headerView
        NavigationView {
            Form {
                Group {
                    Section(header: Text("MPD Configuration"), content: {
                        Toggle(isOn: Binding(
                            get: { settingsModel.settings.randomMode },
                            set: { newValue in withAnimation {
                                let client = SettingsCommandHandler(connectionPool: connectionPool)
                                client.setRandom(value: newValue)
                                settingsModel.settings.randomMode = newValue
                            }}
                        )) {
                            Text("Random")
                        }
                        Toggle(isOn: Binding(
                            get: {settingsModel.settings.repeatMode},
                            set: { newValue in withAnimation {
                                let client = SettingsCommandHandler(connectionPool: connectionPool)
                                client.setRepeat(value: newValue)
                                settingsModel.settings.repeatMode = newValue
                            }}
                        )) {
                            Text("Repeat")
                        }
                        Picker("Single", selection:Binding(
                            get: { settingsModel.settings.singleMode },
                            set: { newValue in withAnimation {
                                let client = SettingsCommandHandler(connectionPool: connectionPool)
                                client.setSingle(value: newValue)
                                settingsModel.settings.singleMode = newValue
                            }}
                        )) {
                            Text("Off").tag(SingleMode.off)
                            Text("On").tag(SingleMode.on)
                            Text("Oneshot").tag(SingleMode.oneshot)
                        }
                        Picker("Consume", selection: Binding(
                            get: { settingsModel.settings.consumeMode },
                            set: { newValue in withAnimation {
                                let client = SettingsCommandHandler(connectionPool: connectionPool)
                                client.setConsume(value: newValue)
                                settingsModel.settings.consumeMode = newValue
                            }}
                        )) {
                            Text("Off").tag(ConsumeMode.off)
                            Text("On").tag(ConsumeMode.on)
                            Text("Oneshot").tag(ConsumeMode.oneshot)
                        }
                        Picker("Replay Gain", selection: Binding(
                            get: { settingsModel.settings.replayGainMode },
                            set: { newValue in withAnimation {
                                let client = SettingsCommandHandler(connectionPool: connectionPool)
                                client.setReplayGain(value: newValue)
                                settingsModel.settings.replayGainMode = newValue
                            }}
                        )) {
                            Text("Off").tag(ReplayGain.off)
                            Text("Track").tag(ReplayGain.track)
                            Text("Album").tag(ReplayGain.album)
                            Text("Auto").tag(ReplayGain.auto)
                        }
                        Stepper(
                            value: Binding(
                                get: { settingsModel.settings.crossfade },
                                set: { newValue in withAnimation {
                                    let client = SettingsCommandHandler(connectionPool: connectionPool)
                                    client.setCrossFade(value: newValue)
                                    settingsModel.settings.crossfade = newValue
                                }}
                            ),
                            in: 1...20,
                            step: 1
                        ) {
                            Text("Cross Fade: \(settingsModel.settings.crossfade)")
                        }
                        Button("Update Database") {
                            let client = SettingsCommandHandler(connectionPool: connectionPool)
                            client.updateDatabase()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.blue)
                        )
                        .foregroundColor(.white)
                        Button("Outputs") {
                            isShowingOutputsSheet = true
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.blue)
                        )
                        .foregroundColor(.white)
                        Button("Album Art") {
                            isShowingAlbumArtSheet = true
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.blue)
                        )
                        .foregroundColor(.white)
                    })
                }
            }
        }
        .onAppear {
            settingsModel.setServer(server: self.server)
            settingsModel.setConnectionPool(connectionPool: self.connectionPool)
            Task {
                await settingsModel.fetchSettings()
            }
        }
        .onChange(of: server) {
            settingsModel.setServer(server: self.server)
            settingsModel.setConnectionPool(connectionPool: self.connectionPool)
            Task {
                await settingsModel.fetchSettings()
            }
        }
        .sheet(isPresented: $isShowingAlbumArtSheet) {
            AlbumArtSheet(server: self.$server, connectionPool: self.$connectionPool)
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isShowingOutputsSheet) {
            Outputs(server: self.$server, connectionPool: self.$connectionPool)
                .presentationDragIndicator(.visible)
        }
    }
    
    private var headerView: some View {
        ZStack {
            // Gradient background
            LinearGradient(
                gradient: Gradient(colors: [
                    Color.blue.opacity(0.8),
                    Color.purple.opacity(0.6),
                    Color.clear
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(height: 75)
            
            // Header content
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Settings")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    
                    if !server.host.isEmpty {
                        Text("Connected to \(server.host):\(server.port)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                
                Spacer()
                
                connectionButton
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
    }
    
    // MARK: - Connection Button
    private var connectionButton: some View {
        Button(action: showConnectionsSheet) {
            Image(systemName: "app.connected.to.app.below.fill")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [.blue, .purple],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .shadow(color: .blue.opacity(0.3), radius: 8, x: 0, y: 4)
                )
        }
        .buttonStyle(.plain)
        .scaleEffect(1.0)
        .animation(.easeInOut(duration: 0.1), value: false)
    }

    private func showConnectionsSheet() {
        isShowingSheet = true
    }
}

class SettingsModel: ObservableObject, SettingsListener {
    var server: MPDServer? = nil
    var connectionPool: MPDConnectionPool? = nil
    @Published var settings = MPDSettings(id: UUID(), repeatMode: false, randomMode: false, singleMode: SingleMode.off, consumeMode: ConsumeMode.off, crossfade: 0, replayGainMode: ReplayGain.off)
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func fetchSettings() async {
        guard let connectionPool = connectionPool else { return }
        let client = GetSettingsHandler(connectionPool: connectionPool)
        client.getSettings(listener: self)
    }

    func onSettings(settings: MPDSettings) {
        Task { @MainActor in
            self.settings = settings
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            ErrorModel.shared.showError(error)
        }
    }
}
