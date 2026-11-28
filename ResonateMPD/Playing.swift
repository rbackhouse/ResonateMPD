/*
* The MIT License (MIT)
*
* Copyright (c) 2026 Richard Backhouse
*
* Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"),
* to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense,
* and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
*
* The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
*
* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
* FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
* LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
* DEALINGS IN THE SOFTWARE.
*/

import SwiftUI
import UIKit
import CryptoKit

enum EditingState {
    case idle
    case started
    case stopped
}

struct Playing: View {
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @Binding var isShowingSheet: Bool
    @StateObject private var queueModel = QueueModel()
    @StateObject private var statusModel = StatusModel()
    @State private var sliderValue: Float = 0.0
    @State private var volumeValue: Float = 0.0
    @State private var isShowingQueue = false
    @State private var isEditingVolume: EditingState = .idle
    @State private var isEditingProgress:EditingState = .idle
    @State private var isVisible = false
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        VStack(spacing: 0) {
            headerSection
            
            if queueModel.isLoading {
                loadingView()
            } else {
                contentSection
            }
            Spacer()
            
            progressSection
            Spacer()

            controlsSection
            Spacer()

            volumeSection
            Spacer()
        }
        .onAppear {
            self.isVisible = true
            // On launch with a saved server, onChange(of: server) never fires, so the models
            // would otherwise never get their connection pool.
            if queueModel.connectionPool == nil || statusModel.connectionPool == nil {
                configureModels()
            }
            loadInitialData()
        }
        .onDisappear {
            self.isVisible = false
        }
        .onChange(of: server) {
            configureModels()
            if self.isVisible {
                Task {
                    await queueModel.fetchQueue(playlistname: nil)
                }
            }
        }
        // One request at a time, tied to the view's lifetime: it is cancelled automatically when the view
        // goes away, and restarts when the scene phase or visibility changes.
        .task(id: PollKey(phase: scenePhase, visible: isVisible)) {
            guard scenePhase == .active && isVisible else { return }
            while !Task.isCancelled {
                await updateStatus()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func configureModels() {
        queueModel.setServer(server: server)
        queueModel.setConnectionPool(connectionPool: connectionPool)
        statusModel.setServer(server: server)
        statusModel.setConnectionPool(connectionPool: connectionPool)
    }
}

private struct PollKey: Equatable {
    let phase: ScenePhase
    let visible: Bool
}

/// Deterministic UUID derived from a string (first 16 bytes of its SHA-256).
private func stableUUID(_ string: String) -> UUID {
    let bytes = Array(SHA256.hash(data: Data(string.utf8)).prefix(16))
    return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                       bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
}

@ViewBuilder
private func loadingView() -> some View {
    ProgressView()
        .scaleEffect(2)
        .tint(.blue)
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
            .frame(height: 75)
            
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
                            .lineLimit(1)
                    }

                    if statusModel.connectionLost {
                        Label("Connection lost, retrying…", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.yellow)
                            .lineLimit(1)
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
        .buttonStyle(ScaleButtonStyle())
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
        .buttonStyle(ScaleButtonStyle())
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
        ScrollViewReader { proxy in
            List {
                Section(header: Text("History")) {
                    ForEach(queueModel.history, id: \.qid) { song in
                        QueueRowView(song: song)
                            .contextMenu {
                                contextMenuItems(for: song)
                            }
                        
                    }
                }
                .id("history")
                Section(header: Text("Now Playing")) {
                    if queueModel.current != nil {
                        QueueRowView(song: queueModel.current!)
                            .contextMenu {
                                contextMenuItems(for: queueModel.current!)
                            }
                        
                    }
                }
                .id("nowplaying")
                Section(header: Text("Up Next")) {
                    ForEach(queueModel.upNext, id: \.qid) { song in
                        QueueRowView(song: song)
                            .contextMenu {
                                contextMenuItems(for: song)
                            }
                        
                    }
                }
                .id("upnext")
            }
            .listStyle(.plain)
            // Only jump back to "Now Playing" when the playing song changes, not on every queue refresh.
            .onChange(of: queueModel.current?.qid) {
                withAnimation {
                    proxy.scrollTo("nowplaying", anchor: .top)
                }
            }
            .onAppear() {
                withAnimation {
                    proxy.scrollTo("nowplaying", anchor: .top)
                }
            }
        }
    }
    
    var nowPlayingView: some View {
        VStack(spacing: 16) {
            AlbumArtView(
                album: Album(
                    // Same album and artist => same id, so the art isn't treated as new every poll.
                    id: stableUUID("\(statusModel.status?.currentSong.album ?? "")\u{1F}\(statusModel.status?.currentSong.artist ?? "")"),
                    name: statusModel.status?.currentSong.album ?? "",
                    artist: statusModel.status?.currentSong.artist ?? ""
                )
            )
            .layoutPriority(1)
            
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
            } onEditingChanged: { editing in
                if isEditingProgress == .started && !editing {
                    let client = RunCommandHandler(connectionPool: connectionPool)
                    client.seek(sliderValue, listener: RunCommandError(), cmdlistener: nil)
                }
                isEditingProgress = editing ? .started : .stopped
            }
            .onAppear {
                UISlider.appearance().setThumbImage(UIImage(systemName: "circle.fill"), for: .normal)
            }
        }
        .padding(.horizontal)
    }
    
