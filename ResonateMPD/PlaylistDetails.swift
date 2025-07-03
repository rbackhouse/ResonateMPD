//
//  PlaylistDetails.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 6/15/25.
//

import SwiftUI

struct PlaylistDetails: View {
    @Environment(\.presentationMode) var presentationMode: Binding<PresentationMode>
    @StateObject private var model = PlaylistDetailModel()
    @State private var showingAlert = false

    let server: MPDServer
    let playlist: Playlist
    
    var body: some View {
        VStack {
            Section(header: header, content: {})
                .textCase(nil)
                .foregroundColor(Color.primary)

            List {
                ForEach(model.songs.indices, id: \.self) { i in
                    HStack {
                        VStack {
                            Spacer()
                            loadAlbumArtForSong(song: model.songs[i])
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 50, height: 50)
                            Spacer()
                        }
                        VStack(alignment: .leading) {
                            Text(model.songs[i].title).font(.headline)
                            Text("by \(model.songs[i].artist)").font(.subheadline)
                            Text("Album: \(model.songs[i].album)").font(.subheadline)
                        }
                        Spacer()
                        Button {
                            
                        } label: {
                            Label("", systemImage: "ellipsis")
                        }
                        .buttonStyle(BorderlessButtonStyle())
                    }
                    .contextMenu {
                        Button {
                            let client = PlaylistCommand(host: self.server.host, port: self.server.port)
                            client.delete(self.playlist.name, pos: i)
                            Task {
                                await model.fetchPlaylist(playlistname: playlist.name)
                            }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        Button {
                            let client = PlaylistCommand(host: self.server.host, port: self.server.port)
                            client.move(self.playlist.name, pos: i, to: i - 1)
                            Task {
                                await model.fetchPlaylist(playlistname: playlist.name)
                            }
                        } label: {
                            Label("Move Up", systemImage: "arrow.up")
                        }
                        Button {
                            let client = PlaylistCommand(host: self.server.host, port: self.server.port)
                            client.move(self.playlist.name, pos: i, to: i + 1)
                            Task {
                                await model.fetchPlaylist(playlistname: playlist.name)
                            }
                        } label: {
                            Label("Move Down", systemImage: "arrow.down")
                        }
                        Button {
                            let client = PlaylistCommand(host: self.server.host, port: self.server.port)
                            client.move(self.playlist.name, pos: i, to: 0)
                            Task {
                                await model.fetchPlaylist(playlistname: playlist.name)
                            }
                        } label: {
                            Label("Move to Top", systemImage: "arrow.up.to.line")
                        }
                        Button {
                            let client = PlaylistCommand(host: self.server.host, port: self.server.port)
                            client.move(self.playlist.name, pos: i, to: model.songs.count - 1)
                            Task {
                                await model.fetchPlaylist(playlistname: playlist.name)
                            }
                        } label: {
                            Label("Move to Bottom", systemImage: "arrow.down.to.line")
                        }
                    }

                }
            }
        }
        .onAppear {
            model.setServer(server: server)
            Task {
                await model.fetchPlaylist(playlistname: playlist.name)
            }
        }
    }
    
    private var header: some View {
        VStack {
            Text(playlist.name)
                .font(.title2)
            buttonRow
        }
    }
    
    private var buttonRow: some View {
        HStack {
            Button(action: queueSelected) {
                HStack {
                    Image(systemName: "list.dash")
                    Text("Queue")
                }
                .frame(maxWidth: 200)
            }
            .buttonStyle(.borderedProminent)
            .animation(.easeInOut(duration: 0.1), value: true)
            Button(action: showAlert) {
                HStack {
                    Image(systemName: "trash")
                    Text("Delete")
                }
                .frame(maxWidth: 200)
            }
            .buttonStyle(.borderedProminent)
            .animation(.easeInOut(duration: 0.1), value: true)
            .alert(
                "Delete Playlist",
                isPresented: $showingAlert
            ) {
                Button("Ok", action: delete)
                Button("Cancel", action: showAlert)
            } message: {
                Text("Are you sure you want to delete this playlist?")
            }
        }
    }
    
    private func queueSelected() {
        let client = PlaylistCommand(host: self.server.host, port: self.server.port)
        client.play(self.playlist.name)
    }

    private func delete() {
        let client = PlaylistCommand(host: self.server.host, port: self.server.port)
        client.remove(self.playlist.name)
        self.presentationMode.wrappedValue.dismiss()
    }
    
    private func showAlert() {
        showingAlert.toggle()
    }
}

class PlaylistDetailModel: ObservableObject, QueueListener {
    @Published var songs: [Song] = []
    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func fetchPlaylist(playlistname: String?) async {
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
