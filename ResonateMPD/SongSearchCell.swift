//
//  SongSearchCell.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 6/7/25.
//

import SwiftUI

struct SongSearchCell: View {
    init(_ song: Song) {
        self.song = song
    }
    
    let song: Song
    
    var body: some View {
        MusicItemCell(
            title: song.title,
            subtitle: "",
            showEllipsis: true,
            artwork: loadAlbumArtForSong(song: song),
            showArtwork: true
        )
    }
}