    var volumeSection: some View {
        VStack(spacing: 8) {
            Slider(
                value: $volumeValue,
                in: 0...100
            ) {
                // Action when editing ends
            } minimumValueLabel: {
                Image(systemName: "volume.1.fill")
                    .foregroundColor(.secondary)
            } maximumValueLabel: {
                Image(systemName: "volume.3.fill")
                    .foregroundColor(.secondary)
            } onEditingChanged: { editing in
                if isEditingVolume == .started && !editing {
                    let client = RunCommandHandler(connectionPool: connectionPool)
                    client.setVolume(Int(volumeValue), listener: RunCommandError(), cmdlistener: nil)
                }
                isEditingVolume = editing ? .started : .stopped
            }
            .controlSize(.small)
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
            MoreMenu(server: server, connectionPool: connectionPool, queueModel: queueModel, statusModel: statusModel)
            Spacer()
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private func contextMenuItems(for song: Song) -> some View {
        Button {
            let client = QueueCommandHandler(connectionPool: connectionPool)
            // Refetch only once MPD has answered; a refetch on another connection can overtake the command.
            client.delete(song.qid) { error in
                refreshQueue(afterCommandError: error)
            }
        } label: {
            Label("Delete", systemImage: "trash")
        }
        
        Button {
            let prev = self.queueModel.getPrevious(song: song)
            if prev != nil {
                let client = QueueCommandHandler(connectionPool: connectionPool)
                client.move(song.qid, to: prev!.qid) { error in
                    refreshQueue(afterCommandError: error)
                }
            }
        } label: {
            Label("Move Up", systemImage: "arrow.up")
        }
                
        Button {
            let next = self.queueModel.getNext(song: song)
            if next != nil {
                let client = QueueCommandHandler(connectionPool: connectionPool)
                client.move(song.qid, to: next!.qid) { error in
                    refreshQueue(afterCommandError: error)
                }
            }
        } label: {
            Label("Move Down", systemImage: "arrow.down")
        }
        
        // MPD rejects moving the playing song relative to itself.
        if song.qid != queueModel.current?.qid {
            Button {
                if self.queueModel.current != nil {
                    let client = QueueCommandHandler(connectionPool: connectionPool)
                    client.moveAfterCurrent(song.qid) { error in
                        refreshQueue(afterCommandError: error)
                    }
                }
            } label: {
                Label("Move After Current", systemImage: "arrow.down.to.line")
            }
        }
    }

    func refreshQueue(afterCommandError error: String?) {
        Task { @MainActor in
            if let error {
                ErrorModel.shared.showError(error)
            }
            await queueModel.fetchQueue(playlistname: nil)
        }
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
                
                Text("Album: \(song.album)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Text("Time: \(convertTime(song.duration))")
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
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 8)
        .padding(.horizontal)
        .padding(.vertical)
    }
}

private struct SongInfoView: View {
    let status: Status?
    
    var body: some View {
        VStack(spacing: 8) {
            Text(status?.currentSong.title ?? "No song playing")
                .font(.title2)
                .fontWeight(.semibold)
                .multilineTextAlignment(.center)
            
            Text(status?.currentSong.artist ?? "Unknown Artist")
                .font(.title3)
                .foregroundColor(.secondary)
            
            Text(status?.currentSong.album ?? "Unknown Album")
                .font(.title3)
                .foregroundColor(.secondary)
            
            if let audio = status?.audio, !audio.isEmpty {
                Text(audio)
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                Text(" ")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal)
    }
    
    func getTitle(song: CurrentSong) -> String {
        return song.title == "" ? song.name : song.title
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
        .buttonStyle(ScaleButtonStyle())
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
        .buttonStyle(ScaleButtonStyle())
    }
}

private struct MoreMenu: View {
    let server: MPDServer
    let connectionPool: MPDConnectionPool
    let queueModel: QueueModel
    let statusModel: StatusModel
    
    var body: some View {
        Menu {
            Button {
                randomQueue()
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
        let client = RunCommandHandler(connectionPool: connectionPool)
        // QueueModel.onComplete() refetches the queue once MPD has acknowledged the clear; fetching
        // immediately could return the old queue.
        client.clear(listener: RunCommandError(), cmdlistener: queueModel)
        queueModel.setCurrent(currentPosition: -1, currentId: -1)
    }
    
    private func randomQueue() {
        Task {
            await queueModel.randomQueue(songCount: statusModel.status?.songCount ?? 1000)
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
    
    func updateStatus() async {
        if server.host.isEmpty { return }
        // Returns once the reply (or an error/timeout) has arrived, so the values below are fresh.
        await statusModel.getStatus()
        if Task.isCancelled { return }
        queueModel.setCurrent(currentPosition: statusModel.status?.currentSong.position ?? -1, currentId: statusModel.status?.currentSong.qid ?? -1)
        if let version = statusModel.status?.playlistVersion, version >= 0, queueModel.needsRefresh(for: version) {
            await queueModel.fetchQueue(playlistname: nil, version: version)
        }
        if isEditingVolume == .idle {
            volumeValue = Float(statusModel.status?.volume ?? 0)
            //print("volumeValue: \(volumeValue)")
        } else if isEditingVolume == .stopped {
            isEditingVolume = .idle
        }

        if isEditingProgress == .idle {
            sliderValue = statusModel.status?.elapsed ?? 0
            //print("sliderValue: \(sliderValue)")
        } else if isEditingProgress == .stopped {
            isEditingProgress = .idle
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
@MainActor
class QueueModel: ObservableObject, QueueListener, CommandListener {
    @Published var history: ArraySlice<Song> = []
    @Published var current: Song?
    @Published var upNext: ArraySlice<Song> = []
    @Published var isLoading = false

    var songs: [Song] = []
    private var server: MPDServer?
    private var currentPosition: Int = -1
    private var currentId: Int = -1
    // Bumped for every fetch; a reply from an older fetch is ignored so it can't overwrite newer data.
    private var fetchGeneration = 0
    private var isFetching = false
    // MPD's queue version ("playlist:" in status) that `songs` was requested at. -1 = unknown.
    private var loadedVersion = -1
    private var retryNotBefore = Date.distantPast

    func setServer(server: MPDServer) {
        self.currentPosition = -1
        self.currentId = -1
        self.loadedVersion = -1
        self.server = server
        // Don't keep showing the previous server's queue while the new one loads.
        self.songs = []
        rebuild()
    }
    
    func setCurrent(currentPosition: Int, currentId: Int) {
        // Status is polled every second; don't republish identical slices.
        guard currentPosition != self.currentPosition || currentId != self.currentId else { return }
        self.currentPosition = currentPosition
        self.currentId = currentId
        rebuild()
    }
    
    /// Derives history / current / upNext from `songs` and the playing song. Resolves by queue id first
    /// (stable across moves and deletes), then falls back to the position, and never indexes out of range.
    private func rebuild() {
        guard !songs.isEmpty else {
            history = []
            current = nil
            upNext = []
            return
        }
        let idx = songs.firstIndex { $0.qid == currentId }
            ?? (songs.indices.contains(currentPosition) ? currentPosition : nil)
        guard let idx else {
            history = []
            current = nil
            upNext = songs[...]
            return
        }
        history = songs[..<idx]
        current = songs[idx]
        upNext = songs[(idx + 1)...]
    }
    
    func getPrevious(song: Song) -> Song? {
        for (index, s) in songs.enumerated() {
            if s.qid == song.qid  && index > 0 {
                return songs[index - 1]
            }
        }
        return nil
    }

    func getNext(song: Song) -> Song? {
        for (index, s) in songs.enumerated() {
            if s.qid == song.qid && index < songs.count - 1 {
                return songs[index + 1]
            }
        }
        return nil
    }

    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    /// True when the server's queue version differs from the one we last requested, e.g. another client
    /// changed the queue, `consume` removed a song, or a random queue was generated.
    func needsRefresh(for version: Int) -> Bool {
        !isFetching && version != loadedVersion && Date() >= retryNotBefore
    }

    func fetchQueue(playlistname: String?, version: Int? = nil) async {
        guard let pool = connectionPool else {
            ErrorModel.shared.showError("MPD Connection Pool not set")
            isLoading = false
            return
        }
        fetchGeneration += 1
        let generation = fetchGeneration
        isFetching = true
        // Recorded at request time: if the queue changes mid-fetch, the next poll sees a newer version
        // and fetches again.
        if let version {
            loadedVersion = version
        }
        // Full-screen spinner only for the first load; refetches after a command shouldn't blank the list.
        if songs.isEmpty {
            isLoading = true
        }
        let listener = GenerationListener(generation: generation, model: self)
        // getConnection() can block while the pool is busy, so keep it off the main thread.
        await Task.detached {
            GetQueueHandler(connectionPool: pool).getQueue(listener: listener, playlistname: playlistname)
        }.value
    }

    private func apply(_ songs: [Song], generation: Int?) {
        if let generation, generation != fetchGeneration { return }
        self.songs = songs
        rebuild()
        self.isLoading = false
        self.isFetching = false
    }

    private func fail(_ error: String, generation: Int?) {
        if let generation, generation != fetchGeneration { return }
        self.isLoading = false
        self.isFetching = false
        // Forget the version so the poll retries, but not every second.
        self.loadedVersion = -1
        self.retryNotBefore = Date().addingTimeInterval(5)
        ErrorModel.shared.showError(error)
    }

    // QueueListener / CommandListener callbacks arrive on a network thread.
    nonisolated func onQueueReceived(_ songs: [Song]) {
        Task { @MainActor in
            self.apply(songs, generation: nil)
        }
    }
    
    nonisolated func onError(_ error: String) {
        Task { @MainActor in
            self.fail(error, generation: nil)
        }
    }

    fileprivate nonisolated func receive(_ songs: [Song], generation: Int) {
        Task { @MainActor in
            self.apply(songs, generation: generation)
        }
    }

    fileprivate nonisolated func receiveError(_ error: String, generation: Int) {
        Task { @MainActor in
            self.fail(error, generation: generation)
        }
    }
    
    func randomQueue(songCount: Int) async {
        guard let pool = connectionPool else {
            ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }

        print("Generating random queue...")
        let listener: CommandListener = self
        await Task.detached {
            RandomQueueHandler(connectionPool: pool).generate(size: 50, songCount: songCount, listener: listener)
        }.value
    }
    
    nonisolated func onComplete() {
        print("Random queue generated")
        Task { @MainActor in
            await self.fetchQueue(playlistname: nil)
        }
    }
}

/// Tags a queue reply with the generation of the fetch that asked for it.
private final class GenerationListener: QueueListener {
    let generation: Int
    weak var model: QueueModel?

    init(generation: Int, model: QueueModel) {
        self.generation = generation
        self.model = model
    }

    func onQueueReceived(_ songs: [Song]) {
        model?.receive(songs, generation: generation)
    }

    func onError(_ error: String) {
        model?.receiveError(error, generation: generation)
    }
}

@MainActor
class StatusModel: ObservableObject, StatusListener {
    @Published var status: Status?
    @Published var connectionLost = false
    private var server: MPDServer?
    // Resumed when the reply to the request in flight arrives (or fails), so getStatus() really waits.
    private var waiter: CheckedContinuation<Void, Never>?
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func getStatus() async {
        guard let pool = connectionPool else {
            return
        }
        // Never leave an earlier waiter hanging.
        resumeWaiter()
        let listener: StatusListener = self
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            self.waiter = continuation
            // getConnection() can block while the pool is busy, so keep it off the main thread.
            Task.detached {
                GetStatusHandler(connectionPool: pool).getStatus(listener: listener)
            }
        }
    }

    private func resumeWaiter() {
        let w = waiter
        waiter = nil
        w?.resume()
    }

    nonisolated func onStatus(_ status: Status) {
        Task { @MainActor in
            self.status = status
            self.connectionLost = false
            self.resumeWaiter()
        }
    }
    
    nonisolated func onError(_ error: String) {
        Task { @MainActor in
            // Not a modal alert: this fires every second while the server is unreachable.
            self.connectionLost = true
            self.resumeWaiter()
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
