//
//  AlbumCell.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 4/27/25.
//

import SwiftUI

struct AlbumCell: View {
    init(_ album: Album) {
        self.album = album
    }
    
    let album: Album
    
    var body: some View {
        MusicItemCell(
            title: album.name,
            subtitle: album.artist,
            showEllipsis: false,
            artwork: loadAlbumArt(album: album),
            showArtwork: true
        )
    }
}
