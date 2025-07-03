//
//  Albums.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 4/27/25.
//

import SwiftUI
import Foundation

struct Albums: View {
    @Binding var server: MPDServer
    @EnvironmentObject var albumsModel: AlbumsModel

    @State private var searchQuery: String = ""
    @State var searchResults: [Album] = []

    var isSearching: Bool {
        return !searchQuery.isEmpty
    }

    private func fetchSearchResults(for query: String) {
        searchResults = albumsModel.albums.filter { album in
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
                Text("Total: \(albumsModel.albums.count)").padding([.trailing])
            }
            List {
                if isSearching {
                    ForEach(searchResults) { album in
                        NavigationLink(destination: Songs(artist: Artist(id: UUID(), name: album.artist, tags: []), album: album, server: server)) {
                            AlbumCell(album)
                        }
                    }
                } else {
                    ForEach(albumsModel.albums) { album in
                        NavigationLink(destination: Songs(artist: Artist(id: UUID(), name: album.artist, tags: []), album: album, server: server)) {
                            AlbumCell(album)
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
    }
}

class AlbumsModel: ObservableObject, AlbumsListener {
    @Published var albums: [Album] = []

    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func fetchAlbums() async {
        let client = GetAllAlbumsClient(host: self.server?.host ?? "127.0.0.1", port: self.server?.port ?? 6600)
        client.getAllAlbums(listener: self)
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
