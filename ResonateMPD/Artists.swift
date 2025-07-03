//
//  Artists.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 4/20/25.
//

import SwiftUI
import Foundation

struct Artists: View {
    @Binding var server: MPDServer
    @EnvironmentObject var artistsModel: ArtistsModel

    @State private var searchQuery: String = ""
    @State var searchResults: [Artist] = []
    
    var isSearching: Bool {
        return !searchQuery.isEmpty
    }

    private func fetchSearchResults(for query: String) {
        searchResults = artistsModel.artists.filter {
            $0.name.contains(query)
        }
    }
    
    var body: some View {
        NavigationStack {
            HStack {
                TextField("Search Artists", text: $searchQuery)
                    .controlSize(.large)
                    .onChange(of: searchQuery) {
                        self.fetchSearchResults(for: searchQuery)
                    }
                    .textFieldStyle(.roundedBorder)
                    .padding([.leading])
                    .modifier(ClearButton(text: $searchQuery))
                Text("Total: \(artistsModel.artists.count)").padding([.trailing])
            }
            List {
                if isSearching {
                    ForEach(searchResults) { artist in
                        NavigationLink(destination: ArtistAlbums(artist, server: server)) {
                            ArtistCell(artist)
                        }
                    }
                } else {
                    ForEach(artistsModel.artists) { artist in
                        NavigationLink(destination: ArtistAlbums(artist, server: server)) {
                            ArtistCell(artist)
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
    }
}

class ArtistsModel: ObservableObject, ArtistsListener {
    @Published var artists: [Artist] = []
    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func fetchArtists() async {
        let client = GetAllArtistsClient(host: self.server?.host ?? "127.0.0.1", port: self.server?.port ?? 6600)
        client.getAllArtists(listener: self)
    }
    
    func onArtistsReceived(_ artists: [Artist]) {
        Task { @MainActor in
            self.artists = artists
        }
    }
    
    func onError(_ error: String) {
        ErrorModel.shared.showError(error)
    }
}
