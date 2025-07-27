//
//  GenreAlbums.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 6/29/25.
//

import SwiftUI

struct GenreAlbums: View {
    @State private var searchQuery: String = ""
    @State private var searchResults: [Album] = []
    @State private var isSearchFocused: Bool = false
    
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
                VStack(alignment: .leading, spacing: 4) {
                    Text(genre.name)
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .foregroundStyle(.primary)
                    
                    Text("\(genre.albums.count) albums")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            
            // Search Bar
            HStack(spacing: 12) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.system(size: 16, weight: .medium))
                    
                    TextField("Search albums and artists", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 16))
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isSearchFocused = true
                            }
                        }
                        .onChange(of: searchQuery) {
                            fetchSearchResults(for: searchQuery)
                        }
                    
                    if !searchQuery.isEmpty {
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                searchQuery = ""
                                isSearchFocused = false
                            }
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 16))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(UIColor.systemGray6))
                        .stroke(isSearchFocused ? Color.accentColor : Color.clear, lineWidth: 1)
                )
                
                if isSearching {
                    Text("\(albumCount) found")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 4)
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(
            Rectangle()
                .fill(.regularMaterial)
                .ignoresSafeArea()
        )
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
        NavigationStack {
            VStack(spacing: 0) {
                headerView
                
                if displayedAlbums.isEmpty {
                    emptyStateView
                    Spacer()
                } else {
                    List {
                        ForEach(displayedAlbums) { album in
                            NavigationLink(destination: destinationView(for: album)) {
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
    }
    
    private func destinationView(for album: Album) -> some View {
        if isSearching {
            // When searching, go to individual album songs
            return AnyView(Songs(
                artist: Artist(id: UUID(), name: album.artist, tags: []),
                album: album,
                server: server,
                connectionPool: connectionPool
            ))
        } else {
            // When browsing genre, go to genre songs
            return AnyView(GenreSongs(server: server, connectionPool: connectionPool, genre: genre))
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
        .padding(.vertical, 8)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(UIColor.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 2, x: 0, y: 1)
        )
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
    }
}
