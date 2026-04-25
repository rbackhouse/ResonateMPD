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

struct Files: View {
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @Binding var isShowingSheet: Bool
    @StateObject private var filesModel = FilesModel()
    @State var uri: String

    var body: some View {
        VStack(spacing: 0) {
            // Header with gradient background
            headerView

            // Content
            FilesView(server: self.$server, connectionPool: $connectionPool, uri: self.uri)
        }
    }
    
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
                    Text("Files")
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

    private func showConnectionsSheet() {
        isShowingSheet = true
    }
}

struct FilesView: View {
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @StateObject private var filesModel = FilesModel()
    @State var uri: String
    @State private var searchQuery: String = ""
    @State var searchFileResults: [File] = []
    @State var searchDirResults: [Dir] = []
    @State private var isSearchFocused: Bool = false
    @State var isShowingPlaylistSheet = false
    @State var selectedSongs: [Song] = []
    @State private var path = NavigationPath()

    var isSearching: Bool {
        return !searchQuery.isEmpty
    }

    private func fetchSearchResults(for query: String) {
        searchFileResults = filesModel.files.filter {
            $0.title.localizedCaseInsensitiveContains(query) ||
            $0.artist.localizedCaseInsensitiveContains(query) ||
            $0.album.localizedCaseInsensitiveContains(query)
        }
        searchDirResults = filesModel.dirs.filter {
            $0.dirname.localizedCaseInsensitiveContains(query)
        }
    }

    private func queueAllFiles() {
        guard !filesModel.files.isEmpty else { return }
        
        let client = AddSongsToQueueHandler(connectionPool: self.connectionPool)
        let songs = filesModel.files.map { file in
            Song(id: UUID(), title: file.title, track: 0, time: 0, duration: 0,
                 artist: file.artist, albumArtist: "", file: file.file,
                 b64file: file.b64file, album: file.album, qid: 0, position: 0, name: "")
        }
        client.addSongs(songs: songs)
    }
    
