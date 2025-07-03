//
//  PlayListSheet.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 6/14/25.
//

import SwiftUI

struct PlaylistSheet: View {
    @StateObject private var playlistsModel = PlaylistsModel()
    @Environment(\.dismiss) private var dismiss
    @State private var name: String = ""
    @State private var searchQuery: String = ""
    @State var searchResults: [Playlist] = []
    @State private var createDisabled = true
    @Binding var selectedSongs: [Song]

    let server: MPDServer

    var isSearching: Bool {
        return !searchQuery.isEmpty
    }

    private func fetchSearchResults(for query: String) {
        searchResults = playlistsModel.playlists.filter {
            $0.name.contains(query)
        }
    }

    var body: some View {
        VStack {
            Text("Select or Create New Playlist")
                .font(.largeTitle)
                .padding(.vertical)
            HStack {
                Spacer()
                Text("Playlist Name")
                TextField("Name", text: $name)
                    .onChange(of: name) {
                        name.isEmpty ? (createDisabled = true) : (createDisabled = false)
                    }
                Spacer()
            }
            HStack {
                Button {
                    let client = AddSongsToPlaylist(host: self.server.host, port: self.server.port)
                    Task {
                        client.addSongs(songs: self.selectedSongs, playlist: self.name)
                    }
                    dismiss()
                } label: {
                    Label("Create", systemImage: "plus.circle")
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                .disabled(createDisabled)
                Button {
                    dismiss()
                } label: {
                    Label("Cancel", systemImage: "return")
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding()
            HStack {
                TextField("Search Playlists", text: $searchQuery)
                    .controlSize(.large)
                    .onChange(of: searchQuery) {
                        self.fetchSearchResults(for: searchQuery)
                    }
                    .textFieldStyle(.roundedBorder)
                    .padding([.leading])
                    .modifier(ClearButton(text: $searchQuery))
                Text("Total: \(playlistsModel.playlists.count)").padding([.trailing])
            }
            List {
                if isSearching {
                    ForEach(searchResults) { playlist in
                        Text(playlist.name)
                            .onTapGesture {
                                let client = AddSongsToPlaylist(host: self.server.host, port: self.server.port)
                                Task {
                                    client.addSongs(songs: self.selectedSongs, playlist: playlist.name)
                                }
                                dismiss()
                            }
                    }
                } else {
                    ForEach(playlistsModel.playlists) { playlist in
                        Text(playlist.name)
                            .onTapGesture {
                                let client = AddSongsToPlaylist(host: self.server.host, port: self.server.port)
                                Task {
                                    client.addSongs(songs: self.selectedSongs, playlist: playlist.name)
                                }
                                dismiss()
                            }
                    }
                }
            }
        }
        .onAppear {
            playlistsModel.setServer(server: server)

            Task {
                await playlistsModel.fetchPlaylists()
            }
        }
    }
}
