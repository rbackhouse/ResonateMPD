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

struct Genres: View {
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    @EnvironmentObject var genresModel: GenresModel

    @State private var searchQuery: String = ""
    @State private var searchResults: [Genre] = []
    @FocusState private var isSearchFocused: Bool
    @State private var path = NavigationPath()

    private var isSearching: Bool {
        !searchQuery.isEmpty
    }
    
    private var displayedGenres: [Genre] {
        isSearching ? searchResults : genresModel.genres
    }
    
    private var genreCount: Int {
        isSearching ? searchResults.count : genresModel.genres.count
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                searchHeader
                
                if genresModel.genres.isEmpty && !isSearching {
                    emptyStateView
                } else {
                    genresList
                }
            }
            .background(Color(.systemGroupedBackground))
        }
        .refreshable {
            await genresModel.fetchAGenres()
        }
        .onAppear {
            if genresModel.genres.isEmpty {
                Task {
                    await genresModel.fetchAGenres()
                }
            }
        }
        .onChange(of: server) {
            path = NavigationPath()
            Task {
                await genresModel.fetchAGenres()
            }
        }
    }
    
    private var searchHeader: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "guitars")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                
                Text("Genres")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundStyle(.primary)
                
                Spacer()
                
                Text("\(isSearching ? searchResults.count : genresModel.genres.count)")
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
                    
                    TextField("Search genres...", text: $searchQuery)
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
        .padding(.vertical, 12)
        .background(Color(.systemGroupedBackground))
    }
    
    private var genresList: some View {
        List {
            ForEach(displayedGenres) { genre in
                GenreRowView(genre: genre, server: server, connectionPool: connectionPool)
                    .listRowBackground(Color(.systemBackground))
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .animation(.easeInOut(duration: 0.3), value: displayedGenres.count)
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Image(systemName: "guitars")
                .font(.system(size: 60, weight: .light))
                .foregroundColor(.secondary)
            
            VStack(spacing: 8) {
                Text("No Genres Found")
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                
                Text("Your music library appears to be empty or still loading.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            Button("Refresh") {
                Task {
                    await genresModel.fetchAGenres()
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }
    
    private var genreCountText: String {
        let count = genreCount
        if isSearching {
            return "\(count) of \(genresModel.genres.count) genres"
        } else {
            return "\(count) genre\(count == 1 ? "" : "s")"
        }
    }
    
    private func fetchSearchResults(for query: String) {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if trimmedQuery.isEmpty {
            searchResults = []
        } else {
            searchResults = genresModel.genres.filter {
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

struct GenreRowView: View {
    let genre: Genre
    let server: MPDServer
    let connectionPool: MPDConnectionPool

    var body: some View {
        HStack(spacing: 12) {
            genreArtwork
            
            VStack(alignment: .leading, spacing: 4) {
                Text(genre.name)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                
                Text("Music Genre")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Image(systemName: "ellipsis")
                .foregroundColor(.secondary)
                .font(.system(size: 16, weight: .medium))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color(.separator), lineWidth: 0.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .contextMenu {
            contextMenuContent
        }
    }
    
    private var genreArtwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(LinearGradient(
                    colors: [Color.accentColor.opacity(0.8), Color.accentColor.opacity(0.4)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .frame(width: 44, height: 44)
            
            Image(systemName: "guitars")
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(.white)
        }
        .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 1)
    }
    
    @ViewBuilder
    private var contextMenuContent: some View {
        NavigationLink(destination: GenreAlbums(genre, server: server, connectionPool: connectionPool)) {
            Label("View Albums", systemImage: "rectangle.stack")
        }
        
        NavigationLink(destination: GenreSongs(selectedSongs: [], server: server, connectionPool: connectionPool, genre: genre)) {
            Label("View Songs", systemImage: "music.note")
        }        
    }
}

// MARK: - GenresModel
class GenresModel: ObservableObject, GenresListener {
    @Published var genres: [Genre] = []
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
    func fetchAGenres() async {
        print("fetching genres...")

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
        error = nil
        
        //let client = GetAllGenres(
        //    host: server.host,
        //    port: server.port
        //)
        let client = GetAllGenresHandler(connectionPool: connectionPool)
        
        client.getGenres(listener: self)
    }
    
    func onGenres(genres: [Genre]) {
        Task { @MainActor in
            self.genres = genres.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            self.isLoading = false
            self.error = nil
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
