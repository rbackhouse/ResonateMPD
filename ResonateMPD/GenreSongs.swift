//
//  GenreSongs.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 6/29/25.
//

import SwiftUI

struct GenreSongs: View {
    @StateObject private var model = GenreSongsModel()
    let server: MPDServer
    let connectionPool: MPDConnectionPool

    let genre: Genre
    
    var body: some View {
        NavigationView {
            ZStack {
                // Background gradient
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(UIColor.systemBackground),
                        Color(UIColor.systemBackground).opacity(0.95)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                if model.songs.isEmpty {
                    // Loading state
                    VStack(spacing: 20) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text("Loading songs...")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                } else {
                    // Songs list
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(model.songs.indices, id: \.self) { index in
                                SongRowView(
                                    song: model.songs[index],
                                    server: server,
                                    connectionPool: connectionPool,
                                    onMenuTap: { /* Handle menu action */ }
                                )
                                .transition(.asymmetric(
                                    insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)
                                ))
                                .animation(.easeInOut(duration: 0.3).delay(Double(index) * 0.05), value: model.songs)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    }
                }
            }
            .navigationTitle(genre.name)
            .navigationBarTitleDisplayMode(.large)
        }
        .onAppear {
            model.setServer(server: server)
            model.setConnectionPool(connectionPool: connectionPool)
            Task {
                await model.fetchSongs(genre: genre)
            }
        }
    }
}

struct SongRowView: View {
    let song: Song
    let server: MPDServer
    let connectionPool: MPDConnectionPool
    let onMenuTap: () -> Void
    @State private var isPressed = false

    var body: some View {
        HStack(spacing: 16) {
            // Album artwork
            AlbumArtworkView(song: song)
            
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
            // Handle song tap
        }
        .onLongPressGesture(minimumDuration: 0) { 
            // Handle press state for visual feedback
        } onPressingChanged: { pressing in
            isPressed = pressing
        }
        .contextMenu {
            ContextMenuView(song: song, server: self.server, connectionPool: self.connectionPool)
        }
    }
}

struct AlbumArtworkView: View {
    let song: Song
    
    var body: some View {
        ZStack {
            // Placeholder background
            RoundedRectangle(cornerRadius: 8)
                .fill(LinearGradient(
                    gradient: Gradient(colors: [
                        Color.gray.opacity(0.3),
                        Color.gray.opacity(0.1)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .frame(width: 60, height: 60)
            
            // Album artwork
            loadAlbumArtForSong(song: song)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.primary.opacity(0.1), lineWidth: 0.5)
                )
        }
        .shadow(color: Color.black.opacity(0.15), radius: 3, x: 0, y: 2)
    }
}

struct ContextMenuView: View {
    let song: Song
    let server: MPDServer
    let connectionPool: MPDConnectionPool
    
    var body: some View {
            Button(action: {
                // Play next
            }) {
                Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            
            Button(action: {
                //let client = AddSongsToQueue(host: self.server.host, port: self.server.port)
                let client = AddSongsToQueueHandler(connectionPool: self.connectionPool)
                client.addSongs(songs: [song])
            }) {
                Label("Add to Queue", systemImage: "plus")
            }
            
            Divider()
            
            Button(action: {
                // Add to playlist
            }) {
                Label("Add to Playlist", systemImage: "music.note.list")
            }
            
            Button(action: {
                // Show album
            }) {
                Label("Show Album", systemImage: "square.stack")
            }
            
            Button(action: {
                // Show artist
            }) {
                Label("Show Artist", systemImage: "person.crop.square")
            }
    }
}

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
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
