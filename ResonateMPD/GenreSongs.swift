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

struct GenreSongs: View {
    @StateObject private var model = GenreSongsModel()
    @State var isShowingPlaylistSheet = false
    @State var selectedSongs: [Song]
    @State private var path = NavigationPath()

    let server: MPDServer
    let connectionPool: MPDConnectionPool

    let genre: Genre
    
    @State private var searchQuery: String = ""
    @State private var searchResults: [Song] = []
    @FocusState private var isSearchFocused: Bool
    
    private var isSearching: Bool {
        !searchQuery.isEmpty
    }
    
    private var genreCount: Int {
        isSearching ? searchResults.count : model.songs.count
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                searchHeader

                if model.songs.isEmpty {
                    VStack(spacing: 20) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text("Loading songs...")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if isSearching {
                                ForEach(searchResults) { song in
                                    GenreSongRowView(
                                        song: song,
                                        server: server,
                                        connectionPool: connectionPool,
                                        onMenuTap: {
                                            let client = AddSongsToQueueHandler(connectionPool: connectionPool)
                                            client.addSongs(songs: [song])
                                        },
                                        isShowingPlaylistSheet: $isShowingPlaylistSheet,
                                        selectedSongs: $selectedSongs
                                    )
                                    .transition(.asymmetric(
                                        insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)
                                    ))
                                }
                            } else {
                                ForEach(model.songs) { song in
                                    GenreSongRowView(
                                        song: song,
                                        server: server,
                                        connectionPool: connectionPool,
                                        onMenuTap: { /* Handle menu action */ },
                                        isShowingPlaylistSheet: $isShowingPlaylistSheet,
                                        selectedSongs: $selectedSongs
                                    )
                                    .transition(.asymmetric(
                                        insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)
                                    ))
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    }
                }
            }
        }
        .sheet(isPresented: $isShowingPlaylistSheet) {
            PlaylistSheet(selectedSongs: self.$selectedSongs, server: self.server, connectionPool: self.connectionPool)
                .presentationDragIndicator(.visible)
        }
        .onAppear {
            model.setServer(server: server)
            model.setConnectionPool(connectionPool: connectionPool)
            Task {
                await model.fetchSongs(genre: genre)
            }
        }
        .onChange(of: server) {
            path = NavigationPath()
        }
    }
    
    private var searchHeader: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "opticaldisc")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                
                Text("\(genre.name)")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundStyle(.primary)
                
                Spacer()
                
                Text("\(isSearching ? searchResults.count : model.songs.count)")
                    .font(.title3)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(.regularMaterial)
                    )
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            HStack(spacing: 12) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                        .font(.system(size: 16, weight: .medium))
                    
                    TextField("Search genre songs...", text: $searchQuery)
                        .focused($isSearchFocused)
                        .textFieldStyle(.plain)
                        .font(.system(size: 16))
                        .onChange(of: searchQuery) {
                            fetchSearchResults(for: searchQuery)
                        }
                    
                    if !searchQuery.isEmpty {
                        Button(action: clearSearch) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                                .font(.system(size: 16, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .transition(.opacity.combined(with: .scale))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color(.systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(isSearchFocused ? Color.accentColor : Color(.separator), lineWidth: 1)
                )
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 12)
        .background(Color(.systemGroupedBackground))
    }

    private func fetchSearchResults(for query: String) {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if trimmedQuery.isEmpty {
            searchResults = []
        } else {
            print(trimmedQuery)
            searchResults = model.songs.filter {
                $0.title.localizedCaseInsensitiveContains(trimmedQuery)
            }
        }
    }
    
    private func clearSearch() {
        searchQuery = ""
        searchResults = []
        isSearchFocused = false
    }
}

struct GenreSongRowView: View {
    let song: Song
    let server: MPDServer
    let connectionPool: MPDConnectionPool
    let onMenuTap: () -> Void
    @State private var isPressed = false

    @Binding var isShowingPlaylistSheet: Bool
    @Binding var selectedSongs: [Song]

    var body: some View {
        HStack(spacing: 16) {
            // Album artwork
            AlbumArtworkView(song: song, artwork: loadAlbumArtForSong(song: song))
            
            // Song information
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(song.artist)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Text(song.album)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // Menu button
            Button(action: onMenuTap) {
                Image(systemName: "ellipsis")
                    .font(.title2)
                    .foregroundColor(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(ScaleButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(UIColor.secondarySystemBackground))
                .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 1)
        )
        .scaleEffect(isPressed ? 0.98 : 1.0)
        .animation(.easeInOut(duration: 0.1), value: isPressed)
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.1)) {
                isPressed.toggle()
            }
            let client = AddSongsToQueueHandler(connectionPool: connectionPool)
            client.addSongs(songs: [song])

            // Reset after animation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(.easeInOut(duration: 0.1)) {
                    isPressed = false
                }
            }
        }
        .onLongPressGesture(minimumDuration: 0) { 
            // Handle press state for visual feedback
        } onPressingChanged: { pressing in
            isPressed = pressing
        }
        .contextMenu {
            Button(action: {
                let client = AddSongsToQueueHandler(connectionPool: connectionPool)
                client.addSongs(songs: [song], autoplay: true)
            }) {
                Label("Play Now", systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            
            Button(action: {
                let client = AddSongsToQueueHandler(connectionPool: self.connectionPool)
                client.addSongs(songs: [song])
            }) {
                Label("Add to Queue", systemImage: "plus")
            }
            
            Divider()
            
            Button(action: {
                playlistSelected(song: song)
            }) {
                Label("Add to Playlist", systemImage: "music.note.list")
            }            
        }
    }
    
    private func playlistSelected(song: Song) {
        selectedSongs = []
        selectedSongs.append(song)
        isShowingPlaylistSheet = true
    }
}

struct AlbumArtworkView: View {
    let song: Song
    let artwork: Image?

    var body: some View {
        if let image = artwork {
            VStack {
                Spacer()
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 75, height: 75)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Spacer()
            }
        } else {
            VStack {
                Spacer()
                Image("cd-large")
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 75, height: 75)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Spacer()
            }
        }
    }
}

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.5 : 1.0)
            .animation(.easeInOut(duration: 0.5), value: configuration.isPressed)
    }
}

class GenreSongsModel: ObservableObject, SongsListener {
    @Published var songs: [Song] = []
    @Published var isLoading = false

    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func fetchSongs(genre: Genre) async {
        /*
        guard let server = server else {
            await ErrorModel.shared.showError("MPD Server not set")
            return
        }
         */
        guard let connectionPool = connectionPool else {
            await ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }

        await MainActor.run {
            isLoading = true
        }
        
        //let client = GetSongsForGenre(host: server.host, port: server.port)
        let client = GetSongsForGenreHandler(connectionPool: connectionPool)
        client.getSongsForGenre(genre: genre, listener: self)
    }
    
    func onSongsReceived(_ songs: [Song]) {
        Task { @MainActor in
            withAnimation(.easeInOut(duration: 0.5)) {
                self.songs = songs
                self.isLoading = false
            }
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            self.isLoading = false
            ErrorModel.shared.showError(error)
        }
    }
}
