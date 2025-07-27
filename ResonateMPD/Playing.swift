//
//  Playing.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/24/25.
//

import SwiftUI

struct Playing: View {
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @Binding var isShowingSheet: Bool
    @StateObject private var queueModel = QueueModel()
    @StateObject private var statusModel = StatusModel()
    @State private var sliderValue: Float = 0.0
    @State private var isShowingQueue = false
    @State private var timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            headerSection
            
            contentSection
                .frame(maxHeight: 400)
            
            Spacer()
            
            progressSection

            controlsSection
            
            Spacer()
        }
        .onAppear {
            print("Appearing")
            self.startTimer()
            loadInitialData()
        }
        .onDisappear {
            print("Disappearing")
            self.stopTimer()
        }
        .onChange(of: server) {
            handleServerChange()
        }
        .onReceive(timer) {
            _ in updateStatus()
        }
    }
    
    func stopTimer() {
        self.timer.upstream.connect().cancel()
    }
    
    func startTimer() {
        self.timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    }
}

// MARK: - View Components
private extension Playing {
    var headerSection: some View {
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
            .frame(height: 100)
            
            // Header content
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isShowingQueue ? "Queue" : "Play")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    
                    if !server.host.isEmpty {
                        Text("Connected to \(server.host):\(server.port)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Spacer()
                
                HStack(spacing: 12) {
                    flipButton
                    connectionButton
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
    }
    
    // MARK: - Connection Button
    var connectionButton: some View {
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

    // MARK: - Flip Button
    var flipButton: some View {
        Button(action: toggleShowQueue) {
            Image(systemName: isShowingQueue ? "music.quarternote.3" : "list.bullet")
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

    var contentSection: some View {
        Group {
            if isShowingQueue {
                queueView
            } else {
                nowPlayingView
            }
        }
        .animation(.easeInOut(duration: 0.3), value: isShowingQueue)
    }
    
    var queueView: some View {
        List(queueModel.songs, id: \.id) { song in
            QueueRowView(song: song)
        }
        .listStyle(.plain)
    }
    
    var nowPlayingView: some View {
        VStack(spacing: 16) {
            AlbumArtView(
                album: Album(
                    id: UUID(),
                    name: statusModel.status?.album ?? "",
                    artist: statusModel.status?.artist ?? ""
                )
            )
            
            SongInfoView(status: statusModel.status)
        }
    }
    
    var progressSection: some View {
        VStack(spacing: 8) {
            Slider(
                value: $sliderValue,
                in: 0...(statusModel.status?.duration ?? 0)
            ) {
                // Action when editing ends
            } minimumValueLabel: {
                Text(convertTime(statusModel.status?.elapsed ?? 0))
                    .font(.caption)
                    .foregroundColor(.secondary)
            } maximumValueLabel: {
                Text(convertTime(statusModel.status?.duration ?? 0))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal)
    }
    
    var controlsSection: some View {
        HStack(spacing: 12) {
            Spacer()
            ControlButton(icon: "backward.fill", action: runPrevious)
            ControlButton(icon: "stop.fill", action: runStop)
            PlayPauseButton(isPlaying: statusModel.status?.state == "play", action: runPlayPause)
            ControlButton(icon: "forward.fill", action: runNext)
            MoreMenu(server: server, connectionPool: connectionPool, queueModel: queueModel)
            Spacer()
        }
        .padding(.horizontal)
    }
}

// MARK: - Supporting Views
private struct HeaderButton: View {
    let icon: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .frame(width: 20, height: 20)
                .padding(8)
        }
        .buttonStyle(.borderedProminent)
    }
}

private struct QueueRowView: View {
    let song: Song
    
    var body: some View {
        HStack(spacing: 12) {
            loadAlbumArtForSong(song: song)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 50, height: 50)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.headline)
                    .lineLimit(1)
                
                Text("by \(song.artist)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Button {
                // Handle song options
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
    }
}

private struct AlbumArtView: View {
    let album: Album
    
    var body: some View {
        Group {
            if let albumArt = loadAlbumArt(album: album) {
                albumArt
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle()
                    .fill(Color.gray.opacity(0.3))
            }
        }
        .frame(width: 280, height: 280)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 8)
    }
}

private struct SongInfoView: View {
    let status: Status?
    
    var body: some View {
        VStack(spacing: 8) {
            Text(status?.currentSong.name ?? "No song playing")
                .font(.title2)
                .fontWeight(.semibold)
                .multilineTextAlignment(.center)
            
            Text(status?.artist ?? "Unknown Artist")
                .font(.title3)
                .foregroundColor(.secondary)
            
            Text(status?.album ?? "Unknown Album")
                .font(.title3)
                .foregroundColor(.secondary)
            
            if let audio = status?.audio, !audio.isEmpty {
                Text(audio)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal)
    }
}

private struct ControlButton: View {
    let icon: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 40, height: 40)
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
}

private struct PlayPauseButton: View {
    let isPlaying: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 50, height: 50)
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
        .animation(.easeInOut(duration: 0.1), value: isPlaying)
    }
}

private struct MoreMenu: View {
    let server: MPDServer
    let connectionPool: MPDConnectionPool
    let queueModel: QueueModel
    
