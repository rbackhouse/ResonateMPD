//
//  Files.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/24/25.
//

import SwiftUI

struct Files: View {
    @Binding var server: MPDServer
    @Binding var isShowingSheet: Bool
    @StateObject private var filesModel = FilesModel()
    @State var uri: String
    
    var body: some View {
            HStack(alignment: .top) {
                Text("Files")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .padding(.leading)
                Spacer()
                Button(action: showConnectionsSheet) {
                    HStack {
                        Image(systemName: "app.connected.to.app.below.fill")
                            .padding(.bottom, 2)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: 35)
                }
                .buttonStyle(.borderedProminent)
                .padding(.trailing)
            }
            .padding(.leading)
            FilesView(server: self.$server, uri: self.uri)
    }
    
    private func showConnectionsSheet() {
        isShowingSheet = true
    }
}

struct FilesView: View {
    @Binding var server: MPDServer
    @StateObject private var filesModel = FilesModel()
    @State var uri: String
    @State private var searchQuery: String = ""
    @State var searchFileResults: [File] = []
    @State var searchDirResults: [Dir] = []

    var isSearching: Bool {
        return !searchQuery.isEmpty
    }

    private func fetchSearchResults(for query: String) {
        searchFileResults = filesModel.files.filter {
            $0.title.contains(query)
        }
        searchDirResults = filesModel.dirs.filter {
            $0.dirname.contains(query)
        }
    }

    var body: some View {
        NavigationView {
            NavigationStack {
                HStack {
                    TextField("Search Files", text: $searchQuery)
                        .controlSize(.large)
                        .onChange(of: searchQuery) {
                            self.fetchSearchResults(for: searchQuery)
                        }
                        .textFieldStyle(.roundedBorder)
                        .padding([.leading])
                        .modifier(ClearButton(text: $searchQuery))
                    Text("Files: \(filesModel.files.count) Dirs: \(filesModel.dirs.count)").padding([.trailing])
                }
                List {
                    if isSearching {
                        ForEach(searchFileResults) { file in
                            HStack {
                                VStack {
                                    Spacer()
                                    Image(systemName: "music.note")
                                    .frame(width: 20, height: 20)
                                    Spacer()
                                }
                                VStack(alignment: .leading) {
                                    Text(file.title)
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                    Text(file.artist)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                    Text(file.album)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                    Text(file.file)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Button {
                                    
                                } label: {
                                    Label("", systemImage: "ellipsis")
                                }
                                .buttonStyle(BorderlessButtonStyle())
                            }
                        }
                    } else {
                        ForEach(filesModel.files) { file in
                            HStack {
                                VStack {
                                    Spacer()
                                    Image(systemName: "music.note")
                                    .frame(width: 20, height: 20)
                                    Spacer()
                                }
                                VStack(alignment: .leading) {
                                    Text(file.title)
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                    Text(file.artist)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                    Text(file.album)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                    Text(file.file)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Button {
                                    
                                } label: {
                                    Label("", systemImage: "ellipsis")
                                }
                                .buttonStyle(BorderlessButtonStyle())
                            }
                        }
                    }
                    if isSearching {
                        ForEach(searchDirResults) { dir in
                            NavigationLink(destination: FilesView(server: self.$server, uri: dir.b64dir)) {
                                VStack {
                                    Spacer()
                                    Image(systemName: "folder")
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 25, height: 25)
                                    Spacer()
                                }
                                Text(dir.dirname)
                                    .foregroundColor(.primary)
                            }
                        }
                    } else {
                        ForEach(filesModel.dirs) { dir in
                            NavigationLink(destination: FilesView(server: self.$server, uri: dir.b64dir)) {
                                VStack {
                                    Spacer()
                                    Image(systemName: "folder")
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 25, height: 25)
                                    Spacer()
                                }
                                Text(dir.dirname)
                                    .foregroundColor(.primary)
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            filesModel.setServer(server: self.server)
            Task {
                await filesModel.fetchFiles(uri: self.uri)
            }
        }
    }
}

class FilesModel: ObservableObject, FilesListener {
    @Published var files: [File] = []
    @Published var dirs: [Dir] = []

    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func fetchFiles(uri: String) async {
        let decoded = fromBase64(uri) ?? ""
        //print("Fetching files for [\(decoded)]")
        let client = ListFiles(host: self.server?.host ?? "127.0.0.1", port: self.server?.port ?? 6600)
        client.list(listener: self, uri: decoded)
    }
    
    func onFiles(files: [File], dirs: [Dir]) {
        Task { @MainActor in
            self.files = files
            self.dirs = dirs
        }
    }
    
    func onError(_ error: String) {
        ErrorModel.shared.showError(error)
    }
}
