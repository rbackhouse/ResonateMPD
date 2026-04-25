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

struct Browse: View {
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @State private var visibility: NavigationSplitViewVisibility = .all
    //@StateObject private var artistsModel = ArtistsModel()
    @StateObject private var artistsModel = AltArtistsModel()
    @StateObject private var albumsModel = AlbumsModel()
    @StateObject private var genresModel = GenresModel()
    @StateObject private var playlistsModel = PlaylistsModel()
    @Binding var isShowingSheet: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Header with gradient background
            headerView
            
            // Main content
            NavigationSplitView(columnVisibility: $visibility) {
                sidebarView
            } detail: {
                Artists(server: $server, connectionPool: $connectionPool).environmentObject(artistsModel)
            }
        }
        .onAppear {
            setupModels()
        }
        .onChange(of: server) {
            setupModels()
        }
    }
    
    // MARK: - Header View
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
                    Text("Browse")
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
    
    // MARK: - Sidebar View
    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Navigation links
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(navigationItems, id: \.title) { item in
                        NavigationLink(destination: item.destination) {
                            navigationRow(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 8)
            }
        }
        .background(Color(.systemBackground))
    }
    
    // MARK: - Navigation Row
    private func navigationRow(item: NavigationItem) -> some View {
        HStack(spacing: 16) {
            // Icon with background
            ZStack {
                Circle()
                    .fill(item.color.opacity(0.15))
                    .frame(width: 36, height: 36)
                
                Image(systemName: item.icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(item.color)
            }
            
            // Title and subtitle
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                
                Text(item.subtitle)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Chevron
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.clear)
        .contentShape(Rectangle())
        .hoverEffect(.highlight)
    }
    
    // MARK: - Navigation Items
    private var navigationItems: [NavigationItem] {
        [
            NavigationItem(
                title: "Artists",
                subtitle: "Browse by artist",
                icon: "music.microphone",
                color: .blue,
                destination: AnyView(Artists(server: $server, connectionPool: $connectionPool).environmentObject(artistsModel))
            ),
            NavigationItem(
                title: "Albums",
                subtitle: "Browse by album",
                icon: "rectangle.stack",
                color: .green,
                destination: AnyView(Albums(server: $server, connectionPool: $connectionPool).environmentObject(albumsModel))
            ),
            NavigationItem(
                title: "Genres",
                subtitle: "Browse by genre",
                icon: "guitars",
                color: .orange,
                destination: AnyView(Genres(server: $server, connectionPool: $connectionPool).environmentObject(genresModel))
            ),
            NavigationItem(
                title: "Playlists",
                subtitle: "Your playlists",
                icon: "music.note.list",
                color: .purple,
                destination: AnyView(Playlists(server: $server, connectionPool: $connectionPool).environmentObject(playlistsModel))
            )
        ]
    }
    
    // MARK: - Helper Methods
    private func setupModels() {
        if artistsModel.server != server {
            artistsModel.artists.removeAll()
            artistsModel.setServer(server: server)
            artistsModel.setConnectionPool(connectionPool: connectionPool)
        }
        if albumsModel.server != server {
            albumsModel.albums.removeAll()
            albumsModel.setServer(server: server)
            albumsModel.setConnectionPool(connectionPool: connectionPool)
        }
        if genresModel.server != server {
            genresModel.genres.removeAll()
            genresModel.setServer(server: server)
            genresModel.setConnectionPool(connectionPool: connectionPool)
        }
        if playlistsModel.server != server {
            playlistsModel.playlists.removeAll()
            playlistsModel.setServer(server: server)
            playlistsModel.setConnectionPool(connectionPool: connectionPool)
        }
    }
    
    private func showConnectionsSheet() {
        isShowingSheet = true
    }
}

// MARK: - Supporting Types
private struct NavigationItem {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let destination: AnyView
}
