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

import Foundation
import SwiftUI
import UIKit

extension String {
    func trim() -> String {
        return self.trimmingCharacters(in: .whitespaces)
    }
}

extension String {
    func deletePrefix(_ prefix: String) -> String {
        guard self.hasPrefix(prefix) else { return self }
        return String(self.dropFirst(prefix.count))
    }
}

extension Image {
    /// Initializes a SwiftUI `Image` from data.
    init?(data: Data) {
        if let uiImage = UIImage(data: data) {
            self.init(uiImage: uiImage)
        } else {
            return nil
        }
    }
}

var documentsUrl: URL {
    return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
}

func createAlbumArtDir() {
    let dirURL = documentsUrl.appendingPathComponent("mpd_album_art")
    do {
        if !FileManager.default.fileExists(atPath: dirURL.relativePath) {
            try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true, attributes: nil)
            //print("Album Art Directory created: \(dirURL)")
        } else {
            //print("Album Art Directory exists: \(dirURL)")
            var count: Int = 0;
            try FileManager.default.contentsOfDirectory(atPath: dirURL.relativePath).forEach {file in
                //print(file)
                count += 1
            }
            //print("total files: \(count)")
        }
    } catch {
        print("Error creating directory : \(error)")
    }
}

func getAlbumArtFileName(album: Album) -> String {
    var fileName = "\(album.artist)_\(album.name)"
    do {
        let rg = try Regex("[^a-z0-9]").ignoresCase(true)
        fileName = fileName.replacing(rg, with: "_");
        fileName = "albumart_\(fileName).png"
    } catch {
    }
    return fileName
}

func loadAlbumArt(album: Album) -> Image? {
    let fileName = getAlbumArtFileName(album: album)
    let fileURL = documentsUrl.appendingPathComponent("mpd_album_art").appendingPathComponent(fileName)
    do {
        let imageData = try Data(contentsOf: fileURL)
        return Image(data: imageData)
    } catch {
    }
    return Image("cd-large")
}

func loadAlbumArtForArtist(artist: Artist) -> Image? {
    var fileName = "\(artist.name)"
    var image: Image?
    do {
        let rg = try Regex("[^a-z0-9]").ignoresCase(true)
        fileName = fileName.replacing(rg, with: "_");
        fileName = "albumart_\(fileName)"
        let dirURL = documentsUrl.appendingPathComponent("mpd_album_art")

        try FileManager.default.contentsOfDirectory(atPath: dirURL.relativePath).forEach {file in
            if file.hasPrefix(fileName) {
                let fileURL = dirURL.appendingPathComponent(file)
                do {
                    let imageData = try Data(contentsOf: fileURL)
                    image = Image(data: imageData)
                    return
                } catch {
                }
            }
        }
    } catch {
    }
    return image
}

func loadAlbumArtForSong(song: Song) -> Image {
    var fileName = "\(song.artist)_\(song.album)"
    do {
        let rg = try Regex("[^a-z0-9]").ignoresCase(true)
        fileName = fileName.replacing(rg, with: "_");
        fileName = "albumart_\(fileName).png"
    } catch {
    }
    let fileURL = documentsUrl.appendingPathComponent("mpd_album_art").appendingPathComponent(fileName)
    do {
        let imageData = try Data(contentsOf: fileURL)
        return Image(data: imageData) ?? Image("cd-large")
    } catch {
    }
    return Image("cd-large")
}

func convertTime(_ time: Float) -> String {
    let t = floor(time)
    let minutes = floor(time / 60)
    let seconds = t - minutes * 60
    return String(format: "%01d:%02d", Int(minutes), Int(seconds))
}

func toBase64(_ string: String) -> String {
    let encoded = encodeURIComponent(string)
    return Data(encoded!.utf8).base64EncodedString()
}

func fromBase64(_ string: String) -> String? {
    guard let data = Data(base64Encoded: string) else { return nil }
    let decoded = decodeURIComponent(String(data: data, encoding: .utf8)!)
    return decoded
}

func encodeURIComponent(_ string: String) -> String? {
    let characterSet = NSMutableCharacterSet.urlQueryAllowed
    return string.addingPercentEncoding(withAllowedCharacters: characterSet)
}

func decodeURIComponent(_ string: String) -> String? {
    return string.removingPercentEncoding
}

func cleanse(_ string: String) -> String {
    do {
        let rg = try Regex("\"")
        let cleansed = string.replacing(rg, with: "\\\"");
        return cleansed
    } catch {
    }
    return string
}

func writeAlbumArtToFile(data: Data, filename: String) {
    let fileURL = documentsUrl.appendingPathComponent("mpd_album_art").appendingPathComponent(filename)
    do {
        if !FileManager.default.fileExists(atPath: fileURL.path) {
             let success = FileManager.default.createFile(atPath: fileURL.path, contents: nil, attributes: nil)
             if !success {
                 print("Error creating file at: \(fileURL.path)")
                 return
             }
        }
        guard let fileHandle = FileHandle(forWritingAtPath: fileURL.path) else {
            print("Error writing to file at: \(fileURL.path)")
            return
        }
        defer {
            try? fileHandle.close()
        }
        try fileHandle.seekToEnd()
        try fileHandle.write(contentsOf:data)
        try fileHandle.synchronize()
    } catch {
        print("Error writing to file: \(error)")
    }
}

func albumArtFileExists(_ album: Album) -> Bool {
    var filename = "\(album.artist)_\(album.name)"
    do {
        let rg = try Regex("[^a-z0-9]").ignoresCase(true)
        filename = filename.replacing(rg, with: "_");
        filename = "albumart_\(filename).png"
        let fileURL = documentsUrl.appendingPathComponent("mpd_album_art").appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: fileURL.path)
    } catch {
        return false
    }
}
