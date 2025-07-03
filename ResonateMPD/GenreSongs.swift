//
//  GenreSongs.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 6/29/25.
//

import SwiftUI

struct GenreSongs: View {
    @StateObject private var model = GenreSongsModel()
    let server: MPDServer
    let genre: Genre

    var body: some View {
        VStack {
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
                    }
                }
            }
        }
        .onAppear {
            model.setServer(server: server)
            Task {
                await model.fetchSongs(genre: genre)
            }
        }
    }
}

class GenreSongsModel: ObservableObject, SongsListener {
    @Published var songs: [Song] = []

    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func fetchSongs(genre: Genre) async {
        let client = GetSongsForGenre(host: self.server?.host ?? "127.0.0.1", port: self.server?.port ?? 6600)
        client.getSongsForGenre(genre: genre, listener: self)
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
