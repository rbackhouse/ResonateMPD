//
//  Playlists.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 4/27/25.
//

import SwiftUI

struct Playlists: View {
    @Binding var server: MPDServer
    @EnvironmentObject var playlistsModel: PlaylistsModel

    var body: some View {
        List {
            ForEach(playlistsModel.playlists) { playlist in
                NavigationLink(destination: PlaylistDetails(server: server, playlist: playlist)) {
                    PlaylistCell(playlist)
                }
            }
        }
        .onAppear {
            Task {
                await playlistsModel.fetchPlaylists()
            }
        }
    }
}

class PlaylistsModel: ObservableObject, PlaylistsListener {
    @Published var playlists: [Playlist] = []
    var server: MPDServer? = nil
    
    func setServer(server: MPDServer) {
        self.server = server
    }
    
    func fetchPlaylists() async {
        let client = GetAllPlaylistsClient(host: self.server?.host ?? "127.0.0.1", port: self.server?.port ?? 6600)
        client.getAllPlaylists(listener: self)
    }
    
    func onPlaylistsReceived(_ playlists: [Playlist]) {
        Task { @MainActor in
            self.playlists = playlists
        }
    }
    
    func onError(_ error: String) {
        ErrorModel.shared.showError(error)
    }
}
