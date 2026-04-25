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

struct Songs: View {
    @StateObject var model = SongsModel()
    @State var isShowingPlaylistSheet = false
    @State var selectedSongs: [Song]
    @State private var headerOffset: CGFloat = 0
    @State private var isLoading = true
    @State private var path = NavigationPath()

    var albumArtWidth: CGFloat {
        let idiom = UIDevice.current.userInterfaceIdiom
        switch idiom {
        case .phone:
            if UIScreen.main.bounds.width < 380 {
                return 100
            } else {
                return 150
            }
        case .pad:
            return 250
        case .unspecified:
            return UIScreen.main.bounds.width - 150
        case .tv:
            return UIScreen.main.bounds.width - 150
        case .carPlay:
            return UIScreen.main.bounds.width - 150
        case .mac:
            return UIScreen.main.bounds.width - 150
        case .vision:
            return UIScreen.main.bounds.width - 150
        @unknown default:
            fatalError()
        }
    }

    let server: MPDServer
    let connectionPool: MPDConnectionPool
    let artist: Artist
    let album: Album

    init(artist: Artist, album: Album, server: MPDServer, connectionPool: MPDConnectionPool) {
        self.artist = artist
        self.album = album
        self.server = server
        self.connectionPool = connectionPool
        self.selectedSongs = []
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                // Background gradient
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color.black.opacity(0.1),
                        Color.clear
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Fixed header — does not scroll
                    header
                    
                    // Scrollable songs list only
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(model.songs.indices, id: \.self) { index in
                                let song = model.songs[index]
                                SongRowView(song: song, index: index + 1, connectionPool: connectionPool)
                                    .onAppear {
                                        withAnimation(.easeInOut(duration: 0.3).delay(Double(index) * 0.05)) {
                                            // Trigger any appearance animations
                                        }
                                    }
                                    .contextMenu {
                                        contextMenuItems(for: song)
                                    }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 20)
                        
                        // Bottom spacing
                        Color.clear.frame(height: 50)
                    }
                    .refreshable {
                        await model.fetchSongs(artist: artist, album: album)
                    }
                }
                
                // Loading overlay
                if isLoading {
                    loadingOverlay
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
                await model.fetchSongs(artist: artist, album: album)
                withAnimation(.easeInOut(duration: 0.5)) {
                    isLoading = false
                }
            }
        }
        .onChange(of: server) {
            path = NavigationPath()
        }
    }
    
    private var header: some View {
        VStack(spacing: 20) {
            // Album artwork with shadow and glow
            ZStack {
                // Shadow/glow effect
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.black.opacity(0.3))
                    .blur(radius: 20)
                    .offset(y: 10)
                
                // Album art
                loadAlbumArt(album: album)?
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: albumArtWidth, height: albumArtWidth)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                    )
            }
            .scaleEffect(isLoading ? 0.8 : 1.0)
            .opacity(isLoading ? 0 : 1)
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: isLoading)
            
            // Album info
            VStack(spacing: 8) {
                Text(album.name)
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.center)
                
                Text(album.artist)
                    .font(.title3)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                
                // Song count
                Text("\(model.songs.count) songs")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .opacity(0.8)
            }
            .opacity(isLoading ? 0 : 1)
            .offset(y: isLoading ? 20 : 0)
            .animation(.easeInOut(duration: 0.5).delay(0.2), value: isLoading)
            
            // Action buttons
            actionButtons
                .opacity(isLoading ? 0 : 1)
                .offset(y: isLoading ? 30 : 0)
                .animation(.easeInOut(duration: 0.5).delay(0.4), value: isLoading)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }
    
    private var actionButtons: some View {
        HStack(spacing: 16) {
            // Queue button
            Button(action: queueSelected) {
                HStack(spacing: 8) {
                    Image(systemName: "list.dash")
                        .font(.system(size: 12, weight: .medium))
                    Text("Queue Album")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 35)
                .background(
                    LinearGradient(
                        gradient: Gradient(colors: [
                            Color.blue.opacity(0.8),
                            Color.blue
                        ]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(color: Color.blue.opacity(0.3), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(ScaleButtonStyle())

            // Playlist button
            Button(action: playlistAllSelected) {
                HStack(spacing: 8) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 12, weight: .medium))
                    Text("Add to Playlist")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 35)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.secondary.opacity(0.1))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(ScaleButtonStyle())
        }
        .padding(.horizontal, 20)
    }
    
    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.3)
                .ignoresSafeArea()
            
            VStack(spacing: 16) {
                ProgressView()
                    .scaleEffect(1.2)
                    .tint(.white)
                
                Text("Loading songs...")
                    .font(.subheadline)
                    .foregroundColor(.white)
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(.ultraThinMaterial)
            )
        }
    }
    
    @ViewBuilder
    private func contextMenuItems(for song: Song) -> some View {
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
            Label("Add to Queue", systemImage: "plus.circle")
        }
        
        Button {
            playlistSelected(song: song)
        } label: {
            Label("Add to Playlist", systemImage: "music.note.list")
        }
        
        Divider()
        
        Button {
            Task {
                await albumArt(uri: song.file)
            }
        } label: {
            Label("Load AlbumArt", systemImage: "theatermask.and.paintbrush.fill")
        }

    }
    
    private func albumArt(uri: String) async {
        let model = AlbumArtModel()
        model.setServer(server: self.server)
        model.loadSingle(uri: uri, album: self.album)
    }
    
    private func queueSelected() {
        //let client = AddSongsToQueue(host: self.server.host, port: self.server.port)
        let client = AddSongsToQueueHandler(connectionPool: connectionPool)
        client.addSongs(songs: model.songs)
    }
    
    private func playlistSelected(song: Song) {
        selectedSongs = []
        selectedSongs.append(song)
        isShowingPlaylistSheet = true
    }

    private func playlistAllSelected() {
        selectedSongs = []
        model.songs.forEach { song in
            selectedSongs.append(song)
        }
        isShowingPlaylistSheet = true
    }
}

// MARK: - Supporting Views

struct SongRowView: View {
    let song: Song
    let index: Int
    let connectionPool: MPDConnectionPool
    @State private var isPressed = false
    
    var body: some View {
        HStack(spacing: 12) {
            // Track number
            Text("\(index)")
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 30, alignment: .trailing)
            
            // Song info
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text(convertTime(song.duration))
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // More options indicator
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isPressed ? Color.secondary.opacity(0.1) : Color.clear)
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
    }
    
    private func formatDuration(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let remainingSeconds = seconds % 60
        return String(format: "%d:%02d", minutes, remainingSeconds)
    }
}

// MARK: - Button Styles

struct PressedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Model (unchanged)

class SongsModel: ObservableObject, SongsListener {
    @Published var songs: [Song] = []

    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func fetchSongs(artist: Artist, album: Album) async {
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

        //let client = GetSongsForAlbum(host: server.host, port: server.port)
        let client = GetSongsForAlbumHandler(connectionPool: connectionPool)
        client.getSongsForAlbum(artist: artist, album:album, listener: self)
    }
    
    func onSongsReceived(_ songs: [Song]) {
        Task { @MainActor in
            self.songs = songs
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            ErrorModel.shared.showError(error)
        }
    }
}
