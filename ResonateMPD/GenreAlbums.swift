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

struct GenreAlbums: View {
    @State private var searchQuery: String = ""
    @State private var searchResults: [Album] = []
    @FocusState private var isSearchFocused: Bool
    @State private var path = NavigationPath()

    let genre: Genre
    let server: MPDServer
    let connectionPool: MPDConnectionPool

    init(_ genre: Genre, server: MPDServer, connectionPool: MPDConnectionPool) {
        self.genre = genre
        self.server = server
        self.connectionPool = connectionPool
    }
    
    private var isSearching: Bool {
        !searchQuery.isEmpty
    }
    
    private var displayedAlbums: [Album] {
        isSearching ? searchResults : genre.albums
    }
    
    private var albumCount: Int {
        displayedAlbums.count
    }
    
    private func fetchSearchResults(for query: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            searchResults = genre.albums.filter { album in
                album.name.localizedCaseInsensitiveContains(query) ||
                album.artist.localizedCaseInsensitiveContains(query)
            }
        }
    }
    
    private var headerView: some View {
        VStack(spacing: 16) {
            // Genre Title
            HStack {
                Image(systemName: "rectangle.stack")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                Text(genre.name)
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundStyle(.primary)
                
                Spacer()
                
                // Album count with styling
                Text("\(isSearching ? searchResults.count : genre.albums.count)")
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
    }
    
    private func clearSearch() {
        searchQuery = ""
        searchResults = []
        isSearchFocused = false
    }

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: isSearching ? "magnifyingglass" : "music.note.list")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(.secondary)
            
            Text(isSearching ? "No albums found" : "No albums available")
                .font(.title2)
                .fontWeight(.medium)
                .foregroundStyle(.primary)
            
            Text(isSearching ? "Try adjusting your search terms" : "This genre doesn't contain any albums yet")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 64)
    }
    
    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                headerView
                
                if displayedAlbums.isEmpty {
                    emptyStateView
                    Spacer()
                } else {
                    List {
                        ForEach(displayedAlbums) { album in
                            NavigationLink(destination: Songs(
                                artist: Artist(id: UUID(), name: album.artist, tags: [], albumCount: 0),
                                album: album,
                                server: server,
                                connectionPool: connectionPool
                            )) {
                                GenreAlbumCell(album, artwork: loadAlbumArt(album: album))
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .animation(.easeInOut(duration: 0.3), value: displayedAlbums.count)
                }
            }
            .background(Color(UIColor.systemGroupedBackground))
        }
        .onChange(of: server) {
            path = NavigationPath()
        }
    }
    
    private func destinationView(for album: Album) -> some View {
        if isSearching {
            // When searching, go to individual album songs
            return AnyView(Songs(
                artist: Artist(id: UUID(), name: album.artist, tags: [], albumCount: 0),
                album: album,
                server: server,
                connectionPool: connectionPool
            ))
        } else {
            // When browsing genre, go to genre songs
            return AnyView(GenreSongs(selectedSongs: [], server: server, connectionPool: connectionPool, genre: genre))
        }
    }
}

// MARK: - Enhanced Album Cell
struct GenreAlbumCell: View {
    let album: Album
    let artwork: Image?

    init(_ album: Album, artwork: Image?) {
        self.album = album
        self.artwork = artwork
    }
    
    var body: some View {
        HStack(spacing: 16) {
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
                Text(album.name)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                
                Text(album.artist)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                
            }
            
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}
