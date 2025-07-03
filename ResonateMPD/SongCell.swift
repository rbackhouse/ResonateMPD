//
//  SongCell.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 5/3/25.
//

import SwiftUI

struct SongCell: View {
    init(_ song: Song) {
        self.song = song
    }
    
    let song: Song
    
    var body: some View {
        MusicItemCell(
            title: "\(song.track) : \(song.title)",
            subtitle: convertTime(song.duration),
            showEllipsis: true,
            artwork: nil,
            showArtwork: false
        )
    }
}

