//
//  GenreAlbums.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 6/29/25.
//

import SwiftUI

struct GenreAlbums: View {
    @State private var searchQuery: String = ""
    @State var searchResults: [Album] = []
    let genre: Genre
    let server: MPDServer

    init(_ genre: Genre, server: MPDServer) {
        self.genre = genre
        self.server = server
    }
    
    var isSearching: Bool {
        return !searchQuery.isEmpty
    }

    private func fetchSearchResults(for query: String) {
        searchResults = self.genre.albums.filter { album in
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
                Text("Total: \(self.genre.albums.count)").padding([.trailing])
            }
            List {
                if isSearching {
                    ForEach(searchResults) { album in
                        NavigationLink(destination: Songs(artist: Artist(id: UUID(), name: album.artist, tags: []), album: album, server: server)) {
                            AlbumCell(album)
                        }
                    }
                } else {
                    ForEach(self.genre.albums) { album in
                        NavigationLink(destination: GenreSongs(server: server, genre: self.genre)) {
                            AlbumCell(album)
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
    }
}
