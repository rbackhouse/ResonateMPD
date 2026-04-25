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

struct PlaylistCell: View {
    init(_ playlist: Playlist) {
        self.playlist = playlist
    }
    
    let playlist: Playlist
    @State private var isPressed = false
    
    var body: some View {
        HStack(spacing: 16) {
            // Enhanced icon container with gradient background
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [Color.blue.opacity(0.7), Color.purple.opacity(0.7)]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 50, height: 50)
                    .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
                
                Image(systemName: "music.note.list")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.white)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(playlist.name)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            // Subtle chevron indicator
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.gray)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
        )
        .scaleEffect(isPressed ? 0.98 : 1.0)
        .animation(.easeInOut(duration: 0.1), value: isPressed)
    }
}

struct Playlists: View {
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @EnvironmentObject var playlistsModel: PlaylistsModel
    @State private var searchText = ""
    @State private var searchResults: [Playlist] = []
    @FocusState private var isSearchFocused: Bool
    @State var isShowingStreamSheet = false

    private var isSearching: Bool {
        !searchText.isEmpty
    }
    
    var filteredPlaylists: [Playlist] {
        if searchText.isEmpty {
            return playlistsModel.playlists
        } else {
            return playlistsModel.playlists.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
            }
        }
    }

    var body: some View {
        NavigationView {
            ZStack {
                // Background gradient
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(.systemBackground),
                        Color(.systemBackground).opacity(0.8)
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    headerView
                    mainView
                }
            }
        }
        .refreshable {
            await playlistsModel.fetchPlaylists()
        }
        .onAppear {
            Task {
                await playlistsModel.fetchPlaylists()
            }
        }
        .onChange(of: server) {
            Task {
                await playlistsModel.fetchPlaylists()
            }
        }
        .overlay(
            Group {
                if playlistsModel.isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle())
                        .scaleEffect(1.2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(.systemBackground).opacity(0.8))
                }
            }
        )
        .sheet(isPresented: $isShowingStreamSheet) {
            StreamSheet(server: self.$server, connectionPool: self.$connectionPool)
                .presentationDragIndicator(.visible)
                .onDisappear {
                    Task {
                        await playlistsModel.fetchPlaylists()
                    }
                }
        }
    }
    
    @ViewBuilder
    private var headerView: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "music.note.list")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                
                Text("Playlists")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundStyle(.primary)
                
                Spacer()
                Button(action: showStreamSheet) {
                    Image(systemName: "badge.plus.radiowaves.forward")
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

                
                Text("\(playlistsModel.playlists.count)")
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
                    
                    TextField("Search playlists...", text: $searchText)
                        .focused($isSearchFocused)
                        .textFieldStyle(.plain)
                        .font(.system(size: 16))
                        .onChange(of: searchText) {
                            fetchSearchResults(for: searchText)
                        }
                    
                    if !searchText.isEmpty {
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
    }

    @ViewBuilder
    private var mainView: some View {
        if filteredPlaylists.isEmpty && !playlistsModel.isLoading {
            // Empty state
            VStack(spacing: 16) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 48, weight: .thin))
                    .foregroundColor(.secondary)
                
                Text(searchText.isEmpty ? "No Playlists" : "No Results")
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                
                Text(searchText.isEmpty ? "Create your first playlist to get started" : "Try a different search term")
                    .font(.system(size: 14, design: .rounded))
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        } else {
            // Playlist grid
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(filteredPlaylists) { playlist in
                        NavigationLink(destination: PlaylistDetails(server: server, connectionPool: connectionPool, playlist: playlist)) {
                            PlaylistCell(playlist)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
            }
        }
    }
    
    private func fetchSearchResults(for query: String) {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if trimmedQuery.isEmpty {
            searchResults = []
        } else {
            searchResults = playlistsModel.playlists.filter {
                $0.name.localizedCaseInsensitiveContains(trimmedQuery)
            }
        }
    }
    
    private func clearSearch() {
        searchText = ""
        searchResults = []
        isSearchFocused = false
    }

    private func showStreamSheet() {
        isShowingStreamSheet = true
    }

}

class PlaylistsModel: ObservableObject, PlaylistsListener {
    @Published var playlists: [Playlist] = []
    @Published var isLoading = false
    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func fetchPlaylists() async {
        print("fetching playlists...")
        guard let connectionPool = connectionPool else {
            await ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }

        await MainActor.run {
            self.isLoading = true
        }
        
        let client = GetAllPlaylistsHandler(connectionPool: connectionPool)
        client.getAllPlaylists(listener: self)
    }
    
    func onPlaylistsReceived(_ playlists: [Playlist]) {
        Task { @MainActor in
            self.playlists = playlists.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            self.isLoading = false
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            self.isLoading = false
            ErrorModel.shared.showError(error)
        }
    }
}

