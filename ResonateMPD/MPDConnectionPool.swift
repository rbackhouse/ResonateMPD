//
//  MPDConnectionPool.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 7/13/25.
//

import Foundation
import NIO
import Logging
import Atomics

protocol MPDProxy {
    func onResponse(data: String)
    func onError(err: String)
}

class MPDPooledClient: MPDProxy {
    var connectionPool: MPDConnectionPool
    
    init(connectionPool: MPDConnectionPool) {
        self.connectionPool = connectionPool
    }
    
    func onResponse(data: String) {}
    
    func onError(err: String) {}
}

class PoolListener: MPDListener {
    var proxy: MPDProxy!
    var majorVersion: Int = 0
    var minorVersion: Int = 0

    func setProxy(_ proxy: MPDProxy) {
        self.proxy = proxy
    }
    
    func onResponse(data: String) {
        proxy.onResponse(data: data)
    }
    
    func onResponseError() {}
    
    func onError(err: String) {
        proxy.onError(err: err)
    }
    
    func onInit(version: String) {
        let suffix = version.suffix(7)
        let split = suffix.split(separator: ".")
        let majorVersion = Int(split[1])
        let minorVersion = Int(split[2])
        print("Connected to MPD \(majorVersion ?? 0).\(minorVersion ?? 0)")
    }
    
    func onStateChange(msg: String) {}
    
    func nnPauseResume() {}
    
    func onTimeout() {}
}


class MPDConnectionSource: ConnectionPoolSource {
    var connectionsCreated: ManagedAtomic<Int>
    let server: MPDServer

    init(server: MPDServer) {
        self.connectionsCreated = .init(0)
        self.server = server
    }
        
    func makeConnection(logger: Logger, on eventLoop: EventLoop) -> EventLoopFuture<MPDPooledConnection> {
        let conn = MPDPooledConnection(on: eventLoop, server: server)
        self.connectionsCreated.wrappingIncrement(by: 1, ordering: .relaxed)
        return conn.connect()
    }
}

class MPDPooledConnection: ConnectionPoolItem, AtomicReference {
    var isClosed: Bool
    let eventLoop: EventLoop
    var mpdConnection: MPDConnection
    var listener: PoolListener

    init(on eventLoop: EventLoop, server: MPDServer) {
        self.eventLoop = eventLoop
        self.isClosed = false
        self.listener = PoolListener()
        
        self.mpdConnection = MPDConnection(host: server.host, port: server.port)
    }
    
    func connect() -> EventLoopFuture<MPDPooledConnection> {
        let cf = self.mpdConnection.connectAsync(delegate: self.listener)
        let mcf = cf.flatMap { Channel in
            return self.eventLoop.makeSucceededFuture(self)
        }
        return mcf
    }
    
    func runCommand(_ proxy: MPDProxy, cmd: String) throws {
        self.listener.setProxy(proxy)
        do {
            try self.mpdConnection.writeMessage(cmd)
        } catch {
            print(error)
        }
    }
    
    func close() -> EventLoopFuture<Void> {
        self.isClosed = true
        do {
            try self.mpdConnection.disconnect()
        } catch {
            print(error)
        }
        return self.eventLoop.makeSucceededFuture(())
    }
    
    func getMajorVersion() -> Int {
        return self.listener.majorVersion
    }
    
    func getMinorVersion() -> Int {
        return self.listener.minorVersion
    }
}

class MPDConnectionPool {
    let pool: EventLoopConnectionPool<MPDConnectionSource>
    let id: UUID

    init(server: MPDServer) {
        id = UUID()
        print("new pool ["+id.uuidString+"]")
        let poolSource = MPDConnectionSource(server: server)
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)

        self.pool = EventLoopConnectionPool(
            source: poolSource,
            maxConnections: 2,
            on: group.any()
        )
    }
    
    deinit {
        print("pool deleted ["+id.uuidString+"]")
    }
    
    func getConnection() throws -> MPDPooledConnection {
        let connection = try self.pool.requestConnection().wait()
        return connection
    }
    
    func release(connection: MPDPooledConnection) {
        self.pool.releaseConnection(connection)
    }
    
    func close() {
        let _ = self.pool.close()
    }
}

