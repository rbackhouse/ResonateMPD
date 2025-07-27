//
//  MusicItemCell.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 4/26/25.
//

import SwiftUI

struct MusicItemCell: View {
    let title: String
    let subtitle: String
    let showEllipsis: Bool
    let artwork: Image?
    let showArtwork: Bool
    var body: some View {
        HStack {
            if showArtwork {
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
            }
            VStack(alignment: .leading) {
                Text(title)
                    .lineLimit(1)
                    .foregroundColor(.primary)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .lineLimit(1)
                        .foregroundColor(.secondary)
                        .padding(.top, -4.0)
                }
            }
            if showEllipsis {
                Spacer()
                Button {
                    
                } label: {
                    Label("", systemImage: "ellipsis")
                }
                .buttonStyle(BorderlessButtonStyle())
            }
        }
    }
}
