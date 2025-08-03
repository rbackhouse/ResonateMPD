//
//  MPDClient.swift
//  MaximumMPDPlus
//
//  Created by Richard Backhouse on 4/20/25.
//

import Foundation
import MusicKit
import SwiftData

struct Prefixes {
    static let ARTIST_PREFIX = "Artist: "
    static let ALBUM_PREFIX = "Album: "
    static let ALBUM_PREFIX_NO_SPACE = "Album:"
    static let TITLE_PREFIX = "Title: "
    static let TRACK_PREFIX = "Track: "
    static let FILE_PREFIX = "file: "
    static let TIME_PREFIX = "Time: "
    static let ID_PREFIX = "Id: "
    static let POS_PREFIX = "Pos: "
    static let DIR_PREFIX = "directory: "
    static let PLAYLIST_PREFIX = "playlist: "
    static let OUTPUTID_PREFIX = "outputid: "
    static let OUTPUTNAME_PREFIX = "outputname: "
    static let OUTPUTENABLED_PREFIX = "outputenabled: "
    static let SUFFIX_PREFIX = "suffix: "
    static let REPLAY_GAIN_MODE = "replay_gain_mode: "
    static let SIZE_PREFIX = "size: "
    static let BINARY_PREFIX = "binary: "
    static let BITRATE_PREFIX = "bitrate: "
    static let AUDIO_PREFIX = "audio: "
    static let GENRE_PREFIX = "Genre: "
    static let ALBUMARTIST_PREFIX = "AlbumArtist: "
    static let DATE_PREFIX = "Date: "
    static let NAME_PREFIX = "Name: "
    static let DURATION_PREFIX = "duration: "
    static let SONGS_PREFIX = "songs: "
    static let COMMENT_PREFIX = "comment: "
    static let PERFORMER_PREFIX = "performer: "
    static let COMPOSER_PREFIX = "composer: "
    static let PLUGIN_PREFIX = "plugin: "
    static let REPEAT_PREFIX = "repeat: "
    static let CONSUME_PREFIX = "consume: "
    static let STATE_PREFIX = "state: "
    static let DISC_PREFIX = "Disc: "
    static let VOLUME_PREFIX = "volume: "
    static let ELAPSED_PREFIX = "elapsed: "
}

@Model
public class MPDServer : Identifiable, Equatable {
    public var id: UUID
    var name: String
    var host: String
    var port: Int
    var password: String?
    
    init(name: String, host: String, port: Int, password: String?) {
        id = UUID()
        self.name = name
        self.host = host
        self.port = port
        self.password = password
    }
}

struct Artist : Identifiable {
    var id: UUID
    var name: String
    var tags: [String]
    //var artwork: Artwork
}

struct Album : Identifiable {
    var id: UUID
    var name: String
    var artist: String
}

struct Song : Identifiable, Equatable {
    var id: UUID
    var title: String
    var track: Int
    var time: Int
    var duration: Float
    var artist: String
    var albumArtist: String
    var file: String
    var b64file: String
    var album: String
    var qid: Int
    var position: Int
    var name: String
}

struct CurrentSong {
    var name: String
    var date: String
    var file: String
    var b64file: String
}

struct Status {
    var currentSong: CurrentSong
    var title: String
    var album: String
    var artist: String
    var replayGainMode: String
    var bitrate: String
    var audio: String
    var state: String
    var time: Int
    var duration: Float
    var elapsed: Float
    var volume: Int
}

struct Playlist : Identifiable {
    var id: UUID
    var name: String
}

struct File: Identifiable {
    var id: UUID
    var file: String
    var b64file: String
    var artist: String
    var album: String
    var title: String
}

struct Dir: Identifiable {
    var id: UUID
    var dir: String
    var dirname: String
    var b64dir: String
}

struct Genre: Identifiable {
    var id: UUID
    var name: String
    var albums: [Album]
}

protocol ErrorListener {
    func onError(_ error: String)
}

protocol ArtistsListener: ErrorListener {
    func onArtistsReceived(_ artists: [Artist])
}

