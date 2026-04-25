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

struct Search: View {
    @StateObject var model = SearchModel()
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @Binding var isShowingSheet: Bool
    @State private var searchText: String = ""
    @State private var showingResults = false

    var body: some View {
        SubSearch(server: $server, connectionPool: $connectionPool, searchText: $searchText, isShowingSheet: $isShowingSheet, showingResults: $showingResults, selectedSongs: []).environmentObject(model)
            .searchable(text: $searchText, prompt: "Search your music library...")
            .onSubmit(of: .search) {
                withAnimation(.easeInOut(duration: 0.3)) {
                    showingResults = true
                    model.search(term: searchText)
                }
            }
            .onAppear {
                model.setServer(server: server)
                model.setConnectionPool(connectionPool: connectionPool)
            }
            .onChange(of: server) {
                searchText = ""
                model.albums.removeAll()
                model.songs.removeAll()
                model.artists.removeAll()
                model.setServer(server: server)
                model.setConnectionPool(connectionPool: connectionPool)
            }
    }
}

struct SubSearch: View {
    @EnvironmentObject var model: SearchModel
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @Binding var searchText: String
    @Binding var isShowingSheet: Bool
    @Environment(\.isSearching) var isSearching
    @Binding var showingResults: Bool
    @State var isShowingPlaylistSheet = false
    @State var selectedSongs: [Song]
    @State private var path = NavigationPath()

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                // Header with enhanced styling
                headerView
                
