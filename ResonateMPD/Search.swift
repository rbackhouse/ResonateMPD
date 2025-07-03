//
//  Search.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/24/25.
//

import SwiftUI

struct Search: View {
    @StateObject var model = SearchModel()
    @Binding var server: MPDServer
    @State private var searchText: String = ""
    @Binding var isShowingSheet: Bool
    @Environment(\.isSearching) var isSearching

    var body: some View {
        HStack(alignment: .top) {
            Text("Search")
                .font(.largeTitle)
                .fontWeight(.bold)
                .padding(.leading)
            Spacer()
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
        NavigationStack {
            List {
                Section(header: Text("Artists")) {
                    ForEach(model.artists, id: \.id) { artist in
                        NavigationLink(destination: ArtistAlbums(artist, server: server)) {
                            ArtistCell(artist)
                        }
                    }
                }
                .onChange(of: isSearching) {
                    print("Searching: \(isSearching)")
                    if !isSearching {
                        model.clear()
                    }
                }
                Section(header: Text("Albums")) {
                    ForEach(model.albums, id: \.id) { album in
                        NavigationLink(destination: Songs(artist: Artist(id: UUID(), name: album.artist, tags: []), album: album, server: server)) {
                            AlbumCell(album)
                        }
                    }
                }
                Section(header: Text("Songs")) {
                    ForEach(model.songs, id: \.id) { song in
                        SongSearchCell(song)
                        .contextMenu {
                            Button {
                                let client = AddSongsToQueue(host: self.server.host, port: self.server.port)
                                client.addSongs(songs: [song])

                            } label: {
                                Label("Add to Queue", systemImage: "checklist.checked")
                            }
                            Button {
                            } label: {
                                Label("Add to Playlist", systemImage: "music.note.list")
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search Library")
            .onSubmit(of: .search) {
                model.search(term: searchText)
            }
            .onAppear {
                model.setServer(server: server)
            }
            .onChange(of: server) {
                model.setServer(server: server)
            }
        }
    }
    
    private func showConnectionsSheet() {
        isShowingSheet = true
    }
}

class SearchModel: ObservableObject, SearchListener {
    @Published var songs: [Song] = []
    @Published var artists: [Artist] = []
    @Published var albums: [Album] = []
    var term: String = ""
    
    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func clear() {
        songs.removeAll()
        artists.removeAll()
        albums.removeAll()
    }

    func search(term: String) {
        self.clear()
        self.term = term
        let client = SearchDB(host: self.server?.host ?? "127.0.0.1", port: self.server?.port ?? 6600)
        client.search(listener: self, query: term)
    }
    
    func onResult(_ songs: [Song]) {
        let termlower = term.lowercased()
        Task { @MainActor in
            var artistCheck: [String] = []
            var albumCheck: [String] = []
            for song in songs {
                if !artistCheck.contains(song.artist) {
                    artistCheck.append(song.artist)
                    if song.artist.lowercased().contains(termlower) {
                        let artist = Artist(id: UUID(), name: song.artist, tags: [])
                        artists.append(artist)
                    }
                }
                if !albumCheck.contains(song.album) {
                    albumCheck.append(song.album)
                    if song.album.lowercased().contains(termlower) {
                        let album = Album(id: UUID(), name: song.album, artist: song.artist)
                        albums.append(album)
                    }
                }
                if song.title.lowercased().contains(termlower) {
                    self.songs.append(song)
                }
            }
        }
    }
    
    func onError(_ error: String) {
        ErrorModel.shared.showError(error)
    }
}

