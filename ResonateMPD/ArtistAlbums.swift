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

struct ArtistAlbums: View {
    @StateObject var model = ArtistAlbumsModel()
    @State private var searchQuery: String = ""
    @State var searchResults: [Album] = []
    @State private var isLoading = false
    @State private var path = NavigationPath()

    let server: MPDServer
    let connectionPool: MPDConnectionPool
    let artist: Artist

    init(_ artist: Artist, server: MPDServer, connectionPool: MPDConnectionPool) {
        self.artist = artist
        self.server = server
        self.connectionPool = connectionPool
    }
    
    var isSearching: Bool {
        return !searchQuery.isEmpty
    }
    
    var displayedAlbums: [Album] {
        isSearching ? searchResults : model.albums
    }

    private func fetchSearchResults(for query: String) {
        withAnimation(.easeInOut(duration: 0.3)) {
            if query.isEmpty {
                searchResults = []
            } else {
                searchResults = model.albums.filter { album in
                    album.name.localizedCaseInsensitiveContains(query)
                }
            }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                // Header Section
                headerSection
                
                // Content Section
                contentSection
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(artist.name)
            .navigationBarTitleDisplayMode(.large)
        }
        .onAppear {
            model.setServer(server: server)
            model.setConnectionPool(connectionPool: connectionPool)
            Task {
                isLoading = true
                await model.fetchAlbums(artist: artist)
                isLoading = false
            }
        }
        .onChange(of: server) {
            path = NavigationPath()
        }
    }
    
    private var headerSection: some View {
        VStack(spacing: 16) {
            // Search Bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                    .font(.system(size: 16, weight: .medium))
                
                TextField("Search albums...", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .onChange(of: searchQuery) {
                        fetchSearchResults(for: searchQuery)
                    }
                
                if !searchQuery.isEmpty {
                    Button(action: {
                        withAnimation(.spring()) {
                            searchQuery = ""
                        }
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                            .font(.system(size: 16))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(.systemBackground))
            .cornerRadius(12)
            .shadow(color: .black.opacity(0.05), radius: 2, x: 0, y: 1)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 16)
        .background(Color(.systemGroupedBackground))
    }
    
    private var contentSection: some View {
        Group {
            if isLoading {
                loadingView
            } else if displayedAlbums.isEmpty {
                emptyStateView
            } else {
                albumsList
            }
        }
    }
    
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
                .tint(.blue)
            
            Text("Loading albums...")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: isSearching ? "magnifyingglass" : "opticaldisc")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text(isSearching ? "No Results" : "No Albums Found")
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                
                Text(isSearching ? "Try adjusting your search terms" : "This artist has no albums available")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            if isSearching {
                Button("Clear Search") {
                    withAnimation(.spring()) {
                        searchQuery = ""
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
    
    private var albumsList: some View {
        List {
            ForEach(displayedAlbums) { album in
                NavigationLink(destination: Songs(artist: artist, album: album, server: server, connectionPool: connectionPool)) {
                    AlbumRow(album: album, artwork: loadAlbumArt(album: album))
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                .listRowBackground(Color(.systemBackground))
            }
        }
        .listStyle(.plain)
        .background(Color(.systemGroupedBackground))
        .animation(.easeInOut(duration: 0.3), value: displayedAlbums.count)
    }
}

// Enhanced Album Row Component
struct AlbumRow: View {
    let album: Album
    let artwork: Image?

    var body: some View {
        HStack(spacing: 16) {
            // Album artwork placeholder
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
                    .font(.headline)
                    .fontWeight(.medium)
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

// MARK: - Model (Enhanced)
class ArtistAlbumsModel: ObservableObject, AlbumsListener {
    @Published var albums: [Album] = []
    @Published var isLoading = false

    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    @MainActor
    func fetchAlbums(artist: Artist) async {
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

        isLoading = true
        
        //let client = GetAlbumsForArtistClient(
        //    host: server.host,
        //    port: server.port
        //)
        let client = GetAlbumsForArtistHandler(connectionPool: connectionPool)

        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                client.getAlbumsForArtists(artist: artist, listener: self)
            }
        }
        
        isLoading = false
    }
    
    func onAlbumsReceived(_ albums: [Album]) {
        Task { @MainActor in
            withAnimation(.easeInOut(duration: 0.4)) {
                self.albums = albums.sorted { $0.name < $1.name }
            }
        }
    }
    
    func onArtistsReceived(_ artists: [Artist]) {
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            isLoading = false
            ErrorModel.shared.showError(error)
        }
    }
}
