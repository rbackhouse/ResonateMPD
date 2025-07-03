//
//  ArtistCell.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 4/26/25.
//

import SwiftUI

struct ArtistCell: View {
    init(_ artist: Artist) {
        self.artist = artist
    }
    
    let artist: Artist
    
    var body: some View {
        MusicItemCell(
            title: artist.name,
            subtitle: "",
            showEllipsis: false,
            artwork:loadAlbumArtForArtist(artist:artist),
            showArtwork: true
        )
    }
}
