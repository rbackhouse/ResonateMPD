//
//  SongSearchCell.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 6/7/25.
//

import SwiftUI

struct SongSearchCell: View {
    let artwork: Image?
    
    init(_ song: Song) {
        self.song = song
        self.artwork = loadAlbumArtForSong(song: song)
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
    }
}
