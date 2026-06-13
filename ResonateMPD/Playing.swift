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
    @State private var timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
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
            self.isVisible.toggle()
            self.startTimer()
            loadInitialData()
        }
        .onDisappear {
            self.stopTimer()
            self.isVisible.toggle()
        }
        .onChange(of: server) {
            queueModel.setServer(server: server)
            queueModel.setConnectionPool(connectionPool: connectionPool)
            statusModel.setServer(server: server)
            statusModel.setConnectionPool(connectionPool: connectionPool)
            if self.isVisible {
                Task {
                    //await statusModel.getStatus()
                    await queueModel.fetchQueue(playlistname: nil)
                }
            }
        }
        .onReceive(timer) {
            _ in updateStatus()
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if newPhase == .background {
                self.stopTimer()
            } else if newPhase == .active {
                self.startTimer()
            }
        }
    }
    
    func stopTimer() {
        self.timer.upstream.connect().cancel()
    }
    
    func startTimer() {
        self.timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    }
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
                    ForEach(queueModel.history, id: \.id) { song in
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
                    ForEach(queueModel.upNext, id: \.id) { song in
                        QueueRowView(song: song)
                            .contextMenu {
                                contextMenuItems(for: song)
                            }
                        
                    }
                }
                .id("upnext")
            }
            .listStyle(.plain)
            .onChange(of: queueModel.upNext) {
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
                    id: UUID(),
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
            client.delete(song.qid)
            Task {
                await queueModel.fetchQueue(playlistname: nil)
            }
        } label: {
            Label("Delete", systemImage: "trash")
        }
        
        Button {
            let prev = self.queueModel.getPrevious(song: song)
            if prev != nil {
                let client = QueueCommandHandler(connectionPool: connectionPool)
                client.move(song.qid, to: prev!.qid)
                Task {
                    await queueModel.fetchQueue(playlistname: nil)
                }
            }
        } label: {
            Label("Move Up", systemImage: "arrow.up")
        }
                
        Button {
            let next = self.queueModel.getNext(song: song)
            if next != nil {
                let client = QueueCommandHandler(connectionPool: connectionPool)
                client.move(song.qid, to: next!.qid)
                Task {
                    await queueModel.fetchQueue(playlistname: nil)
                }
            }
        } label: {
            Label("Move Down", systemImage: "arrow.down")
        }
        
        Button {
            if self.queueModel.current != nil {                
                let client = QueueCommandHandler(connectionPool: connectionPool)
                client.moveAfterCurrent(song.qid)
                Task {
                    await queueModel.fetchQueue(playlistname: nil)
                }
            }
        } label: {
            Label("Move After Current", systemImage: "arrow.down.to.line")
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
        client.clear(listener: RunCommandError())
        queueModel.setCurrent(currentPosition: -1, currentId: -1)
        Task {
            await queueModel.fetchQueue(playlistname: nil)
        }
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
    
    func updateStatus() {
        if server.host.isEmpty { return }
        Task {
            await statusModel.getStatus()
            queueModel.setCurrent(currentPosition: statusModel.status?.currentSong.position ?? -1, currentId: statusModel.status?.currentSong.qid ?? -1)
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
class QueueModel: ObservableObject, QueueListener, CommandListener {
    @Published var history: ArraySlice<Song> = []
    @Published var current: Song?
    @Published var upNext: ArraySlice<Song> = []
    @Published var isLoading = false

    var songs: [Song] = []
    private var server: MPDServer?
    private var currentPosition: Int = -1
    private var currentId: Int = -1
    
    func setServer(server: MPDServer) {
        self.currentPosition = -1
        self.currentId = -1
        self.server = server
    }
    
    func setCurrent(currentPosition: Int, currentId: Int) {
        self.currentPosition = currentPosition
        self.currentId = currentId
        //print("setCurrent: \(currentPosition), \(currentId) - \(songs.count)")
        if songs.isEmpty { return }
        history = []
        upNext = songs[0...]
        if currentPosition != -1 {
            current = songs[currentPosition]
            upNext = songs[(currentPosition + 1)...]
            if currentPosition > 0 {
                history = songs[0..<currentPosition]
            }
        } else {
            current = nil
        }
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
    
    func fetchQueue(playlistname: String?) async {
        /*
        guard let server = server else {
            await ErrorModel.shared.showError("MPD Server not set")
            return
        }
         */
        Task { @MainActor in
            isLoading = true
        }

        guard let connectionPool = connectionPool else {
            await ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }
        //let client = GetQueue(host: server.host, port: server.port)
        let client = GetQueueHandler(connectionPool: connectionPool)
        client.getQueue(listener: self, playlistname: playlistname)
    }

    func onQueueReceived(_ songs: [Song]) {
        if current != nil {
            print("current \(current!.title) :  \(current!.qid)")
        }
        for s in songs {
            print("\(s.title) :  \(s.qid)")
        }
        Task { @MainActor in
            self.songs = songs
            history = []
            upNext = songs[0...]

            if currentPosition != -1 {
                current = songs[currentPosition]
                upNext = songs[(currentPosition + 1)...]
                if currentPosition > 0 {
                    history = songs[0..<currentPosition]
                }
            }
            self.isLoading = false
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            self.isLoading = false
            ErrorModel.shared.showError(error)
        }
    }
    
    func randomQueue(songCount: Int) async {
        guard let connectionPool = connectionPool else {
            await ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }

        let client = RandomQueueHandler(connectionPool: connectionPool)
        print("Generating random queue...")

        client.generate(size: 50, songCount: songCount, listener: self)
    }
    
    func onComplete() {
        print("Random queue generated")
        Task {
            print("Fettching queue")
            await fetchQueue(playlistname: nil)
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
        client.getStatus(listener: self)
    }

    func onStatus(_ status: Status) {
        Task { @MainActor in
            self.status = status
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            //ErrorModel.shared.showError(error)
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
