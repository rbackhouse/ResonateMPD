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

import NIO
import Foundation

protocol MPDAlbumArtListener {
    func onInit(version: String)
    func onData(data: Data)
    func onMeta(meta: String)
    func onError(err: String)
}

enum LoadingState: String, CaseIterable, Identifiable {
    case idle, connecting, loading
    var id: Self { self }
}

class MPDAlbumArtConnection {
    var host: String = ""
    var port: Int = 6600
    var channel: Channel!
    var eventLoopGroup: MultiThreadedEventLoopGroup
    
    init(host: String, port: Int) {
        self.host = host
        self.port = port
        self.eventLoopGroup = MultiThreadedEventLoopGroup(
            numberOfThreads: System.coreCount
        )
    }
    
    func connect(delegate: MPDAlbumArtListener?) throws {
        let bootstrap = ClientBootstrap(group: self.eventLoopGroup)
            .channelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
            .channelInitializer { channel in {
                let handler = AlbumArtMsgHandler()
                handler.delegate = delegate
                return channel.pipeline.addHandler(handler)
            }()
            }
        print("MPD album art client connecting to \(host):\(port)")
        self.channel = try bootstrap.connect(host: self.host, port: self.port).wait()
        print("MPD album art client connected to \(host):\(port)")
    }
    
    func getAlbumArtData(_ uri: String, offset: Int, isEmbedded: Bool) throws {
        var message = ""
        if isEmbedded {
            message.append("readpicture ")
        } else {
            message.append("albumart ")
        }
        message.append("\"\(uri)\"")
        message.append(" ")
        message.append(String(offset))
        message.append("\n")
        print(message)
        var command: String = "command_list_begin\n"
        command += "binarylimit 524288\n"
        command += message
        command += "command_list_end\n"

        var buffer = self.channel.allocator.buffer(capacity: command.utf8.count)
        buffer.writeString(message)
        let _ = self.channel.writeAndFlush(buffer)
    }
    
    func disconnect() throws  -> EventLoopFuture<Void> {
        print("MPD album art client disconnecting from \(host):\(port)")
        let f = self.channel.close(mode: CloseMode.all)
        return f
    }
}

final class AlbumArtMsgHandler: ChannelInboundHandler {
    typealias InboundIn = ByteBuffer
    typealias OutboundOut = ByteBuffer
    var delegate: MPDAlbumArtListener?

    var buffer = [UInt8]()
    var binaryFound = false
    var binaryOffset: Int = -1
    var binarySize: Int = -1
    var binaryTxt: String = ""
    
    func findInit() -> Bool {
        let data = String(bytes: self.buffer, encoding: String.Encoding.utf8)
        let response = data ?? ""
        return response.hasPrefix("OK MPD")
    }
    
    func findBinary() {
        if binaryFound {
            return
        }
        let binarymsg: [UInt8] = [0x62, 0x69, 0x6e, 0x61, 0x72, 0x79, 0x3a, 0x20];
        
        var idx = -1
        for i in 0...(self.buffer.count - binarymsg.count) {
            let subArray = Array(self.buffer[i..<i + binarymsg.count])
            if subArray == binarymsg {
                idx = i
                break
            }
        }
        if idx > -1 {
            //print("binary found at: \(idx)")
            var cridx = -1
            for i in idx...(self.buffer.count) {
                let c = self.buffer[i]
                if c == 0x0A {
                    binaryTxt = String(bytes: self.buffer[0..<i], encoding: String.Encoding.utf8) ?? ""
                    //print("binaryTxt: [\(binaryTxt)]")
                    cridx = i
                    break
                }
            }
            if cridx > -1 && !binaryTxt.isEmpty {
                let sizeTxt = String(bytes: self.buffer[idx+8..<cridx], encoding: String.Encoding.utf8) ?? ""
                self.binarySize = Int(sizeTxt) ?? 0
                self.binaryOffset = cridx
                self.binaryFound = true
            }
        }
    }
    
