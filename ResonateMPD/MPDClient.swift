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
    static let CROSS_FADE_PREFIX = "xfade: "
    static let SINGLE_PREFIX = "single: "
    static let RANDOM_PREFIX = "random: "
    static let REPLAY_GAIN_STATUS = "replay_gain_status: "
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
}

struct CurrentSong {
    var qid: Int
    var position: Int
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
    var songCount: Int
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

enum SingleMode: String, CaseIterable, Identifiable {
    case on, off, oneshot
    var id: Self { self }
}

enum ConsumeMode: String, CaseIterable, Identifiable {
    case on, off, oneshot
    var id: Self { self }
}

enum ReplayGain: String, CaseIterable, Identifiable {
    case off, track, album, auto
    var id: Self { self }
}

struct MPDSettings: Identifiable {
    var id: UUID
    var repeatMode: Bool
    var randomMode: Bool
    var singleMode: SingleMode
    var consumeMode: ConsumeMode
    var crossfade: Int
    var replayGainMode: ReplayGain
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

protocol CommandListener: ErrorListener {
    func onComplete()
}

protocol SettingsListener: ErrorListener {
    func onSettings(settings: MPDSettings)
}

protocol AlbumArtistFileListener: ErrorListener {
    func onComplete(details: [(album:Album, uri:String)])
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
