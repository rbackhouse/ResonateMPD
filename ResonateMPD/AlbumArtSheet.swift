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

struct AlbumArtSheet: View {
    @StateObject private var model = AlbumArtModel()
    @StateObject private var aafModel = AlbumArtistFileModel()
    @Environment(\.dismiss) private var dismiss
    
    @Binding var server: MPDServer
    @Binding var connectionPool: MPDConnectionPool

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Header Section
                    VStack(spacing: 12) {
                        Image(systemName: "photo.artframe")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)
                        
                        Text("Album Art Manager")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                        
                        Text("Download and manage album artwork for your music library")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        
                        Picker("Download Type", selection:Binding(
                            get: { model.downloadType },
                            set: { newValue in withAnimation {
                                model.downloadType = newValue
                            }}
                        )) {
                            Text("File").tag(DownloadType.dirfile)
                            Text("Embedded").tag(DownloadType.embedded)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
                        .padding(.top, 8)
                    }
                    .padding(.top)

                    // Stats Section
                    HStack(spacing: 20) {
                        AAStatCard(
                            title: "Queue Size",
                            value: "\(model.listCount)",
                            icon: "list.number"
                        )
                        
                        AAStatCard(
                            title: "Downloaded",
                            value: "\(model.size/1024)k",
                            icon: "checkmark.circle.fill"
                        )
                        
                        AAStatCard(
                            title: "Total",
                            value: "\(model.total/1024)k",
                            icon: "photo.stack"
                        )
                    }
                    .padding(.horizontal)
                    
                    // Current Progress Section
                    if model.loadingState == .loading || model.currentAlbum != nil {
                        VStack(spacing: 16) {
                            Text("Current Progress")
                                .font(.headline)
                                .fontWeight(.semibold)
                            
                            VStack(spacing: 8) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Artist")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Text(model.currentAlbum?.artist ?? "None")
                                            .font(.body)
                                            .fontWeight(.medium)
                                            .lineLimit(1)
                                    }
                                    
                                    Spacer()
                                    
                                    if model.loadingState == .loading {
                                        ProgressView()
                                            .scaleEffect(0.8)
                                    }
                                }
                                
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Album")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Text(model.currentAlbum?.name ?? "None")
                                            .font(.body)
                                            .fontWeight(.medium)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                            }
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color(.systemGray6))
                            )
                            
                            // Progress Bar
                            if model.total > 0 {
                                VStack(spacing: 8) {
                                    HStack {
                                        Text("Progress")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Text("\(model.size)/\(model.total)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    
                                    ProgressView(value: Double(model.size), total: Double(model.total))
                                        .progressViewStyle(.linear)
                                        .tint(.blue)
                                }
                                .padding(.horizontal)
                            }
                        }
                        .padding(.horizontal)
                    }
                    
                    // Action Section
                    VStack(spacing: 16) {
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if model.loadingState == .loading {
                                    model.stop()
                                } else {
                                    model.loadForAlbums(albums: aafModel.details)
                                }
                            }
                        }) {
                            HStack {
                                Image(systemName: model.loadingState == .loading ? "stop.fill" : "play.fill")
                                    .font(.headline)
                                Text(buttonText(model.loadingState))
                                    .font(.headline)
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(model.loadingState == .loading ? Color.red : Color.blue)
                            )
                            .foregroundColor(.white)
                        }
                        .disabled(aafModel.isLoading || (aafModel.details.isEmpty && model.loadingState == .idle))
                        .animation(.easeInOut(duration: 0.2), value: model.loadingState == .loading)
                    }
                    .padding(.horizontal)
                    
                    // Status Section
                    if aafModel.isLoading {
                        VStack(spacing: 12) {
                            ProgressView()
                            Text("Loading album queue...")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                    } else if aafModel.details.isEmpty && model.loadingState == .idle {
                        VStack(spacing: 12) {
                            Image(systemName: "checkmark.circle")
                                .font(.system(size: 32))
                                .foregroundStyle(.green)
                            Text("All albums have artwork!")
                                .font(.headline)
                                .fontWeight(.semibold)
                            Text("No missing album art found in your library")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding()
                    }
                    
                    Spacer(minLength: 20)
                }
            }
            .navigationTitle("Album Art")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            model.setServer(server: server)
            aafModel.setServer(server: server)
            aafModel.setConnectionPool(connectionPool: connectionPool)
            Task {
                await aafModel.fetch()
            }
        }
    }
}

// MARK: - Supporting Views

struct AAStatCard: View {
    let title: String
    let value: String
    let icon: String
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.blue)
            
            Text(value)
                .font(.title3)
                .fontWeight(.bold)
            
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemGray6))
        )
    }
}

private func buttonText(_ loadingState: LoadingState) -> String {
    print("Loading State: \(loadingState)")
    switch loadingState {
    case .idle:
        return "Start Download"
    case .connecting:
        return "Connecting..."
    case .loading:
        return "Stop Download"
    }
}

// MARK: - Enhanced Model

class AlbumArtistFileModel: ObservableObject, AlbumArtistFileListener {
    @Published var isLoading = false
    @Published var details: [(album: Album, uri: String)] = []
    
    var server: MPDServer? = nil
    var connectionPool: MPDConnectionPool? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }

    @MainActor
    func fetch() async {
        guard let connectionPool = connectionPool else {
            ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }
        
        isLoading = true
        details.removeAll()
        
        let client = GetAlbumsArtistsSongHandler(connectionPool: connectionPool)
        client.get(listener: self)
    }
    
    func onComplete(details: [(album: Album, uri: String)]) {
        Task { @MainActor in
            var newDetails: [(album: Album, uri: String)] = []
            for detail in details {
                if !albumArtFileExists(detail.album) {
                    newDetails.append(detail)
                }
            }
            self.details = newDetails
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
