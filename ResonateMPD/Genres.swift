//
//  Genres.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 4/27/25.
//

import SwiftUI

struct Genres: View {
    @Binding var server: MPDServer
    @EnvironmentObject var genresModel: GenresModel

    @State private var searchQuery: String = ""
    @State var searchResults: [Genre] = []
    
    var isSearching: Bool {
        return !searchQuery.isEmpty
    }

    private func fetchSearchResults(for query: String) {
        searchResults = genresModel.genres.filter {
            $0.name.contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            HStack {
                TextField("Search Genres", text: $searchQuery)
                    .controlSize(.large)
                    .onChange(of: searchQuery) {
                        self.fetchSearchResults(for: searchQuery)
                    }
                    .textFieldStyle(.roundedBorder)
                    .padding([.leading])
                    .modifier(ClearButton(text: $searchQuery))
                Text("Total: \(genresModel.genres.count)").padding([.trailing])
            }
            List {
                if isSearching {
                    ForEach(searchResults) { genre in
                        MusicItemCell(
                            title: genre.name,
                            subtitle: "",
                            showEllipsis: true,
                            artwork:nil,
                            showArtwork: false
                        )
                        .contextMenu {
                            NavigationLink(destination: GenreAlbums(genre, server: server)) {
                                Button {
                                } label: {
                                    Label("Albums", systemImage: "rectangle.stack")
                                }
                            }
                            Button {
                            } label: {
                                Label("Songs", systemImage: "music.note")
                            }
                        }
                    }
                } else {
                    ForEach(genresModel.genres) { genre in
                        MusicItemCell(
                            title: genre.name,
                            subtitle: "",
                            showEllipsis: true,
                            artwork:nil,
                            showArtwork: false
                        )
                        .contextMenu {
                            NavigationLink(destination: GenreAlbums(genre, server: server)) {
                                Button {
                                } label: {
                                    Label("Albums", systemImage: "rectangle.stack")
                                }
                            }
                            NavigationLink(destination: GenreSongs(server: server, genre: genre)) {
                                Button {
                                } label: {
                                    Label("Songs", systemImage: "music.note")
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
    }
}

class GenresModel: ObservableObject, GenresListener {
    @Published var genres: [Genre] = []
    var server: MPDServer? = nil

    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func fetchAGenres() async {
        let client = GetAllGenres(host: self.server?.host ?? "127.0.0.1", port: self.server?.port ?? 6600)
        client.getGenres(listener: self)
    }
    
    func onGenres(genres: [Genre]) {
        Task { @MainActor in
            self.genres = genres
        }
    }
    
    func onError(_ error: String) {
        ErrorModel.shared.showError(error)
    }
}
