//
//  ArtistAlbums.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/3/25.
//

import SwiftUI
import Foundation

struct ArtistAlbums: View {
    @StateObject var model = ArtistAlbumsModel()

    @State private var searchQuery: String = ""
    @State var searchResults: [Album] = []
    let server: MPDServer
    let artist: Artist

    init(_ artist: Artist, server: MPDServer) {
        self.artist = artist
        self.server = server
    }
    
    var isSearching: Bool {
        return !searchQuery.isEmpty
    }

    private func fetchSearchResults(for query: String) {
        searchResults = model.albums.filter { album in
            album.name.contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            HStack {
                TextField("Search Albums", text: $searchQuery)
                    .controlSize(.large)
                    .onChange(of: searchQuery) {
                        self.fetchSearchResults(for: searchQuery)
                    }
                    .textFieldStyle(.roundedBorder)
                    .padding([.leading])
                    .modifier(ClearButton(text: $searchQuery))
                Text("Total: \(model.albums.count)").padding([.trailing])
            }
            List {
                if isSearching {
                    ForEach(searchResults) { album in
                        NavigationLink(destination: Songs(artist: artist, album: album, server: server)) {
                            AlbumCell(album)
                        }
                    }
                } else {
                    ForEach(model.albums) { album in
                        NavigationLink(destination: Songs(artist: artist, album: album, server: server)) {
                            AlbumCell(album)
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
        .onAppear {
            model.setServer(server: server)
            Task {
                await model.fetchAlbums(artist: artist)
            }
        }
    }
}

class ArtistAlbumsModel: ObservableObject, AlbumsListener {
    @Published var albums: [Album] = []

    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func fetchAlbums(artist: Artist) async {
        let client = GetAlbumsForArtistClient(host: self.server?.host ?? "127.0.0.1", port: self.server?.port ?? 6600)
        client.getAlbumsForArtists(artist: artist, listener: self)
    }
    
    func onAlbumsReceived(_ albums: [Album]) {
        Task { @MainActor in
            self.albums = albums
        }
    }
    
    func onError(_ error: String) {
        ErrorModel.shared.showError(error)
    }
}