                // Search content
                NavigationStack(path: $path) {
                    ZStack {
                        // Background gradient
                        LinearGradient(
                            gradient: Gradient(colors: [Color(.systemBackground), Color(.systemGray6)]),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .ignoresSafeArea()
                        
                        if model.isEmpty && !searchText.isEmpty && !isSearching {
                            // Empty state
                            emptyStateView
                        } else if model.isEmpty && searchText.isEmpty {
                            // Initial state
                            initialStateView
                        } else {
                            // Results
                            searchResultsList
                        }
                    }
                    .onChange(of: isSearching) {
                        if !isSearching && searchText.isEmpty {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                showingResults = false
                                model.clear()
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $isShowingPlaylistSheet) {
            PlaylistSheet(selectedSongs: self.$selectedSongs, server: self.server, connectionPool: self.connectionPool)
                .presentationDragIndicator(.visible)
        }
        .onChange(of: server) {
            path = NavigationPath()
        }
    }
    
    private var headerView: some View {
        ZStack {
            // Gradient background
            LinearGradient(
                gradient: Gradient(colors: [
                    Color.blue.opacity(0.8),
                    Color.purple.opacity(0.6),
                    Color.clear
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(height: 75)
            
            // Header content
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Search")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    
                    if !server.host.isEmpty {
                        Text("Connected to \(server.host):\(server.port)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                
                Spacer()
                
                connectionButton
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
    }
    
    // MARK: - Connection Button
    private var connectionButton: some View {
        Button(action: showConnectionsSheet) {
            Image(systemName: "app.connected.to.app.below.fill")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [.blue, .purple],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .shadow(color: .blue.opacity(0.3), radius: 8, x: 0, y: 4)
                )
        }
        .buttonStyle(.plain)
        .scaleEffect(1.0)
        .animation(.easeInOut(duration: 0.1), value: false)
    }
    
    private var initialStateView: some View {
        VStack(spacing: 24) {
            Spacer()
            
            Image(systemName: "magnifyingglass.circle.fill")
                .font(.system(size: 80))
                .foregroundStyle(.blue.gradient)
            
            VStack(spacing: 8) {
                Text("Discover Your Music")
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                
                Text("Search for artists, albums, and songs\nin your music library")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            Spacer()
        }
        .padding()
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Spacer()
            
            Image(systemName: "music.note.list")
                .font(.system(size: 60))
                .foregroundStyle(.gray.opacity(0.6))
            
            VStack(spacing: 8) {
                Text("No Results Found")
                    .font(.title3)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                
                Text("Try searching with different keywords")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            
            Spacer()
        }
        .padding()
    }
    
    private var searchResultsList: some View {
        List {
            if !model.artists.isEmpty {
                Section {
                    ForEach(model.artists, id: \.id) { artist in
                        NavigationLink(destination: ArtistAlbums(artist, server: server, connectionPool: connectionPool)) {
                            ArtistCell(artist)
                                .padding(.vertical, 4)
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                    }
                } header: {
                    sectionHeader(title: "Artists", count: model.artists.count, icon: "person.circle.fill")
                }
            }
            
            if !model.albums.isEmpty {
                Section {
                    ForEach(model.albums, id: \.id) { album in
                        NavigationLink(destination: Songs(artist: Artist(id: UUID(), name: album.artist, tags: [], albumCount: 0), album: album, server: server, connectionPool: connectionPool)) {
                            AlbumCell(album)
                                .padding(.vertical, 4)
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                    }
                } header: {
                    sectionHeader(title: "Albums", count: model.albums.count, icon: "opticaldisc.fill")
                }
            }
            
            if !model.songs.isEmpty {
                Section {
                    ForEach(model.songs, id: \.id) { song in
                        SongSearchCell(song, connectionPool: self.connectionPool)
                            .padding(.vertical, 4)
                            .contextMenu {
                                Button {
                                    let client = AddSongsToQueueHandler(connectionPool: connectionPool)
                                    client.addSongs(songs: [song], autoplay: true)
                                } label: {
                                    Label("Play Now", systemImage: "play.circle.fill")
                                }

                                Button {
                                    let client = AddSongsToQueueHandler(connectionPool: connectionPool)
                                    client.addSongs(songs: [song])
                                } label: {
                                    Label("Add to Queue", systemImage: "plus.circle.fill")
                                }
                                
                                Button {
                                    playlistSelected(song: song)
                                } label: {
                                    Label("Add to Playlist", systemImage: "music.note.list")
                                }
                            }
                    }
                } header: {
                    sectionHeader(title: "Songs", count: model.songs.count, icon: "music.note")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }
    
    private func playlistSelected(song: Song) {
        selectedSongs = []
        selectedSongs.append(song)
        isShowingPlaylistSheet = true
    }

    
    private func sectionHeader(title: String, count: Int, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.blue)
            
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
            
            Spacer()
            
            Text("\(count)")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.1))
                .clipShape(Capsule())
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .textCase(nil)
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
    
    var isEmpty: Bool {
        songs.isEmpty && artists.isEmpty && albums.isEmpty
    }
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func clear() {
        DispatchQueue.main.async {
            self.songs.removeAll()
            self.artists.removeAll()
            self.albums.removeAll()
        }
    }

    @MainActor func search(term: String) {
        /*
        guard let server = server else {
            ErrorModel.shared.showError("MPD Server not set")
            return
        }
         */
        guard let connectionPool = connectionPool else {
            ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }

        self.clear()
        self.term = term
        //let client = SearchDB(host: server.host, port: server.port)
        let client = SearchDBHandler(connectionPool: connectionPool)
        client.search(listener: self, query: term)
    }
    
    func onResult(_ songs: [Song]) {
        let termlower = term.lowercased()
        Task { @MainActor in
            var artistCheck: [String] = []
            var albumCheck: [String] = []
            
            // Sort songs by relevance (exact matches first, then contains)
            let sortedSongs = songs.sorted { song1, song2 in
                let title1Lower = song1.title.lowercased()
                let title2Lower = song2.title.lowercased()
                
                let exact1 = title1Lower == termlower
                let exact2 = title2Lower == termlower
                
                if exact1 && !exact2 { return true }
                if exact2 && !exact1 { return false }
                
                return title1Lower.hasPrefix(termlower) && !title2Lower.hasPrefix(termlower)
            }
            
            for song in sortedSongs {
                if !artistCheck.contains(song.artist) {
                    artistCheck.append(song.artist)
                    if song.artist.lowercased().contains(termlower) {
                        let artist = Artist(id: UUID(), name: song.artist, tags: [], albumCount: 0)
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
            
            // Sort artists and albums alphabetically
            artists.sort { $0.name < $1.name }
            albums.sort { $0.name < $1.name }
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            ErrorModel.shared.showError(error)
        }
    }
}
