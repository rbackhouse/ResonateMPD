//
//  Songs.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/3/25.
//

import SwiftUI

struct Songs: View {
    @StateObject var model = SongsModel()
    @State var isShowingPlaylistSheet = false
    @State var selectedSongs: [Song]

    let server: MPDServer
    let artist: Artist
    let album: Album

    init(artist: Artist, album: Album, server: MPDServer) {
        self.artist = artist
        self.album = album
        self.server = server
        self.selectedSongs = []
    }

    var body: some View {
        NavigationStack {
            Section(header: header, content: {})
                .textCase(nil)
                .foregroundColor(Color.primary)

            List {
                ForEach(model.songs) { song in
                    SongCell(song)
                    .contextMenu {
                        Button {
                            let client = AddSongsToQueue(host: self.server.host, port: self.server.port)
                            client.addSongs(songs: [song])
                        } label: {
                            Label("Add to Queue", systemImage: "checklist.checked")
                        }
                        Button {
                            playlistSelected(song: song)
                        } label: {
                            Label("Add to Playlist", systemImage: "music.note.list")
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
        .sheet(isPresented: $isShowingPlaylistSheet) {
        } content: {
            PlaylistSheet(selectedSongs: self.$selectedSongs, server: self.server)
        }
        .onAppear {
            model.setServer(server: server)
            Task {
                await model.fetchSongs(artist: artist, album: album)
            }
        }
    }
    
    private var header: some View {
        VStack {
            loadAlbumArt(album: album)!
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 240, height: 240)
            Text(album.name)
                .font(.title2)
            Text(album.artist)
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
            Button(action: playlistAllSelected) {
                HStack {
                    Image(systemName: "music.note.list")
                    Text("Playlist")
                }
                .frame(maxWidth: 200)
            }
            .buttonStyle(.borderedProminent)
            .animation(.easeInOut(duration: 0.1), value: true)
        }
    }
    
    private func queueSelected() {
        let client = AddSongsToQueue(host: self.server.host, port: self.server.port)
        client.addSongs(songs: model.songs)
    }
    
    private func playlistSelected(song: Song) {
        selectedSongs = []
        selectedSongs.append(song)
        isShowingPlaylistSheet = true
    }

    private func playlistAllSelected() {
        selectedSongs = []
        model.songs.forEach { song in
            selectedSongs.append(song)
        }
        isShowingPlaylistSheet = true
    }
}

class SongsModel: ObservableObject, SongsListener {
    @Published var songs: [Song] = []

    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func fetchSongs(artist: Artist, album: Album) async {
        let client = GetSongsForAlbum(host: self.server?.host ?? "127.0.0.1", port: self.server?.port ?? 6600)
        client.getSongsForAlbum(artist: artist, album:album, listener: self)
    }
    
    func onSongsReceived(_ songs: [Song]) {
        Task { @MainActor in
            self.songs = songs
        }
    }
    
    func onError(_ error: String) {
        ErrorModel.shared.showError(error)
    }
}
