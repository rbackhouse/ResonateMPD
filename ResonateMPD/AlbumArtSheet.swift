//
//  AlbumArtSheet.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 9/6/25.
//

import SwiftUI

struct AlbumArtSheet: View {
    @StateObject private var model = AlbumArtModel()
    @StateObject private var aafModel = AlbumArtistFileModel()
    let server: MPDServer
    let connectionPool: MPDConnectionPool

    var body: some View {
        NavigationView {
            Form {
                Group {
                    Section(header: Text("MPD Album Art"), content: {
                        Button(model.isRunning ? "Stop" : "Start") {
                            if model.isRunning {
                                model.stop()
                            } else {
                                model.loadForAlbums(albums: aafModel.details)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.mini)
                        .transition(.opacity.combined(with: .scale))
                        Text("Artist: \(model.currentAlbum?.artist ?? "None")")
                        .font(.headline)
                            .fontWeight(.semibold)
                            .multilineTextAlignment(.center)
                        Text("Album: \(model.currentAlbum?.name ?? "None")")
                        .font(.headline)
                            .fontWeight(.semibold)
                            .multilineTextAlignment(.center)
                        HStack {
                            Text("Size: \(model.size)")
                            Text("Total Size: \(model.total)")
                        }
                    })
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

class AlbumArtistFileModel: ObservableObject, AlbumArtistFileListener {
    var server: MPDServer? = nil
    var details: [(album: Album, uri: String)] = []
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    var connectionPool: MPDConnectionPool? = nil

    func setConnectionPool(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }

    func fetch() async {
        guard let connectionPool = connectionPool else {
            await ErrorModel.shared.showError("MPD Connection Pool not set")
            return
        }
        let client = GetAlbumsArtistsSongHandler(connectionPool: connectionPool)
        client.get(listener: self)
    }
    
    func onComplete(details: [(album: Album, uri: String)]) {
        for detail in details {
            if !albumArtFileExists(detail.album) {
                self.details.append(detail)
            }
        }
    }
    
    func onError(_ error: String) {
        Task { @MainActor in
            ErrorModel.shared.showError(error)
        }
    }
}