protocol AlbumsListener: ErrorListener {
    func onAlbumsReceived(_ albums: [Album])
}

protocol PlaylistsListener: ErrorListener {
    func onPlaylistsReceived(_ playlists: [Playlist])
}

protocol SongsListener: ErrorListener {
    func onSongsReceived(_ songs: [Song])
}

protocol QueueListener: ErrorListener {
    func onQueueReceived(_ songs: [Song])
}

protocol StatusListener: ErrorListener {
    func onStatus(_ status: Status)
}

protocol SearchListener: ErrorListener {
    func onResult(_ songs: [Song])
}

protocol FilesListener: ErrorListener {
    func onFiles(files: [File], dirs: [Dir])
}

protocol GenresListener: ErrorListener {
    func onGenres(genres: [Genre])
}

class MPDClient: MPDListener {
    var host: String = ""
    var port: Int = 6600

    init(host: String, port: Int) {
        self.host = host
        self.port = port
    }
    
    func onResponse(data: String) {}
    
    func onResponseError() {}
    
    func onError(err: String) {}
    
    func onInit(version: String) {}
    
    func onStateChange(msg: String) {}
    
    func nnPauseResume() {}
    
    func onTimeout() {}
}
/*
class GetAllArtistsClient: MPDClient {
    var listener: ArtistsListener?
    var mpdConnection: MPDConnection?

    func getAllArtists(listener: ArtistsListener?) {
        self.listener = listener
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        do {
            try self.mpdConnection?.writeMessage("list artist\n")
        } catch {
            print(error)
        }
    }
    
    override func onResponse(data: String) {
        var artists: [Artist] = []
        let lines = data.split(whereSeparator: \.isNewline)
        for line in lines {
            //let artwork = Artwork(from: <#T##any Decoder#>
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
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}

class GetAllAlbumsClient : MPDClient {
    var listener: AlbumsListener?
    var useAlbumArtist: Bool = false
    var sortByArtist: Bool = false
    var mpdConnection: MPDConnection?

    func getAllAlbums(listener: AlbumsListener?, useAlbumArtist: Bool = false, sortByArtist: Bool = false) {
        self.listener = listener
        self.sortByArtist = sortByArtist
        self.useAlbumArtist = useAlbumArtist
        
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        do {
            var cmd = "list album group "
            if self.useAlbumArtist {
                cmd += "albumartist\n"
            } else {
                cmd += "artist\n"
            }
            try self.mpdConnection?.writeMessage(cmd)
        } catch {
            print(error)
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
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}

class GetAllPlaylistsClient: MPDClient {
    var listener: PlaylistsListener?
    var mpdConnection: MPDConnection?

    func getAllPlaylists(listener: PlaylistsListener?) {
        self.listener = listener
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        do {
            try self.mpdConnection?.writeMessage("listplaylists\n")
        } catch {
            print(error)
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
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}

class GetAlbumsForArtistClient: MPDClient {
    var listener: AlbumsListener?
    var mpdConnection: MPDConnection?
    var artist: Artist?

    func getAlbumsForArtists(artist: Artist, listener: AlbumsListener?) {
        self.artist = artist
        self.listener = listener
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        do {
            var artistName = self.artist?.name ?? ""
            artistName = cleanse(artistName)
            try self.mpdConnection?.writeMessage("list album artist \"\(artistName)\"\n")
        } catch {
            print(error)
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
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}

class GetSongsForAlbum: MPDClient {
    var listener: SongsListener?
    var mpdConnection: MPDConnection?
    var artist: Artist?
    var album: Album?
    
    func getSongsForAlbum(artist: Artist, album: Album, listener: SongsListener?) {
        self.listener = listener
        self.album = album
        self.artist = artist
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        do {
            var albumName = self.album?.name ?? ""
            var artistName = self.artist?.name ?? ""
            albumName = cleanse(albumName)
            artistName = cleanse(artistName)
            try self.mpdConnection?.writeMessage("find album \"\(albumName)\" artist \"\(artistName)\" \n")
        } catch {
            print(error)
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
                songs.append(song)
                song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
            }
        }
        
        self.listener?.onSongsReceived(songs)
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}

class GetQueue: MPDClient {
    var listener: QueueListener?
    var mpdConnection: MPDConnection?
    var playlistname: String?

    func getQueue(listener: QueueListener?, playlistname: String?) {
        self.listener = listener
        self.playlistname = playlistname
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }

    override func onInit() {
        do {
            if self.playlistname != nil {
                print("Getting playlistinfo for \(self.playlistname!)")
                try self.mpdConnection?.writeMessage("listplaylistinfo \"\(self.playlistname!)\"\n")
            } else {
                try self.mpdConnection?.writeMessage("playlistinfo\n")
            }
        } catch {
            print(error)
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
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}

class GetStatus: MPDClient {
    var listener: StatusListener?
    var mpdConnection: MPDConnection?
    
    func getStatus(listener: StatusListener?) {
        self.listener = listener
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        do {
            var command: String = "command_list_begin\n"
            command += "status\n"
            command += "currentsong\n"
            command += "replay_gain_status\n"
            command += "command_list_end\n"
            try self.mpdConnection?.writeMessage(command)
        } catch {
            print(error)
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
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}
*/
enum MPDCommand {
    case play
    case playid
    case pause
    case stop
    case previous
    case next
    case setVolume
    case clear
}
/*
class RunCommand: MPDClient {
    var mpdConnection: MPDConnection?
    var songId: Int?
    var volume: Int?
    var command: MPDCommand?
    var listener: ErrorListener?

    func initConnection() {
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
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
        self.command = .pause
        self.listener = listener
        self.initConnection()
    }
    
    func next(listener: ErrorListener?) {
        self.command = .pause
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
    
    override func onInit() {
        do {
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
                
            try self.mpdConnection?.writeMessage(command)
        } catch {
            print(error)
        }
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)

        for _ in lines {
        }
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}

class AddSongsToQueue: MPDClient {
    var mpdConnection: MPDConnection?
    var songs: [Song]?
    
    func addSongs(songs: [Song]) {
        self.songs = songs
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        do {
            var command: String = "command_list_begin\n"
            for song in self.songs! {
                let file = fromBase64(song.b64file)
                if file != nil {
                    command += "add \"\(file!)\"\n"
                }
            }
            command += "command_list_end\n"
            try self.mpdConnection?.writeMessage(command)
        } catch {
            print(error)
        }
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)

        for _ in lines {}
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
    }
}

class AddSongsToPlaylist: MPDClient {
    var mpdConnection: MPDConnection?
    var songs: [Song]?
    var playlist: String?
    
    func addSongs(songs: [Song], playlist: String) {
        self.songs = songs
        self.playlist = playlist
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        if (playlist != nil) {
            do {
                var command: String = "command_list_begin\n"
                for song in self.songs! {
                    let file = fromBase64(song.b64file)
                    if file != nil {
                        command += "playlistadd \"\(playlist!)\" \"\(file!)\"\n"
                    }
                }
                command += "command_list_end\n"
                try self.mpdConnection?.writeMessage(command)
            } catch {
                print(error)
            }
        }
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)

        for _ in lines {}
        
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
    }
}

class SearchDB: MPDClient {
    var listener: SearchListener?
    var mpdConnection: MPDConnection?
    var query: String?
    
    func search(listener: SearchListener?, query: String) {
        self.listener = listener
        self.query = query
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)

        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        do {
            var command: String = "command_list_begin\n"
            command += "search \"(title == '"+self.query!+"')\" sort title window 0:999\n";
            command += "search \"(any contains '"+self.query!+"')\" sort title window 0:999\n";
            command += "command_list_end\n"
            try self.mpdConnection?.writeMessage(command)
        } catch {
            print(error)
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
                songs.append(song)
                song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")

            } else if line.hasPrefix(Prefixes.DURATION_PREFIX) {
                let duration = String(line.dropFirst(Prefixes.DURATION_PREFIX.count))
                if let value = Float(duration) {
                    song.duration = value
                }
            } else if (line.hasPrefix(Prefixes.TIME_PREFIX)) {
                let time = String(line.dropFirst(Prefixes.TIME_PREFIX.count))
                if let intValue = Int(time) {
                    song.time = intValue
                }
            }
        }
        listener?.onResult(songs)
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}

class ListFiles: MPDClient {
    var listener: FilesListener?
    var mpdConnection: MPDConnection?
    var uri: String?
    
    func list(listener: FilesListener?, uri: String) {
        self.listener = listener
        self.uri = uri
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        do {
            var command: String = "lsinfo"
            if let uri = self.uri {
                command += " \"\(uri)\""
            }
            command += "\n"
            try self.mpdConnection?.writeMessage(command)
        } catch {
            print(error)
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
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}
*/
enum PLCommand {
    case delete
    case move
    case remove
    case play
}
/*
class PlaylistCommand: MPDClient {
    var mpdConnection: MPDConnection?
    var name: String?
    var pos: Int = 0
    var to: Int = 0
    var command: PLCommand?
    
    func initConnection() {
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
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

    override func onInit() {
        do {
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
            try self.mpdConnection?.writeMessage(command)
        } catch {
            print(error)
        }
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)

        for _ in lines {}
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
}

class GetAllGenres: MPDClient {
    var listener: GenresListener?
    var mpdConnection: MPDConnection?
    
    func getGenres(listener: GenresListener?) {
        self.listener = listener
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        do {
            let command: String = "list genre group album group albumartist group artist\n"
            try self.mpdConnection?.writeMessage(command)
        } catch {
            print(error)
        }
    }
    
    override func onResponse(data: String) {
        var genres: [Genre] = []
        let lines = data.split(whereSeparator: \.isNewline)
        var genre = Genre(id: UUID(), name: "", albums: [])
        var currentAlbum: String = ""
        var currentArtist: String = ""
        
        for line in lines {
            if line.hasPrefix(Prefixes.GENRE_PREFIX) {
                genre.name = String(line.dropFirst(Prefixes.GENRE_PREFIX.count))
                genre.name = genre.name.trim()
                if !genre.name.isEmpty {
                    if !currentAlbum.isEmpty && !currentArtist.isEmpty {
                        genre.albums.append(Album(id: UUID(), name: currentAlbum, artist: currentArtist))
                    }
                    if !genres.contains(where: { $0.name == genre.name }) {
                        genres.append(genre)
                        genre = Genre(id: UUID(), name: "", albums: [])
                    }
                }
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                currentArtist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                currentAlbum = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
            }
        }
        self.listener?.onGenres(genres: genres)
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}

class GetSongsForGenre: MPDClient {
    var listener: SongsListener?
    var mpdConnection: MPDConnection?
    var genre: Genre?
    
    func getSongsForGenre(genre: Genre, listener: SongsListener?) {
        self.listener = listener
        self.genre = genre
        self.mpdConnection = MPDConnection(host: self.host, port: self.port)
        do {
            try self.mpdConnection?.connect(delegate: self)
        } catch {
            print(error)
        }
    }
    
    override func onInit() {
        do {
            var genreName = self.genre?.name ?? ""
            genreName = cleanse(genreName)
            try self.mpdConnection?.writeMessage("find genre \"\(genreName)\"\n")
        } catch {
            print(error)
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
                songs.append(song)
                song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
            } else if line.hasPrefix(Prefixes.DURATION_PREFIX) {
                let duration = String(line.dropFirst(Prefixes.DURATION_PREFIX.count))
                if let value = Float(duration) {
                    song.duration = value
                }
            } else if line.hasPrefix(Prefixes.TIME_PREFIX) {
                let time = String(line.dropFirst(Prefixes.TIME_PREFIX.count))
                if let value = Int(time) {
                    song.time = value
                }
            }
        }
        
        self.listener?.onSongsReceived(songs)
        do {
            try self.mpdConnection?.disconnect()
        } catch {
            print(error)
        }
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
    }
}
*/