    func findBufferEnd() -> Bool {
        let length = self.buffer.count
        let b1 = self.buffer[length-1];
        let b2 = self.buffer[length-2];
        let b3 = self.buffer[length-3];
        //print(String(format: "Last 3: %02hhx %02hhx %02hhx", b1, b2, b3))
        if (b1 == 0x0a && b2 == 0x4b && b3 == 0x4f) {
            if (length > 3) {
                let b4 = self.buffer[length-4];
                //print(String(format: "Last 4: %02hhx %02hhx %02hhx %02hhx", b1, b2, b3, b4))
                if (b4 == 0x0a) {
                    return true;
                } else {
                    return false;
                }
            } else {
                return true;
            }
        } else {
            return false;
        }
    }

    
    func findError() -> Bool {
        let data = String(bytes: self.buffer, encoding: String.Encoding.utf8)
        let response = data ?? ""
        let err = response.hasPrefix("ACK [")
        return err
    }
    
    func channelRead(
        context: ChannelHandlerContext,
        data: NIOAny
    ) {
        let input = self.unwrapInboundIn(data)
        let bytes = input.getBytes(at: 0, length: input.readableBytes)
        if self.buffer.isEmpty &&  bytes?.count == 3 {
            let b1 = bytes![2];
            let b2 = bytes![1];
            let b3 = bytes![0];
            if (b1 == 0x0a && b2 == 0x4b && b3 == 0x4f) {
                delegate?.onError(err: "No Data")
                return
            }
        }
        self.buffer.append(contentsOf: bytes ?? [])
        //print("bytes read: \((bytes ?? []).count) total: \(self.buffer.count)")
        findBinary()
        
        if findBufferEnd() {
            //print("Found buffer end")
            if binaryFound {
                delegate?.onMeta(meta: binaryTxt)
                let data = Data(self.buffer[self.binaryOffset+1..<(self.binaryOffset+1 + self.binarySize)])
                delegate?.onData(data: data)
                binaryFound = false
            }
            self.buffer.removeAll()
        }

        if findInit() {
            //print("Found init")
            let data = String(bytes: self.buffer, encoding: String.Encoding.utf8) ?? ""
            self.buffer.removeAll()
            delegate?.onInit(version: data)
        }
            

        if findError() {
            let err = String(bytes: buffer, encoding: String.Encoding.utf8)
            print("MPD Error: \(err ?? "Unknown")")
            delegate?.onError(err: err ?? "Unknown")
            self.buffer.removeAll()
        }
    }
    
    func errorCaught(
        context: ChannelHandlerContext,
        error: Error
    ) {
        print("Error: \(error)")
        context.close(promise: nil)
    }
    
    func channelActive(context: ChannelHandlerContext) {
    }
    
    func channelInactive(context: ChannelHandlerContext) {
    }
    
    func channelReadComplete(context: ChannelHandlerContext) {
        context.flush()
    }
}

struct CurrentAlbumArt {
    var uri: String = ""
    var album: Album
    var offset: Int = 0
    var totalSize: Int = 0
    var metaSize: Int = 0
}

class AlbumArtModel: ObservableObject, MPDAlbumArtListener {
    var connection: MPDAlbumArtConnection?
    var albums: [(album:Album, uri:String)] = []
    var current: CurrentAlbumArt? = nil
    var downloadType: DownloadType = DownloadType.dirfile

    @Published var currentAlbum: Album? = nil
    @Published var size: Int = 0
    @Published var total: Int = 0
    @Published var loadingState: LoadingState = .idle

    @Published var listCount: Int = 0
    
    func setServer(server: MPDServer) {
        self.connection = MPDAlbumArtConnection(host: server.host, port: server.port)
    }

    func loadSingle(uri: String, album: Album) {
        loadForAlbums(albums: [(album:album, uri:uri)])
    }
    
