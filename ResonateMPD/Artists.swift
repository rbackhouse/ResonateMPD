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

struct Artists: View {
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    //@EnvironmentObject var artistsModel: ArtistsModel
    @EnvironmentObject var artistsModel: AltArtistsModel

    @State private var searchQuery: String = ""
    @State private var searchResults: [Artist] = []
    @FocusState private var isSearchFocused: Bool
    @State private var path = NavigationPath()
    
    private var isSearching: Bool {
        !searchQuery.isEmpty
    }
    
    private var displayedArtists: [Artist] {
        isSearching ? searchResults : artistsModel.artists
    }
    
    private var artistCount: Int {
        isSearching ? searchResults.count : artistsModel.artists.count
    }
    
    private func performSearch(for query: String) {
        withAnimation(.easeInOut(duration: 0.3)) {
            if query.isEmpty {
                searchResults = []
            } else {
                searchResults = artistsModel.artists.filter { artist in
                    artist.name.localizedCaseInsensitiveContains(query)
                }
            }
        }
    }
    
    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                // Enhanced Search Header
                searchHeaderView
                
                // Artists List
                artistsListView
            }
        }
        .refreshable {
            await artistsModel.fetchArtists()
        }
        .onAppear {
            if artistsModel.artists.isEmpty {
                Task {
                    await artistsModel.fetchArtists()
                }
            }
        }
        .onChange(of: server) {
            print("Artists: Server changed")
            path = NavigationPath()
            artistsModel.artists.removeAll()
            artistsModel.setServer(server: self.server)
            artistsModel.setConnectionPool(connectionPool: self.connectionPool)
            Task {
                await artistsModel.fetchArtists()
            }
        }
    }
    
    @ViewBuilder
    private var searchHeaderView: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "music.microphone")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                
                Text("Artists")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundStyle(.primary)
                
                Spacer()
                
                // Album count with styling
                Text("\(isSearching ? searchResults.count : artistsModel.artists.count)")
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
            // Search Bar
            HStack(spacing: 12) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                        .font(.system(size: 16, weight: .medium))
                    
                    TextField("Search artists...", text: $searchQuery)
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
        .padding(.top, 8)
        .padding(.bottom, 16)
        .background(Color(.systemGroupedBackground))
    }
    
    @ViewBuilder
    private var artistsListView: some View {
        if displayedArtists.isEmpty || artistsModel.isLoading {
            emptyStateView
        } else {
            List {
                ForEach(displayedArtists) { artist in
                    NavigationLink(destination: ArtistAlbums(artist, server: server, connectionPool: connectionPool)) {
                        EnhancedArtistCell(artist: artist, artwork: loadAlbumArtForArtist(artist: artist))
                    }
                    .buttonStyle(.plain)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }
    
    @ViewBuilder
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: isSearching ? "magnifyingglass" : "person.2")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text(isSearching ? "No Results Found" : "No Artists")
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                
                Text(isSearching ? "Try adjusting your search terms" : "Connect to your music library to see artists")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            if !isSearching {
                Button("Refresh") {
                    Task {
                        await artistsModel.fetchArtists()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

struct EnhancedArtistCell: View {
    let artist: Artist
    let artwork: Image?
    @State private var isPressed: Bool = false
    
    var body: some View {
        HStack(spacing: 16) {
            // Artist Avatar
            ZStack {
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
            .shadow(color: Color.accentColor.opacity(0.3), radius: 4, x: 0, y: 2)
            
            // Artist Info
            VStack(alignment: .leading, spacing: 4) {
                Text(artist.name)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text("Number of Albums: \(artist.albumCount)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            /*

            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.gray)
             */
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.regularMaterial)
        )
        .scaleEffect(isPressed ? 0.98 : 1.0)
        .animation(.easeInOut(duration: 0.1), value: isPressed)
    }
}

class ArtistsModel: ObservableObject, ArtistsListener {
    @Published var artists: [Artist] = []
    @Published var isLoading: Bool = false
    @Published var error: String?
    
    var server: MPDServer?
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    @MainActor
    func fetchArtists() async {
        guard let connectionPool = connectionPool else { return }

        isLoading = true
        error = nil
        
        let client = GetAllArtistsHandler(connectionPool: connectionPool)

        client.getAllArtists(listener: self)
    }
    
    func onArtistsReceived(_ artists: [Artist]) {
        Task { @MainActor in
            withAnimation(.easeInOut(duration: 0.3)) {
                self.artists = artists.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                self.isLoading = false
            }
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            self.error = error
            self.isLoading = false
            ErrorModel.shared.showError(error)
        }
    }
}

class AltArtistsModel: ObservableObject, AlbumsListener {
    @Published var artists: [Artist] = []
    @Published var isLoading: Bool = false
    @Published var error: String?
    
    var server: MPDServer?
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    @MainActor
    func fetchArtists() async {
        guard let connectionPool = connectionPool else { return }

        isLoading = true
        error = nil
        
        let client = GetAllAlbumsHandler(connectionPool: connectionPool)
        client.getAllAlbums(listener: self)
    }
    
    func onArtistsReceived(_ artists: [Artist]) {
        Task { @MainActor in
            withAnimation(.easeInOut(duration: 0.3)) {
                self.artists = artists.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                self.isLoading = false
            }
        }
    }
    
    func onAlbumsReceived(_ albums: [Album]) {
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            self.error = error
            self.isLoading = false
            ErrorModel.shared.showError(error)
        }
    }
}


// MARK: - Extensions for better UX
extension Artists {
    private func fetchSearchResults(for query: String) {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if trimmedQuery.isEmpty {
            searchResults = []
        } else {
            searchResults = artistsModel.artists.filter {
                $0.name.localizedCaseInsensitiveContains(trimmedQuery)
            }
        }
    }

    private func clearSearch() {
        searchQuery = ""
        searchResults = []
        isSearchFocused = false
    }
}
