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
import Foundation

struct Albums: View {
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool
    
    @EnvironmentObject var albumsModel: AlbumsModel

    @State private var searchQuery: String = ""
    @State var searchResults: [Album] = []
    @FocusState private var isSearchFocused: Bool
    @State private var path = NavigationPath()

    var isSearching: Bool {
        return !searchQuery.isEmpty
    }
    
    private var displayedAlbums: [Album] {
        isSearching ? searchResults : albumsModel.albums
    }

    private func fetchSearchResults(for query: String) {
        withAnimation(.easeInOut(duration: 0.3)) {
            searchResults = albumsModel.albums.filter { album in
                album.name.localizedCaseInsensitiveContains(query) ||
                album.artist.localizedCaseInsensitiveContains(query)
            }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                // Enhanced Header
                VStack(spacing: 16) {
                    HStack {
                        Image(systemName: "rectangle.stack")
                            .font(.title2)
                            .foregroundStyle(.secondary)                        
                        Text("Albums")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundStyle(.primary)
                        
                        Spacer()
                        
                        // Album count with styling
                        Text("\(isSearching ? searchResults.count : albumsModel.albums.count)")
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
                            
                            TextField("Search albums...", text: $searchQuery)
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

                    // Search Results Indicator
                    if isSearching {
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            
                            Text("Found \(searchResults.count) albums")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.bottom, 12)
                
                if displayedAlbums.isEmpty {
                    emptyStateView
                } else {
                    // Enhanced List
                    List {
                        if isSearching {
                            ForEach(searchResults) { album in
                                NavigationLink(destination: Songs(
                                    artist: Artist(id: UUID(), name: album.artist, tags: [], albumCount: 0),
                                    album: album,
                                    server: server,
                                    connectionPool: connectionPool
                                )) {
                                    EnhancedAlbumCell(album: album, artwork: loadAlbumArt(album: album), searchQuery: searchQuery)
                                }
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                            }
                        } else {
                            ForEach(albumsModel.albums) { album in
                                NavigationLink(destination: Songs(
                                    artist: Artist(id: UUID(), name: album.artist, tags: [], albumCount: 0),
                                    album: album,
                                    server: server,
                                    connectionPool: connectionPool
                                )) {
                                    EnhancedAlbumCell(album: album, artwork: loadAlbumArt(album: album))
                                }
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
        }
        .onChange(of: isSearchFocused) { _, newValue in
            withAnimation(.easeInOut(duration: 0.2)) {
                isSearchFocused = newValue
            }
        }
        .refreshable {
            await albumsModel.fetchAlbums()
        }
        .onAppear {
            if albumsModel.albums.isEmpty {
                Task {
                    await albumsModel.fetchAlbums()
                }
            }
        }
        .onChange(of: server) {
            path = NavigationPath()
            albumsModel.setServer(server: self.server)
            albumsModel.setConnectionPool(connectionPool: self.connectionPool)
            Task {
                await albumsModel.fetchAlbums()
            }
        }
    }
    
    @ViewBuilder
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: isSearching ? "magnifyingglass" : "person.2")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text(isSearching ? "No Results Found" : "No Albums")
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                
                Text(isSearching ? "Try adjusting your search terms" : "Connect to your music library to see albums")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            if !isSearching {
                Button("Refresh") {
                    Task {
                        await albumsModel.fetchAlbums()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }

    private func clearSearch() {
        searchQuery = ""
        searchResults = []
        isSearchFocused = false
    }
}

struct EnhancedAlbumCell: View {
    let album: Album
    let artwork: Image?
    let searchQuery: String?
    
    init(album: Album, artwork: Image?, searchQuery: String? = nil) {
        self.album = album
        self.searchQuery = searchQuery
        self.artwork = artwork
    }
    
    var body: some View {
        HStack(spacing: 16) {
            // Album Artwork Placeholder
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
            VStack(alignment: .leading, spacing: 4) {
                // Album Name
                Text(album.name)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                
                // Artist Name
                Text(album.artist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                
            }
            
            Spacer()
            
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.regularMaterial)
        )
    }
}

class AlbumsModel: ObservableObject, AlbumsListener {
    @Published var albums: [Album] = []
    @Published var isLoading: Bool = false

    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func fetchAlbums() async {
        guard let connectionPool = connectionPool else {
            await ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }

        await MainActor.run {
            self.isLoading = true
        }
        
        let client = GetAllAlbumsHandler(connectionPool: connectionPool)
        client.getAllAlbums(listener: self)
    }
    
    func onAlbumsReceived(_ albums: [Album]) {
        Task { @MainActor in
            withAnimation(.easeInOut(duration: 0.3)) {
                self.albums = albums
                self.isLoading = false
            }
        }
    }
    
    func onArtistsReceived(_ artists: [Artist]) {
        for artist in artists {
            print("Artist: \(artist.name) Album Count: \(artist.albumCount)")
        }
    }

    func onError(_ error: String) {
        Task { @MainActor in
            self.isLoading = false
            ErrorModel.shared.showError(error)
        }
    }
}