    func loadForAlbums(albums: [(album:Album, uri:String)]) {
        loadingState = .connecting
        guard let conn = self.connection else { return }
        self.albums = albums
        let album = self.albums.remove(at: 0)
        currentAlbum = album.album
        current = CurrentAlbumArt(uri: album.uri, album: album.album)
        do {
            try conn.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    func stop() {
        albums.removeAll()
    }
    
    func onInit(version: String) {
        guard let c = current else { return }
        guard let conn = self.connection else { return }
        Task { @MainActor in
            loadingState = .loading
        }
        do {
            try conn.getAlbumArtData(c.uri, offset: c.offset, isEmbedded: downloadType == DownloadType.embedded)
        } catch {
            print(error)
        }
    }
    
    func onMeta(meta: String) {
        guard var c = current else { return }
        guard let conn = self.connection else { return }

        let lines = meta.split(whereSeparator: \.isNewline)
        var binarySize: Int = 0
        for line in lines {
            if line.hasPrefix(Prefixes.SIZE_PREFIX) {
                let value = String(line.dropFirst(Prefixes.SIZE_PREFIX.count))
                c.metaSize = Int(value) ?? 0
            } else if line.hasPrefix(Prefixes.BINARY_PREFIX) {
                let value = String(line.dropFirst(Prefixes.BINARY_PREFIX.count))
                binarySize = Int(value) ?? 0
            }
        }

        c.offset += binarySize
        current = c

        //print("size = \(c.metaSize), binarySize = \(binarySize) offset = \(c.offset)")
        if (c.offset < c.metaSize) {
            do {
                try conn.getAlbumArtData(c.uri, offset: c.offset, isEmbedded: downloadType == DownloadType.embedded)
            } catch {
                print(error)
            }
        }
    }
    
    func onData(data: Data) {
        guard var c = current else { return }

        let fileName = getAlbumArtFileName(album: c.album)

        writeAlbumArtToFile(data: data, filename: fileName)
        c.totalSize += data.count
        current = c

        //print("Writing albumart data to \(fileName) size of data = \(data.count) total size = \(c.totalSize)")

        self.onStatus(size: c.totalSize, totalSize: c.metaSize)
        if c.totalSize == c.metaSize {
            self.onComplete(uri: c.uri, album: c.album)
        }
    }
    
    func onError(err: String) {
        self.onError(err)
    }
    
    func onStatus(size: Int, totalSize: Int) {
        Task { @MainActor in
            self.size = size
            self.total = totalSize
        }
    }

    func onComplete(uri: String, album: Album) {
        //print("Album Art loaded for Album: \(album.name) Artist: \(album.artist)")
        guard let conn = self.connection else { return }

        if self.albums.count > 0 {
            let album = self.albums.remove(at: 0)
            Task { @MainActor in
                listCount = self.albums.count
                currentAlbum = album.album
                current = CurrentAlbumArt(uri: album.uri, album: album.album)
                try conn.getAlbumArtData(album.uri, offset: 0, isEmbedded: downloadType == DownloadType.embedded)
            }
        } else {
            do {
                Task { @MainActor in
                    loadingState = .idle
                }
                let _ = try conn.disconnect()
            } catch {
                print(error)
            }
        }
    }
    
    func onError(_ error: String) {
        print("Error: \(error) loading art for \(currentAlbum?.name ?? "unknown album")" )
        guard let conn = self.connection else { return }

        if self.albums.count > 0 {
            let album = self.albums.remove(at: 0)
            Task { @MainActor in
                listCount = self.albums.count
                currentAlbum = album.album
                current = CurrentAlbumArt(uri: album.uri, album: album.album)
                try conn.getAlbumArtData(album.uri, offset: 0, isEmbedded: downloadType == DownloadType.embedded)
            }
        } else {
            do {
                Task { @MainActor in
                    loadingState = .idle
                }
                let _ = try conn.disconnect()
            } catch {
                print(error)
            }
        }
    }
}
