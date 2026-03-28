//
//  SongSearchCell.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 6/7/25.
//

import SwiftUI

struct SongSearchCell: View {
    let artwork: Image?
    let connectionPool: MPDConnectionPool
    @State private var isPressed = false

    init(_ song: Song, connectionPool: MPDConnectionPool) {
        self.song = song
        self.artwork = loadAlbumArtForSong(song: song)
        self.connectionPool = connectionPool
    }
    
    let song: Song
    
    var body: some View {
        HStack {
            if let image = artwork {
                VStack {
                    Spacer()
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 75, height: 75)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Spacer()
                }
            } else {
                VStack {
                    Spacer()
                    Image("cd-large")
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 75, height: 75)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Spacer()
                }
            }
            VStack(alignment: .leading) {
                Text(song.title)
                    .lineLimit(1)
                    .foregroundColor(.primary)
                Text(song.artist)
                    .lineLimit(1)
                    .foregroundColor(.secondary)
                    .padding(.top, -4.0)
                Text(song.album)
                    .lineLimit(1)
                    .foregroundColor(.secondary)
                    .padding(.top, -4.0)
            }
            Spacer()
            Button {
                
            } label: {
                Label("", systemImage: "ellipsis")
            }
            .buttonStyle(BorderlessButtonStyle())
        }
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
}
