//
//  Playing.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/24/25.
//

import SwiftUI

struct Playing: View {
    @Binding var server: MPDServer
    @Binding var isShowingSheet: Bool
    @StateObject private var queueModel = QueueModel()
    @StateObject private var statusModel = StatusModel()
    @State var sliderValue : Float = 0.0
    @State var isShowingQueue: Bool = false

    private let playButtonTitle: LocalizedStringKey = "Play"
    private let pauseButtonTitle: LocalizedStringKey = "Pause"
    
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .center, spacing: 20) {
            HStack(alignment: .top) {
                Text((isShowingQueue ? "Queue" : "Play"))
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .padding(.leading)
                Spacer()
                Button(action: toggleShowQueue) {
                    HStack {
                        Image(systemName: (isShowingQueue ? "music.quarternote.3":"list.bullet"))
                            .padding(.bottom, 5)
                            .padding(.top, 5)
                    }
                    .frame(maxWidth: 35)
                }
                .buttonStyle(.borderedProminent)
                .padding(.trailing)
                Button(action: showConnectionsSheet) {
                    HStack {
                        Image(systemName: "app.connected.to.app.below.fill")
                            .padding(.bottom, 2)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: 35)
                }
                .buttonStyle(.borderedProminent)
                .padding(.trailing)
            }
            .padding(.leading)
            if isShowingQueue {
                queue
            } else {
                song
            }
            Spacer()
            Slider(
                value: $sliderValue,
                in: 0...(statusModel.status?.duration ?? 0)
            ) {
            } minimumValueLabel: {
                Text(convertTime(statusModel.status?.elapsed ?? 0))
            } maximumValueLabel: {
                Text(convertTime(statusModel.status?.duration ?? 0))
            }
            HStack {
                Button(action: runPrevious) {
                    HStack {
                        Image(systemName: "backward.fill")
                            .padding(.bottom, 5)
                            .padding(.top, 5)
                    }
                    .frame(maxWidth: 200)
                }
                .buttonStyle(.borderedProminent)
                .animation(.easeInOut(duration: 0.1), value: true)
                .frame(maxWidth: .infinity)
                Button(action: runStop) {
                    HStack {
                        Image(systemName: "stop.fill")
                            .padding(.bottom, 5)
                            .padding(.top, 5)
                    }
                    .frame(maxWidth: 200)
                }
                .buttonStyle(.borderedProminent)
                .animation(.easeInOut(duration: 0.1), value: true)
                .frame(maxWidth: .infinity)
                Button(action: runPlayPause) {
                    HStack {
                        Image(systemName: (statusModel.status?.state == "play" ? "pause.fill" : "play.fill"))
                            .padding(.bottom, 5)
                            .padding(.top, 5)
                    }
                    .frame(maxWidth: 200)
                }
                .buttonStyle(.borderedProminent)
                .animation(.easeInOut(duration: 0.1), value: statusModel.status?.state == "play")
                .frame(maxWidth: .infinity)
                Button(action: runNext) {
                    HStack {
                        Image(systemName: "forward.fill")
                            .padding(.bottom, 5)
                            .padding(.top, 5)
                    }
                    .frame(maxWidth: 200)
                }
                .buttonStyle(.borderedProminent)
                .animation(.easeInOut(duration: 0.1), value: true)
                .frame(maxWidth: .infinity)
                Menu() {
                    Button {
                    } label: {
                        Label("Random Playlist", systemImage: "shuffle")
                    }
                    Button {
                        let client = RunCommand(host: self.server.host, port: self.server.port)
                        client.clear(listener: RunCommandError())
                        Task {
                            await queueModel.fetchQueue(playlistname: nil)
                        }
                    } label: {
                        Label("Clear Queue", systemImage: "clear")
                    }
                } label: {
                    HStack {
                        Image(systemName: "ellipsis")
                            .padding(.bottom, 10)
                            .padding(.top, 10)
                            .frame(width: 15, height: 15)
                    }
                    .frame(maxWidth: 200)
                }
                .buttonStyle(.borderedProminent)
                .animation(.easeInOut(duration: 0.1), value: true)
                .frame(maxWidth: .infinity)
            }
            .padding(.trailing)
            Spacer()
        }
        .onChange(of: server) {
            print(">>> Playing Server changed")
            queueModel.setServer(server: server)
            Task {
                await queueModel.fetchQueue(playlistname: nil)
            }
            statusModel.setServer(server: server)
        }
        .onReceive(timer) { timer in
            //print(">>> Playing timer tick")
            Task {
                await statusModel.getStatus()
                sliderValue = statusModel.status?.elapsed ?? 0
            }
        }
        .onAppear() {
            print(">>> Playing onAppear")
            Task {
                await queueModel.fetchQueue(playlistname: nil)
            }
        }
    }
    
    private var queue: some View {
        List {
            ForEach(queueModel.songs, id: \.id) { song in
                HStack {
                    VStack {
                        Spacer()
                        loadAlbumArtForSong(song: song)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 50, height: 50)
                        Spacer()
                    }
                    VStack(alignment: .leading) {
                        Text(song.title).font(.headline)
                        Text("by \(song.artist)").font(.subheadline)
                    }
                    Spacer()
                    Button {
                        
                    } label: {
                        Label("", systemImage: "ellipsis")
                    }
                    .buttonStyle(BorderlessButtonStyle())
                }
            }
        }
        .frame(maxHeight: 400)
    }
    
    private var song: some View {
        VStack(alignment: .center) {
            loadAlbumArt(album: Album(id: UUID(), name: statusModel.status?.album ?? "", artist: statusModel.status?.artist ?? ""))?
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 320, height: 320)
            Text(statusModel.status?.currentSong.name ?? "")
                .font(.title2)
            Text(statusModel.status?.artist ?? "")
                .font(.title3)
            Text(statusModel.status?.album ?? "")
                .font(.title3)
            Text(statusModel.status?.audio ?? "")
                .font(.title3)
        }
        .frame(maxHeight: 400)
    }
    
    private  func toggleShowQueue() {
        isShowingQueue.toggle()
    }
    
    private func runStop() {
        let client = RunCommand(host: self.server.host, port: self.server.port)
        client.stop(listener: RunCommandError())
    }
    
    private func runPrevious() {
        let client = RunCommand(host: self.server.host, port: self.server.port)
        client.previous(listener: RunCommandError())
    }
    
    private func runNext() {
        let client = RunCommand(host: self.server.host, port: self.server.port)
        client.next(listener: RunCommandError())
    }
    
    private func runPlayPause() {
        let client = RunCommand(host: self.server.host, port: self.server.port)
        if statusModel.status?.state == "play" {
            client.pause(listener: RunCommandError())
        } else {
            client.play(listener: RunCommandError())
        }
    }
    
    private func showConnectionsSheet() {
        isShowingSheet = true
    }
}

class QueueModel: ObservableObject, QueueListener {
    @Published var songs: [Song] = []
    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func fetchQueue(playlistname: String?) async {
        let client = GetQueue(host: self.server?.host ?? "127.0.0.1", port: self.server?.port ?? 6600)
        client.getQueue(listener: self, playlistname: playlistname)
    }

    func onQueueReceived(_ songs: [Song]) {
        Task { @MainActor in
            self.songs = songs
        }
    }
    
    func onError(_ error: String) {
        ErrorModel.shared.showError(error)
    }
}

class StatusModel: ObservableObject, StatusListener {
    @Published var status: Status? = nil
    
    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func getStatus() async {
        let client = GetStatus(host: self.server?.host ?? "127.0.0.1", port: self.server?.port ?? 6600)
            client.getStatus(listener: self)
    }

    func onStatus(_ status: Status) {
        Task { @MainActor in
            self.status = status
        }
    }
    
    func onError(_ error: String) {
        ErrorModel.shared.showError(error)
    }
}

class RunCommandError: ErrorListener {
    func onError(_ error: String) {
        ErrorModel.shared.showError(error)
    }
}