class GetAllArtistsHandler: MPDPooledClient {
    var listener: ArtistsListener?
    var connection: MPDPooledConnection?
    
    func getAllArtists(listener: ArtistsListener?) {
        self.listener = listener
        do {
            self.connection = try connectionPool.getConnection()
            try self.connection!.runCommand(self, cmd:"list artist\n")
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onResponse(data: String) {
        var artists: [Artist] = []
        let lines = data.split(whereSeparator: \.isNewline)
        for line in lines {
            var artist = Artist(id: UUID(), name: "", tags: [])
            if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                var name = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
                name = name.trim()
                if !name.isEmpty {
                    artist.name = name
                    artists.append(artist)
                }
            }
        }
        artists.sort{ $0.name < $1.name }
        self.listener?.onArtistsReceived(artists)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class GetAllAlbumsHandler : MPDPooledClient {
    var listener: AlbumsListener?
    var useAlbumArtist: Bool = false
    var sortByArtist: Bool = false
    var connection: MPDPooledConnection?

    func getAllAlbums(listener: AlbumsListener?, useAlbumArtist: Bool = false, sortByArtist: Bool = false) {
        self.listener = listener
        self.sortByArtist = sortByArtist
        self.useAlbumArtist = useAlbumArtist
        
        do {
            self.connection = try connectionPool.getConnection()
            var cmd = "list album group "
            if self.useAlbumArtist {
                cmd += "albumartist\n"
            } else {
                cmd += "artist\n"
            }

            try self.connection!.runCommand(self, cmd: cmd)
        } catch  {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onResponse(data: String) {
        var albums: [Album] = []
        let lines = data.split(whereSeparator: \.isNewline)
        var currentArtist: String = ""
        for line in lines {
            var album = Album(id: UUID(), name: "", artist: "")
            if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                var artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
                artist = artist.trim()
                if !artist.isEmpty {
                    currentArtist = artist
                }
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                var artist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
                artist = artist.trim()
                if !artist.isEmpty {
                    currentArtist = artist
                }
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX_NO_SPACE) {
                var name = String(line.dropFirst(Prefixes.ALBUM_PREFIX_NO_SPACE.count))
                name = name.trim()
                album.name = name
                album.artist = currentArtist
                albums.append(album)
            }
        }
        if self.sortByArtist {
            albums.sort{ $0.artist < $1.artist }
        } else {
            albums.sort{ $0.name < $1.name }
        }

        self.listener?.onAlbumsReceived(albums)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class GetAllPlaylistsHandler: MPDPooledClient {
    var listener: PlaylistsListener?
    var connection: MPDPooledConnection?

    func getAllPlaylists(listener: PlaylistsListener?) {
        self.listener = listener
        do {
            self.connection = try connectionPool.getConnection()
            try self.connection!.runCommand(self, cmd:"listplaylists\n")
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onResponse(data: String) {
        var playlists: [Playlist] = []
        let lines = data.split(whereSeparator: \.isNewline)
        for line in lines {
            var playlist = Playlist(id: UUID(), name: "")
            if line.hasPrefix(Prefixes.PLAYLIST_PREFIX) {
                var name = String(line.dropFirst(Prefixes.PLAYLIST_PREFIX.count))
                name = name.trim()
                if !name.isEmpty {
                    playlist.name = name
                    playlists.append(playlist)
                }
            }
        }
        playlists.sort{ $0.name < $1.name }
        self.listener?.onPlaylistsReceived(playlists)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class GetAlbumsForArtistHandler: MPDPooledClient {
    var listener: AlbumsListener?
    var connection: MPDPooledConnection?
    var artist: Artist?

    func getAlbumsForArtists(artist: Artist, listener: AlbumsListener?) {
        self.artist = artist
        self.listener = listener
        do {
            self.connection = try connectionPool.getConnection()
            var artistName = self.artist?.name ?? ""
            artistName = cleanse(artistName)

            try self.connection!.runCommand(self, cmd: "list album artist \"\(artistName)\"\n")
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onResponse(data: String) {
        var albums: [Album] = []
        let lines = data.split(whereSeparator: \.isNewline)
        var currentArtist: String = ""
        var album = Album(id: UUID(), name: "", artist: "")
        for line in lines {
            if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                var artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
                artist = artist.trim()
                if !artist.isEmpty {
                    currentArtist = artist
                }
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                var artist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
                artist = artist.trim()
                if !artist.isEmpty {
                    currentArtist = artist
                }
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX_NO_SPACE) {
                var name = String(line.dropFirst(Prefixes.ALBUM_PREFIX_NO_SPACE.count))
                name = name.trim()
                album.name = name
                album.artist = self.artist?.name ?? currentArtist
                albums.append(album)
                album = Album(id: UUID(), name: "", artist: "")
            }
        }
        albums.sort{ $0.name < $1.name }

        self.listener?.onAlbumsReceived(albums)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class GetSongsForAlbumHandler: MPDPooledClient {
    var listener: SongsListener?
    var connection: MPDPooledConnection?
    var artist: Artist?
    var album: Album?
    
    func getSongsForAlbum(artist: Artist, album: Album, listener: SongsListener?) {
        self.listener = listener
        self.album = album
        self.artist = artist
        
        do {
            self.connection = try connectionPool.getConnection()
            var albumName = self.album?.name ?? ""
            var artistName = self.artist?.name ?? ""
            albumName = cleanse(albumName)
            artistName = cleanse(artistName)
            try self.connection!.runCommand(self, cmd: "find album \"\(albumName)\" artist \"\(artistName)\" \n")
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onResponse(data: String) {
        var songs: [Song] = []
        let lines = data.split(whereSeparator: \.isNewline)
        var song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
        for line in lines {
            print(line)
            if line.hasPrefix(Prefixes.TITLE_PREFIX) {
                song.title = String(line.dropFirst(Prefixes.TITLE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                song.artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                song.albumArtist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.TRACK_PREFIX) {
                let track = String(line.dropFirst(Prefixes.TRACK_PREFIX.count))
                if let intValue = Int(track) {
                    song.track = intValue
                }
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                song.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                song.b64file = toBase64(song.file)
            } else if line.hasPrefix(Prefixes.DURATION_PREFIX) {
                let duration = String(line.dropFirst(Prefixes.DURATION_PREFIX.count))
                if let value = Float(duration) {
                    song.duration = value
                }
                songs.append(song)
                song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
            }
        }
        
        self.listener?.onSongsReceived(songs)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class GetQueueHandler: MPDPooledClient {
    var listener: QueueListener?
    var connection: MPDPooledConnection?
    var playlistname: String?

    func getQueue(listener: QueueListener?, playlistname: String?) {
        self.listener = listener
        self.playlistname = playlistname
        do {
            self.connection = try connectionPool.getConnection()
            if self.playlistname != nil {
                try self.connection!.runCommand(self, cmd: "listplaylistinfo \"\(self.playlistname!)\"\n")
            } else {
                try self.connection!.runCommand(self, cmd: "playlistinfo\n")
            }
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }

    override func onResponse(data: String) {
        var songs: [Song] = []
        let lines = data.split(whereSeparator: \.isNewline)
        var song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
        for line in lines {
            if line.hasPrefix(Prefixes.TITLE_PREFIX) {
                song.title = String(line.dropFirst(Prefixes.TITLE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                song.artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                song.albumArtist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.TRACK_PREFIX) {
                let track = String(line.dropFirst(Prefixes.TRACK_PREFIX.count))
                if let intValue = Int(track) {
                    song.track = intValue
                }
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                song.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                song.b64file = toBase64(song.file)
            } else if line.hasPrefix(Prefixes.DURATION_PREFIX) {
                let duration = String(line.dropFirst(Prefixes.DURATION_PREFIX.count))
                if let value = Float(duration) {
                    song.duration = value
                }
                if self.playlistname != nil {
                    songs.append(song)
                    song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
                }
            } else if (line.hasPrefix(Prefixes.TIME_PREFIX)) {
                let time = String(line.dropFirst(Prefixes.TIME_PREFIX.count))
                if let intValue = Int(time) {
                    song.time = intValue
                }
            } else if (line.hasPrefix(Prefixes.ID_PREFIX)) {
                let qid = String(line.dropFirst(Prefixes.ID_PREFIX.count))
                if let intValue = Int(qid) {
                    song.qid = intValue
                }
                songs.append(song)
                song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
            } else if (line.hasPrefix(Prefixes.POS_PREFIX)) {
                let pos = String(line.dropFirst(Prefixes.POS_PREFIX.count))
                if let intValue = Int(pos) {
                    song.position = intValue
                }
            } else if (line.hasPrefix(Prefixes.NAME_PREFIX)) {
                song.name = String(line.dropFirst(Prefixes.NAME_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                var name = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
                name = name.trim()
                song.album = name
            }
        }
        
        self.listener?.onQueueReceived(songs)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class GetStatusHandler: MPDPooledClient {
    var listener: StatusListener?
    var connection: MPDPooledConnection?

    func getStatus(listener: StatusListener?) {
        self.listener = listener
        
        do {
            self.connection = try connectionPool.getConnection()
            var command: String = "command_list_begin\n"
            command += "status\n"
            command += "currentsong\n"
            command += "replay_gain_status\n"
            command += "command_list_end\n"

            try self.connection!.runCommand(self, cmd: command)
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)
        var currentSong = CurrentSong(name: "", date: "", file: "", b64file: "")
        var status = Status(
            currentSong: currentSong,
            title: "",
            album: "",
            artist: "",
            replayGainMode: "",
            bitrate: "",
            audio: "", state: "",
            time: 0,
            duration: 0,
            elapsed: 0,
            volume: 0)
        for line in lines {
            if line.hasPrefix(Prefixes.TITLE_PREFIX) {
                status.title = String(line.dropFirst(Prefixes.TITLE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                status.artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                status.album = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
            } else if line.hasPrefix(Prefixes.REPLAY_GAIN_MODE) {
                status.replayGainMode = String(line.dropFirst(Prefixes.REPLAY_GAIN_MODE.count))
            } else if line.hasPrefix(Prefixes.AUDIO_PREFIX) {
                status.audio = String(line.dropFirst(Prefixes.AUDIO_PREFIX.count))
            } else if line.hasPrefix(Prefixes.BITRATE_PREFIX) {
                status.bitrate = String(line.dropFirst(Prefixes.BITRATE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.STATE_PREFIX) {
                status.state = String(line.dropFirst(Prefixes.STATE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                currentSong.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                currentSong.b64file = toBase64(currentSong.file)
            } else if line.hasPrefix(Prefixes.NAME_PREFIX) {
                currentSong.name = String(line.dropFirst(Prefixes.NAME_PREFIX.count))
            } else if line.hasPrefix(Prefixes.DATE_PREFIX) {
                currentSong.date = String(line.dropFirst(Prefixes.DATE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.DURATION_PREFIX) {
                let duration = String(line.dropFirst(Prefixes.DURATION_PREFIX.count))
                if let value = Float(duration) {
                    status.duration = value
                }
            } else if (line.hasPrefix(Prefixes.TIME_PREFIX)) {
                let time = String(line.dropFirst(Prefixes.TIME_PREFIX.count))
                if let intValue = Int(time) {
                    status.time = intValue
                }
            } else if (line.hasPrefix(Prefixes.ELAPSED_PREFIX)) {
                let elapsed = String(line.dropFirst(Prefixes.ELAPSED_PREFIX.count))
                if let value = Float(elapsed) {
                    status.elapsed = value
                }
            } else if line.hasPrefix(Prefixes.VOLUME_PREFIX) {
                let volume = String(line.dropFirst(Prefixes.VOLUME_PREFIX.count))
                if let intValue = Int(volume) {
                    status.volume = intValue
                }
            }
        }
        self.listener?.onStatus(status)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class RunCommandHandler: MPDPooledClient {
    var connection: MPDPooledConnection?
    var songId: Int?
    var volume: Int?
    var command: MPDCommand?
    var listener: ErrorListener?

    func initConnection() {
        do {
            self.connection = try connectionPool.getConnection()
            var command: String = ""
            switch self.command! {
            case .playid:
                command += "playid \(self.songId!)\n"
            case .play:
                command += "play\n"
            case .pause:
                command += "pause\n"
            case .stop:
                command += "stop\n"
            case .previous:
                command += "previous\n"
            case .next:
                command += "next\n"
            case .setVolume:
                command += "setvol \(self.volume!)\n"
            case .clear:
                command += "clear\n"
            }

            try self.connection!.runCommand(self, cmd: command)
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    func playid(_ songId: Int, listener: ErrorListener?) {
        self.songId = songId
        self.command = .playid
        self.listener = listener
        self.initConnection()
    }
    
    func play(listener: ErrorListener?) {
        self.command = .play
        self.listener = listener
        self.initConnection()
    }

    func pause(listener: ErrorListener?) {
        self.command = .pause
        self.listener = listener
        self.initConnection()
    }

    func stop(listener: ErrorListener?) {
        self.command = .stop
        self.listener = listener
        self.initConnection()
    }
    
    func previous(listener: ErrorListener?) {
        self.command = .previous
        self.listener = listener
        self.initConnection()
    }
    
    func next(listener: ErrorListener?) {
        self.command = .next
        self.listener = listener
        self.initConnection()
    }
    
    func setVolume(_ volume: Int, listener: ErrorListener?) {
        self.volume = volume
        self.command = .setVolume
        self.listener = listener
        self.initConnection()
    }
    
    func clear(listener: ErrorListener?) {
        self.command = .clear
        self.listener = listener
        self.initConnection()
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)

        for _ in lines {}
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class AddSongsToQueueHandler: MPDPooledClient {
    var connection: MPDPooledConnection?
    var songs: [Song]?
    
    func addSongs(songs: [Song]) {
        self.songs = songs
        
        do {
            self.connection = try connectionPool.getConnection()
            var command: String = "command_list_begin\n"
            for song in self.songs! {
                let file = fromBase64(song.b64file)
                if file != nil {
                    command += "add \"\(file!)\"\n"
                }
            }
            command += "command_list_end\n"

            try self.connection!.runCommand(self, cmd: command)
        } catch {
        }
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)

        for _ in lines {}
        self.connectionPool.release(connection: self.connection!)
    }
}

class AddSongsToPlaylistHandler: MPDPooledClient {
    var connection: MPDPooledConnection?
    var songs: [Song]?
    
    func addSongs(songs: [Song], playlist: String) {
        self.songs = songs
        do {
            self.connection = try connectionPool.getConnection()
            var command: String = "command_list_begin\n"
            for song in self.songs! {
                let file = fromBase64(song.b64file)
                if file != nil {
                    command += "playlistadd \"\(playlist)\" \"\(file!)\"\n"
                }
            }
            command += "command_list_end\n"

            try self.connection!.runCommand(self, cmd: command)
        } catch {
        }
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)

        for _ in lines {}
        self.connectionPool.release(connection: self.connection!)
    }
}


class SearchDBHandler: MPDPooledClient {
    var listener: SearchListener?
    var connection: MPDPooledConnection?
    
    func search(listener: SearchListener?, query: String) {
        self.listener = listener
        do {
            self.connection = try connectionPool.getConnection()
            var command: String = "command_list_begin\n"
            command += "search \"(title == '"+query+"')\" sort title window 0:999\n";
            command += "search \"(any contains '"+query+"')\" sort title window 0:999\n";
            command += "command_list_end\n"

            try self.connection!.runCommand(self, cmd: command)
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onResponse(data: String) {
        var songs: [Song] = []
        let lines = data.split(whereSeparator: \.isNewline)
        var song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")

        for line in lines {
            print(line)
            if line.hasPrefix(Prefixes.TITLE_PREFIX) {
                song.title = String(line.dropFirst(Prefixes.TITLE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                song.artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                song.albumArtist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                song.album = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
            } else if line.hasPrefix(Prefixes.TRACK_PREFIX) {
                let track = String(line.dropFirst(Prefixes.TRACK_PREFIX.count))
                if let intValue = Int(track) {
                    song.track = intValue
                }
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                song.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                song.b64file = toBase64(song.file)
            } else if line.hasPrefix(Prefixes.DURATION_PREFIX) {
                let duration = String(line.dropFirst(Prefixes.DURATION_PREFIX.count))
                if let value = Float(duration) {
                    song.duration = value
                }
                songs.append(song)
                song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")

            } else if (line.hasPrefix(Prefixes.TIME_PREFIX)) {
                let time = String(line.dropFirst(Prefixes.TIME_PREFIX.count))
                if let intValue = Int(time) {
                    song.time = intValue
                }
            }
        }
        listener?.onResult(songs)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class ListFilesHandler: MPDPooledClient {
    var listener: FilesListener?
    var connection: MPDPooledConnection?
    var uri: String?
    
    func list(listener: FilesListener?, uri: String) {
        self.listener = listener
        self.uri = uri
        
        do {
            self.connection = try connectionPool.getConnection()
            var command: String = "lsinfo"
            if let uri = self.uri {
                command += " \"\(uri)\""
            }
            command += "\n"
            try self.connection!.runCommand(self, cmd: command)
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onResponse(data: String) {
        var files: [File] = []
        var dirs: [Dir] = []
        let lines = data.split(whereSeparator: \.isNewline)
        var file = File(id: UUID(), file: "", b64file: "", artist: "", album: "", title: "")

        for line in lines {
            if line.hasPrefix(Prefixes.TITLE_PREFIX) {
                file.title = String(line.dropFirst(Prefixes.TITLE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                file.artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                file.album = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
                files.append(file)
                file = File(id: UUID(), file: "", b64file: "", artist: "", album: "", title: "")
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                file.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                file.b64file = toBase64(file.file)
            } else if line.hasPrefix(Prefixes.DIR_PREFIX) {
                let dir = String(line.dropFirst(Prefixes.DIR_PREFIX.count))
                let b64dir = toBase64(dir)
                let idx = dir.lastIndex(of: "/")
                if idx == nil {
                    dirs.append(Dir(id: UUID(), dir: dir, dirname: dir, b64dir: b64dir))
                } else {
                    let nextidx = dir.index(idx!, offsetBy: 1)
                    let dirname = dir.suffix(from: nextidx)
                    dirs.append(Dir(id: UUID(), dir: dir, dirname: String(dirname), b64dir: b64dir))
                }
            }
        }
        self.listener?.onFiles(files: files, dirs: dirs)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class PlaylistCommandHandler: MPDPooledClient {
    var connection: MPDPooledConnection?
    var name: String?
    var pos: Int = 0
    var to: Int = 0
    var command: PLCommand?
    
    func initConnection() {
        do {
            self.connection = try connectionPool.getConnection()
            var command: String = ""
            switch self.command! {
            case .move:
                command += "playlistmove \"\(self.name!)\" \(self.pos) \(self.to)\n"
            case .delete:
                command += "playlistdelete \"\(self.name!)\" \(self.pos)\n"
            case .remove:
                command += "rm \"\(self.name!)\"\n"
            case .play:
                //command += "command_list_begin\n"
                //command += "clear\n"
                command += "load \"\(self.name!)\"\n"
                //command += "play\n"
                //command += "command_list_end\n"
            }
            try self.connection!.runCommand(self, cmd: command)
        } catch {
        }

    }
    
    func move(_ name: String, pos: Int, to: Int) {
        self.name = name
        self.pos = pos
        self.to = to
        self.command = .move
        self.initConnection()
    }
    
    func delete(_ name: String, pos: Int) {
        self.name = name
        self.pos = pos
        self.command = .delete
        self.initConnection()
    }

    func remove(_ name: String) {
        self.name = name
        self.command = .remove
        self.initConnection()
    }
    
    func play(_ name: String) {
        self.name = name
        self.command = .play
        self.initConnection()
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)

        for _ in lines {}
        self.connectionPool.release(connection: self.connection!)
    }
}

class GetAllGenresHandler: MPDPooledClient {
    var listener: GenresListener?
    var connection: MPDPooledConnection?

    func getGenres(listener: GenresListener?) {
        self.listener = listener
        do {
            self.connection = try connectionPool.getConnection()
            let command: String = "list genre group album group albumartist group artist\n"
            try self.connection!.runCommand(self, cmd: command)
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onResponse(data: String) {
        var genres: [String: Genre] = [:]
        let lines = data.split(whereSeparator: \.isNewline)
        var currentArtist: String = ""
        var currentAlbum: String = ""
        
        for line in lines {
            if line.hasPrefix(Prefixes.GENRE_PREFIX) {
                var name = String(line.dropFirst(Prefixes.GENRE_PREFIX.count))
                name = name.trim()
                if !name.isEmpty {
                    if genres[name] == nil {
                        genres[name] = Genre(id: UUID(), name: name, albums: [])
                    }
                    genres[name]!.albums.append(Album(id: UUID(), name: currentAlbum, artist: currentArtist))
                }
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                currentArtist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                currentArtist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                currentAlbum = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
            }
        }
        self.listener?.onGenres(genres: Array(genres.values))
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class GetSongsForGenreHandler: MPDPooledClient {
    var listener: SongsListener?
    var connection: MPDPooledConnection?
    var genre: Genre?
    
    func getSongsForGenre(genre: Genre, listener: SongsListener?) {
        self.listener = listener
        self.genre = genre
        do {
            self.connection = try connectionPool.getConnection()
            var genreName = self.genre?.name ?? ""
            genreName = cleanse(genreName)

            try self.connection!.runCommand(self, cmd: "find genre \"\(genreName)\"\n")
        } catch {
            self.listener?.onError(error.localizedDescription)
        }

    }
    
    override func onResponse(data: String) {
        var songs: [Song] = []
        let lines = data.split(whereSeparator: \.isNewline)
        var song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
        for line in lines {
            if line.hasPrefix(Prefixes.TITLE_PREFIX) {
                song.title = String(line.dropFirst(Prefixes.TITLE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                song.artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                song.albumArtist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                song.album = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
            } else if line.hasPrefix(Prefixes.TRACK_PREFIX) {
                let track = String(line.dropFirst(Prefixes.TRACK_PREFIX.count))
                if let intValue = Int(track) {
                    song.track = intValue
                }
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                song.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                song.b64file = toBase64(song.file)
            } else if line.hasPrefix(Prefixes.DURATION_PREFIX) {
                let duration = String(line.dropFirst(Prefixes.DURATION_PREFIX.count))
                if let value = Float(duration) {
                    song.duration = value
                }
                songs.append(song)
                song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
            } else if line.hasPrefix(Prefixes.TIME_PREFIX) {
                let time = String(line.dropFirst(Prefixes.TIME_PREFIX.count))
                if let value = Int(time) {
                    song.time = value
                }
            }
        }
        
        self.listener?.onSongsReceived(songs)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}
