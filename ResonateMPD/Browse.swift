//
//  Browse.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/24/25.
//

import SwiftUI

struct Browse: View {
    @Binding var server: MPDServer

    @State private var visibility: NavigationSplitViewVisibility = .all
    @StateObject private var artistsModel = ArtistsModel()
    @StateObject private var albumsModel = AlbumsModel()
    @StateObject private var genresModel = GenresModel()
    @StateObject private var playlistsModel = PlaylistsModel()
    @Binding var isShowingSheet: Bool

    var body: some View {
        HStack(alignment: .top) {
            Text("Browse")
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
        NavigationSplitView(columnVisibility: $visibility) {
            List {
                NavigationLink(destination: Artists(server: $server).environmentObject(artistsModel)) {
                    Label(" Artists", systemImage: "music.microphone").font(.title3).padding(.top, 5).padding(.bottom, 5)
                }
                NavigationLink(destination: Albums(server: $server).environmentObject(albumsModel)) {
                    Label(" Albums", systemImage: "rectangle.stack").font(.title3).padding(.top, 5).padding(.bottom, 5)
                }
                NavigationLink(destination: Genres(server: $server).environmentObject(genresModel)) {
                    Label(" Genres", systemImage: "guitars").font(.title3).padding(.top, 5).padding(.bottom, 5)
                }
                NavigationLink(destination: Playlists(server: $server).environmentObject(playlistsModel)) {
                    Label(" Playlists", systemImage: "music.note.list").font(.title3).padding(.top, 5).padding(.bottom, 5)
                }
            }
        } detail: {
            Artists(server:$server).environmentObject(artistsModel)
        }
        .onAppear {
            artistsModel.setServer(server: server)
            albumsModel.setServer(server: server)
            genresModel.setServer(server: server)
            playlistsModel.setServer(server: server)

            Task {
                await artistsModel.fetchArtists()
                await albumsModel.fetchAlbums()
                await genresModel.fetchAGenres()
                //await playlistsModel.fetchPlaylists()
            }
        }
        .onChange(of: server) {
            print(">>> Browse Server changed")
            artistsModel.setServer(server: server)
            albumsModel.setServer(server: server)
            playlistsModel.setServer(server: server)

            Task {
                await artistsModel.fetchArtists()
                await albumsModel.fetchAlbums()
                await playlistsModel.fetchPlaylists()
            }
        }
    }
    
    private func showConnectionsSheet() {
        isShowingSheet = true
    }
}
