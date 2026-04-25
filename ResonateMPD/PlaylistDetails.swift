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

struct PlaylistDetails: View {
    @Environment(\.presentationMode) var presentationMode: Binding<PresentationMode>
    @StateObject private var model = PlaylistDetailModel()
    @State private var showingAlert = false
    @State private var selectedSong: Int?
    @State private var showingActionSheet = false
    @State private var animateButtons = false

    let server: MPDServer
    let connectionPool: MPDConnectionPool
    let playlist: Playlist
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Background gradient
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(.systemBackground),
                        Color(.systemGray6).opacity(0.3)
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Header with playlist info
                    headerSection
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.systemBackground))
                                .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
                        )
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    // Songs list
                    if model.songs.isEmpty {
                        emptyStateView
                    } else {
                        songsList
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            model.setServer(server: server)
            model.setConnectionPool(connectionPool: connectionPool)
            Task {
                await model.fetchPlaylist(playlistname: playlist.name)
            }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                animateButtons = true
            }
        }
    }
    
    private var headerSection: some View {
        VStack(spacing: 16) {
            // Playlist title with icon
            HStack {
                Image(systemName: "music.note.list")
                    .font(.title2)
                    .foregroundColor(.accentColor)
                    .scaleEffect(animateButtons ? 1.0 : 0.8)
                    .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1), value: animateButtons)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(playlist.name)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.primary)
                    
                    Text("\(model.songs.count) songs")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
            
            // Action buttons
            HStack(spacing: 12) {
                Button(action: queueSelected) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 14, weight: .medium))
                        Text("Play All")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.accentColor)
                    )
                    .foregroundColor(.white)
                }
                .scaleEffect(animateButtons ? 1.0 : 0.8)
                .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.2), value: animateButtons)
                
                Button(action: showAlert) {
                    HStack(spacing: 8) {
                        Image(systemName: "trash")
                            .font(.system(size: 14, weight: .medium))
                        Text("Delete")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray5))
                    )
                    .foregroundColor(.primary)
                }
                .scaleEffect(animateButtons ? 1.0 : 0.8)
                .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.3), value: animateButtons)
                .alert(
                    "Delete Playlist",
                    isPresented: $showingAlert
                ) {
                    Button("Delete", role: .destructive, action: delete)
                    Button("Cancel", role: .cancel) { }
                } message: {
                    Text("Are you sure you want to delete '\(playlist.name)'? This action cannot be undone.")
                }

                Spacer()
            }
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Spacer()
            
            Image(systemName: "music.note")
                .font(.system(size: 64, weight: .thin))
                .foregroundColor(.secondary)
                .opacity(0.5)
            
            VStack(spacing: 8) {
                Text("No Songs")
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                
                Text("This playlist is empty")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding()
    }
    
    private var songsList: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(model.songs.indices, id: \.self) { index in
                    songRow(for: index)
                        .transition(.scale.combined(with: .opacity))
                        .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(Double(index) * 0.05), value: model.songs.count)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
        }
    }
    
    private func songRow(for index: Int) -> some View {
        let song = model.songs[index]
        
        return Button(action: {
            selectedSong = index
            showingActionSheet = true
        }) {
            HStack(spacing: 16) {
                // Album artwork
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.systemGray5))
                        .frame(width: 60, height: 60)
                    
                    loadAlbumArtForSong(song: song)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 60, height: 60)
                        .clipped()
                        .cornerRadius(12)
                }
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                
                // Song info
                VStack(alignment: .leading, spacing: 4) {
                    if song.name != "" {
                        Text(song.name)
                            .font(.headline)
                            .fontWeight(.semibold)
                            .foregroundColor(.primary)
                            .lineLimit(1)
                    }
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
                
                // More options button
                Button(action: {
                    selectedSong = index
                    showingActionSheet = true
                }) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(Color(.systemGray6))
                        )
                }
                .buttonStyle(BorderlessButtonStyle())
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemBackground))
                    .shadow(color: .black.opacity(0.05), radius: 4, x: 0, y: 2)
            )
        }
        .buttonStyle(BorderlessButtonStyle())
        .contextMenu {
            contextMenuItems(for: index)
        }
        .confirmationDialog(
            "Song Options",
            isPresented: $showingActionSheet,
            presenting: selectedSong
        ) { index in
            contextMenuItems(for: index)
        }
    }
    
    @ViewBuilder
    private func contextMenuItems(for index: Int) -> some View {
        Button(role: .destructive) {
            deleteSong(at: index)
        } label: {
            Label("Delete", systemImage: "trash")
        }
        
        Divider()
        
        Button {
            moveSong(from: index, to: index - 1)
        } label: {
            Label("Move Up", systemImage: "arrow.up")
        }
        .disabled(index == 0)
        
        Button {
            moveSong(from: index, to: index + 1)
        } label: {
            Label("Move Down", systemImage: "arrow.down")
        }
        .disabled(index == model.songs.count - 1)
        
        Divider()
        
        Button {
            moveSong(from: index, to: 0)
        } label: {
            Label("Move to Top", systemImage: "arrow.up.to.line")
        }
        .disabled(index == 0)
        
        Button {
            moveSong(from: index, to: model.songs.count - 1)
        } label: {
            Label("Move to Bottom", systemImage: "arrow.down.to.line")
        }
        .disabled(index == model.songs.count - 1)
    }
    
    private func queueSelected() {
        let client = PlaylistCommandHandler(connectionPool: connectionPool)
        client.play(self.playlist.name)
    }

    private func delete() {
        let client = PlaylistCommandHandler(connectionPool: connectionPool)
        client.remove(self.playlist.name)
        self.presentationMode.wrappedValue.dismiss()
    }
    
    private func showAlert() {
        showingAlert.toggle()
    }
    
    private func deleteSong(at index: Int) {
        withAnimation(.easeInOut(duration: 0.3)) {
            let client = PlaylistCommandHandler(connectionPool: connectionPool)
            client.delete(self.playlist.name, pos: index)
            Task {
                await model.fetchPlaylist(playlistname: playlist.name)
            }
        }
    }
    
    private func moveSong(from source: Int, to destination: Int) {
        guard source != destination else { return }
        
        withAnimation(.easeInOut(duration: 0.3)) {
            let client = PlaylistCommandHandler(connectionPool: connectionPool)
            client.move(self.playlist.name, pos: source, to: destination)
            Task {
                await model.fetchPlaylist(playlistname: playlist.name)
            }
        }
    }
}

// MARK: - Model remains the same
class PlaylistDetailModel: ObservableObject, QueueListener {
    @Published var songs: [Song] = []
    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func fetchPlaylist(playlistname: String?) async {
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

        //let client = GetQueue(host: server.host, port: server.port)
        let client = GetQueueHandler(connectionPool: connectionPool)
        client.getQueue(listener: self, playlistname: playlistname)
    }

    func onQueueReceived(_ songs: [Song]) {
        Task { @MainActor in
            withAnimation(.easeInOut(duration: 0.5)) {
                self.songs = songs
            }
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            ErrorModel.shared.showError(error)
        }
    }
}