    var body: some View {
        Menu {
            Button {
                // Handle random playlist
            } label: {
                Label("Random Playlist", systemImage: "shuffle")
            }
            
            Button {
                clearQueue()
            } label: {
                Label("Clear Queue", systemImage: "clear")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.title2)
                .frame(width: 40, height: 40)
                .foregroundColor(.white)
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
    }
    
    private func clearQueue() {
        //let client = RunCommand(host: server.host, port: server.port)
        let client = RunCommandHandler(connectionPool: connectionPool)
        client.clear(listener: RunCommandError())
        Task {
            await queueModel.fetchQueue(playlistname: nil)
        }
    }
}

// MARK: - Actions
private extension Playing {
    func loadInitialData() {
        if server.host.isEmpty { return }
        Task {
            await queueModel.fetchQueue(playlistname: nil)
        }
    }
    
    func handleServerChange() {
        queueModel.setServer(server: server)
        queueModel.setConnectionPool(connectionPool: connectionPool)
        statusModel.setServer(server: server)
        statusModel.setConnectionPool(connectionPool: connectionPool)
        Task {
            await queueModel.fetchQueue(playlistname: nil)
            await statusModel.getStatus()
        }
    }
    
    func updateStatus() {
        if server.host.isEmpty { return }
        Task {
            await statusModel.getStatus()
            sliderValue = statusModel.status?.elapsed ?? 0
        }
    }
    
    func toggleShowQueue() {
        withAnimation(.easeInOut(duration: 0.3)) {
            isShowingQueue.toggle()
        }
    }
    
    func runStop() {
        //let client = RunCommand(host: server.host, port: server.port)
        let client = RunCommandHandler(connectionPool: connectionPool)
        client.stop(listener: RunCommandError())
    }
    
    func runPrevious() {
        //let client = RunCommand(host: server.host, port: server.port)
        let client = RunCommandHandler(connectionPool: connectionPool)
        client.previous(listener: RunCommandError())
    }
    
    func runNext() {
        //let client = RunCommand(host: server.host, port: server.port)
        let client = RunCommandHandler(connectionPool: connectionPool)
        client.next(listener: RunCommandError())
    }
    
    func runPlayPause() {
        //let client = RunCommand(host: server.host, port: server.port)
        let client = RunCommandHandler(connectionPool: connectionPool)

        if statusModel.status?.state == "play" {
            client.pause(listener: RunCommandError())
        } else {
            client.play(listener: RunCommandError())
        }
    }
    
    func showConnectionsSheet() {
        isShowingSheet = true
    }
}

// MARK: - Models
class QueueModel: ObservableObject, QueueListener {
    @Published var songs: [Song] = []
    private var server: MPDServer?
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func fetchQueue(playlistname: String?) async {
        /*
        guard let server = server else {
            await ErrorModel.shared.showError("MPD Server not set")
            return
        }
         */
        guard let connectionPool = connectionPool else {
            await ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }
        //let client = GetQueue(host: server.host, port: server.port)
        let client = GetQueueHandler(connectionPool: connectionPool)
        client.getQueue(listener: self, playlistname: playlistname)
    }

    func onQueueReceived(_ songs: [Song]) {
        Task { @MainActor in
            self.songs = songs
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            ErrorModel.shared.showError(error)
        }
    }
}

class StatusModel: ObservableObject, StatusListener {
    @Published var status: Status?
    private var server: MPDServer?
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func getStatus() async {
        /*
        guard let server = server else {
            //await ErrorModel.shared.showError("MPD Server not set")
            return
        }
         */
        guard let connectionPool = connectionPool else {
            //await ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }

        //let client = GetStatus(host: server.host, port: server.port)
        let client = GetStatusHandler(connectionPool: connectionPool)
        print("Getting status")
        client.getStatus(listener: self)
    }

    func onStatus(_ status: Status) {
        Task { @MainActor in
            self.status = status
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            ErrorModel.shared.showError(error)
        }
    }
}

class RunCommandError: ErrorListener {
    func onError(_ error: String) {
        Task { @MainActor in
            ErrorModel.shared.showError(error)
        }
    }
}