    private func addAllToPlaylist() {
        guard !filesModel.files.isEmpty else { return }
        
        selectedSongs = filesModel.files.map { file in
            Song(id: UUID(), title: file.title, track: 0, time: 0, duration: 0,
                 artist: file.artist, albumArtist: "", file: file.file,
                 b64file: file.b64file, album: file.album, qid: 0, position: 0, name: "")
        }
        isShowingPlaylistSheet = true
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                // Search and Stats Section
                VStack(spacing: 16) {
                    // Search Bar
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(isSearchFocused ? .blue : .secondary)
                            .font(.system(size: 16, weight: .medium))
                        
                        TextField("Search files and folders...", text: $searchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 16))
                            .onTapGesture {
                                isSearchFocused = true
                            }
                            .onChange(of: searchQuery) {
                                fetchSearchResults(for: searchQuery)
                            }
                        
                        if !searchQuery.isEmpty {
                            Button(action: {
                                searchQuery = ""
                                isSearchFocused = false
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                                    .font(.system(size: 16))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.systemGray6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(isSearchFocused ? Color.blue : Color.clear, lineWidth: 2)
                            )
                    )
                    
                    if !filesModel.files.isEmpty {
                        HStack(spacing: 12) {
                            Button(action: queueAllFiles) {
                                HStack(spacing: 8) {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 16, weight: .medium))
                                    Text("Queue All")
                                        .font(.system(size: 15, weight: .semibold))
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    LinearGradient(
                                        colors: [.blue, .blue.opacity(0.8)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .cornerRadius(10)
                                .shadow(color: .blue.opacity(0.3), radius: 4, x: 0, y: 2)
                            }
                            .buttonStyle(.plain)
                            
                            Button(action: addAllToPlaylist) {
                                HStack(spacing: 8) {
                                    Image(systemName: "music.note.list")
                                        .font(.system(size: 16, weight: .medium))
                                    Text("Add to Playlist")
                                        .font(.system(size: 15, weight: .semibold))
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    LinearGradient(
                                        colors: [.purple, .purple.opacity(0.8)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .cornerRadius(10)
                                .shadow(color: .purple.opacity(0.3), radius: 4, x: 0, y: 2)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    
                    // Stats
                    HStack(spacing: 20) {
                        StatCard(
                            icon: "music.note",
                            title: "Files",
                            count: isSearching ? searchFileResults.count : filesModel.files.count,
                            color: .blue
                        )
                        
                        StatCard(
                            icon: "folder",
                            title: "Folders",
                            count: isSearching ? searchDirResults.count : filesModel.dirs.count,
                            color: .purple
                        )
                        
                        Spacer()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .background(Color(.systemBackground))
                
                // Content List
                List {
                    if isSearching {
                        // Search Results
                        if !searchFileResults.isEmpty {
                            Section(header: SectionHeader(title: "Files", icon: "music.note")) {
                                ForEach(searchFileResults) { file in
                                    FileRow(file: file, connectionPool: connectionPool)
                                }
                            }
                        }
                        
                        if !searchDirResults.isEmpty {
                            Section(header: SectionHeader(title: "Folders", icon: "folder")) {
                                ForEach(searchDirResults) { dir in
                                    DirectoryRow(dir: dir, server: $server, connectionPool: $connectionPool)
                                }
                            }
                        }
                        
                        if searchFileResults.isEmpty && searchDirResults.isEmpty {
                            EmptySearchView(query: searchQuery)
                        }
                    } else {
                        // Regular Browse
                        if !filesModel.files.isEmpty {
                            Section(header: SectionHeader(title: "Files", icon: "music.note")) {
                                ForEach(filesModel.files) { file in
                                    FileRow(file: file, connectionPool: connectionPool)
                                        .contextMenu {
                                            contextMenuItems(for: file)
                                        }
                                }
                            }
                        }
                        
                        if !filesModel.dirs.isEmpty {
                            Section(header: SectionHeader(title: "Folders", icon: "folder")) {
                                ForEach(filesModel.dirs) { dir in
                                    DirectoryRow(dir: dir, server: $server, connectionPool: $connectionPool)
                                }
                            }
                        }
                        
                        if filesModel.files.isEmpty && filesModel.dirs.isEmpty {
                            EmptyFolderView()
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color(.systemGroupedBackground))
            }
        }
        .onAppear {
            filesModel.setServer(server: self.server)
            filesModel.setConnectionPool(connectionPool: self.connectionPool)
            Task {
                await filesModel.fetchFiles(uri: self.uri)
            }
        }
        .onChange(of: server) {
            path = NavigationPath()
            uri = ""

            filesModel.setServer(server: self.server)
            filesModel.setConnectionPool(connectionPool: self.connectionPool)
            Task {
                await filesModel.fetchFiles(uri: self.uri)
            }
        }
        .sheet(isPresented: $isShowingPlaylistSheet) {
            PlaylistSheet(selectedSongs: self.$selectedSongs, server: self.server, connectionPool: self.connectionPool)
                .presentationDragIndicator(.visible)
        }
    }
    
    @ViewBuilder
    private func contextMenuItems(for file: File) -> some View {
        Button {
            //let client = AddSongsToQueue(host: self.server.host, port: self.server.port)
            let client = AddSongsToQueueHandler(connectionPool: self.connectionPool)
            let song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: file.file, b64file: file.b64file, album:"", qid: 0, position: 0, name: "")
            client.addSongs(songs: [song])
        } label: {
            Label("Add to Queue", systemImage: "plus.circle")
        }
        
        Button {
            selectedSongs = []
            let song = Song(id: UUID(), title: file.title, track: 0, time: 0, duration: 0, artist: file.artist, albumArtist: "", file: file.file, b64file: file.b64file, album:file.album, qid: 0, position: 0, name: "")
            selectedSongs.append(song)
            isShowingPlaylistSheet = true
        } label: {
            Label("Add to Playlist", systemImage: "music.note.list")
        }
    }

}

// MARK: - Custom Components

struct StatCard: View {
    let icon: String
    let title: String
    let count: Int
    let color: Color
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(color)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 24, height: 24)
            
            VStack(alignment: .leading, spacing: 2) {
                Text("\(count)")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(color.opacity(0.1))
        )
    }
}

struct SectionHeader: View {
    let title: String
    let icon: String
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(.blue)
                .font(.system(size: 14, weight: .medium))
            
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.primary)
            
            Spacer()
        }
        .padding(.vertical, 4)
        .textCase(nil)
    }
}

struct FileRow: View {
    let file: File
    let connectionPool: MPDConnectionPool
    @State private var isPressed = false

    var body: some View {
        HStack(spacing: 12) {
            // Album artwork placeholder
            RoundedRectangle(cornerRadius: 8)
                .fill(
                    LinearGradient(
                        colors: [.blue.opacity(0.3), .purple.opacity(0.3)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 50, height: 50)
                .overlay(
                    Image(systemName: "music.note")
                        .foregroundColor(.white)
                        .font(.system(size: 18, weight: .medium))
                )
            
            VStack(alignment: .leading, spacing: 4) {
                if !file.title.isEmpty {
                    Text(file.title.isEmpty ? "Unknown Title" : file.title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                }
                if !file.artist.isEmpty {
                    Text(file.artist.isEmpty ? "Unknown Artist" : file.artist)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                if !file.album.isEmpty {
                    Text(file.album.isEmpty ? "Unknown Album" : file.album)
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                        .lineLimit(1)
                }
                let idx = file.file.lastIndex(of: "/")
                let nextidx = file.file.index(idx!, offsetBy: 1)
                let filename = file.file.suffix(from: nextidx)

                Text(filename)
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Image(systemName: "ellipsis")
                .foregroundColor(.secondary)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 32, height: 32)
                .background(
                    Circle()
                        .fill(Color(.systemGray5))
                )
        }
        .padding(.vertical, 8)
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.05), radius: 2, x: 0, y: 1)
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
            let song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: file.file, b64file: file.b64file, album:"", qid: 0, position: 0, name: "")
            client.addSongs(songs: [song])

            // Reset after animation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(.easeInOut(duration: 0.1)) {
                    isPressed = false
                }
            }
        }

    }
}

struct DirectoryRow: View {
    let dir: Dir
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    
    var body: some View {
        NavigationLink(destination: FilesView(server: $server, connectionPool: $connectionPool, uri: dir.b64dir)) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(
                        LinearGradient(
                            colors: [.orange.opacity(0.3), .yellow.opacity(0.3)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 50, height: 50)
                    .overlay(
                        Image(systemName: "folder.fill")
                            .foregroundColor(.white)
                            .font(.system(size: 20, weight: .medium))
                    )
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(dir.dirname)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text("Folder")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 8)
            .background(Color(.systemBackground))
            .cornerRadius(12)
            .shadow(color: .black.opacity(0.05), radius: 2, x: 0, y: 1)
        }
        .buttonStyle(.plain)
    }
}

struct EmptySearchView: View {
    let query: String
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.secondary)
            
            Text("No results for \"\(query)\"")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.primary)
            
            Text("Try adjusting your search terms")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }
}

struct EmptyFolderView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "folder")
                .font(.system(size: 48, weight: .light))
                .foregroundColor(.secondary)
            
            Text("Empty Folder")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.primary)
            
            Text("This folder doesn't contain any files or subfolders")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - FilesModel (unchanged)

class FilesModel: ObservableObject, FilesListener {
    @Published var files: [File] = []
    @Published var dirs: [Dir] = []

    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func fetchFiles(uri: String) async {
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

        let decoded = fromBase64(uri) ?? ""
        //let client = ListFiles(host: server.host, port: server.port)
        let client = ListFilesHandler(connectionPool: connectionPool)
        client.list(listener: self, uri: decoded)
    }
    
    func onFiles(files: [File], dirs: [Dir]) {
        Task { @MainActor in
            self.files = files
            self.dirs = dirs
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            ErrorModel.shared.showError(error)
        }
    }
}
