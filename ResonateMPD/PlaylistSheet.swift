/*
* The MIT License (MIT)
*
* Copyright (c) 2026 Richard Backhouse
*
* Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"),
* to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense,
* and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
*
* The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
*
* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
* FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
* LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
* DEALINGS IN THE SOFTWARE.
*/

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
    let connectionPool: MPDConnectionPool

    var isSearching: Bool {
        return !searchQuery.isEmpty
    }

    private func fetchSearchResults(for query: String) {
        searchResults = playlistsModel.playlists.filter {
            $0.name.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // Header Section
                VStack(spacing: 16) {
                    HStack {
                        Image(systemName: "music.note.list")
                            .font(.title2)
                            .foregroundColor(.accentColor)
                        Text("Add to Playlist")
                            .font(.title2)
                            .fontWeight(.semibold)
                        Spacer()
                    }
                    .padding(.horizontal)
                    
                    Text("\(selectedSongs.count) song\(selectedSongs.count == 1 ? "" : "s") selected")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                }
                .padding(.top, 10)
                
                // Create New Playlist Section
                VStack(spacing: 16) {
                    HStack {
                        Label("Create New Playlist", systemImage: "plus.circle.fill")
                            .font(.headline)
                            .foregroundColor(.accentColor)
                        Spacer()
                    }
                    .padding(.horizontal)
                    
                    VStack(spacing: 12) {
                        TextField("Enter playlist name", text: $name)
                            .textFieldStyle(.roundedBorder)
                            .font(.body)
                            .onChange(of: name) {
                                createDisabled = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            }
                            .padding(.horizontal)
                        
                        HStack(spacing: 12) {
                            Button {
                                let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                                //let client = AddSongsToPlaylist(host: self.server.host, port: self.server.port)
                                let client = AddSongsToPlaylistHandler(connectionPool: connectionPool)
                                Task {
                                    client.addSongs(songs: self.selectedSongs, playlist: trimmedName)
                                }
                                dismiss()
                            } label: {
                                Label("Create Playlist", systemImage: "plus.circle.fill")
                                    .font(.body)
                                    .fontWeight(.medium)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(createDisabled)
                            
                            Button {
                                dismiss()
                            } label: {
                                Label("Cancel", systemImage: "xmark.circle")
                                    .font(.body)
                                    .fontWeight(.medium)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.horizontal)
                    }
                }
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.systemGray6))
                )
                .padding(.horizontal)
                
                // Existing Playlists Section
                VStack(spacing: 16) {
                    HStack {
                        Label("Existing Playlists", systemImage: "list.bullet.rectangle")
                            .font(.headline)
                            .foregroundColor(.accentColor)
                        Spacer()
                        Text("\(playlistsModel.playlists.count) total")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color(.systemGray5))
                            )
                    }
                    .padding(.horizontal)
                    
                    // Search Bar
                    HStack {
                        TextField("Search playlists...", text: $searchQuery)
                            .textFieldStyle(.roundedBorder)
                            .onChange(of: searchQuery) {
                                self.fetchSearchResults(for: searchQuery)
                            }
                            .modifier(ClearButton(text: $searchQuery))
                    }
                    .padding(.horizontal)
                    
                    // Playlist List
                    List {
                        let displayedPlaylists = isSearching ? searchResults : playlistsModel.playlists
                        
                        if displayedPlaylists.isEmpty {
                            HStack {
                                Spacer()
                                VStack(spacing: 8) {
                                    Image(systemName: isSearching ? "magnifyingglass" : "music.note.list")
                                        .font(.title2)
                                        .foregroundColor(.secondary)
                                    Text(isSearching ? "No playlists found" : "No playlists available")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                                .padding(.vertical, 32)
                                Spacer()
                            }
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        } else {
                            ForEach(displayedPlaylists) { playlist in
                                PlaylistRow(playlist: playlist) {
                                    let client = AddSongsToPlaylistHandler(connectionPool: connectionPool)
                                    //let client = AddSongsToPlaylist(host: self.server.host, port: self.server.port)
                                    Task {
                                        client.addSongs(songs: self.selectedSongs, playlist: playlist.name)
                                    }
                                    dismiss()
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
                
                Spacer()
            }
            .navigationBarHidden(true)
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
        }
        .onAppear {
            playlistsModel.setServer(server: server)
            playlistsModel.setConnectionPool(connectionPool: connectionPool)
            Task {
                await playlistsModel.fetchPlaylists()
            }
        }
    }
}

struct PlaylistRow: View {
    let playlist: Playlist
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: "music.note.list")
                    .font(.title3)
                    .foregroundColor(.accentColor)
                    .frame(width: 24, height: 24)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(playlist.name)
                        .font(.body)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.leading)
                    
                    // You can add more playlist details here if available
                    // Text("Songs: \(playlist.songCount)")
                    //     .font(.caption)
                    //     .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "plus.circle")
                    .font(.title3)
                    .foregroundColor(.accentColor)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
