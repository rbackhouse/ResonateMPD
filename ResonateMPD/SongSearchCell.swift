/*
* The MIT License (MIT)
*
* Copyright (c) 2026 Richard Backhouse
*
* Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"),
* to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense,
* and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
*
* The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
*
* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
* FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
* LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
* DEALINGS IN THE SOFTWARE.
*/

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
