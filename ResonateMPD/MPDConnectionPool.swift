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

import NIOCore
import NIOPosix
import NIOConcurrencyHelpers
import Foundation
import NIO
import Logging
import Atomics
import SwiftData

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

protocol MPDListener {
    func onResponse(data: String)
    func onResponseError()
    func onError(err: String)
    func onInit(version: String)
    func onStateChange(msg: String)
    func nnPauseResume()
    func onTimeout()
    /// The transport failed (socket closed, write failed, request timed out).
    /// Unlike `onError`, this is never an MPD reply, so it must not be matched against pending auth replies.
    func onConnectionLost(err: String)
}

extension MPDListener {
    // Default so any other conformers keep compiling.
    func onConnectionLost(err: String) {
        onError(err: err)
    }
}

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
    // Guards proxy/seq/authRepliesToSkip: runCommand arms from the caller's thread,
    // replies arrive on the event loop.
    private let lock = NSLock()
    private(set) var proxy: MPDProxy?
    private var seq = 0
    private var authRepliesToSkip = 0
    var majorVersion: Int = 0
    var minorVersion: Int = 0

    /// Registers the handler that should receive the next reply. Returns a token for `isWaiting`.
    @discardableResult
    func arm(_ proxy: MPDProxy) -> Int {
        lock.lock(); defer { lock.unlock() }
        seq += 1
        self.proxy = proxy
        return seq
    }

    func setProxy(_ proxy: MPDProxy) {
        arm(proxy)
    }

    /// True while the request identified by `token` is still waiting for its reply.
    func isWaiting(_ token: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return proxy != nil && seq == token
    }

    /// Call whenever a `password` command is written: its reply must not reach the next handler.
    func noteAuthSent() {
        lock.lock(); defer { lock.unlock() }
        authRepliesToSkip += 1
    }

    /// Hands out the waiting proxy exactly once, so a late or unsolicited reply is dropped.
    private func takeProxy() -> MPDProxy? {
        lock.lock(); defer { lock.unlock() }
        let p = proxy
        proxy = nil
        return p
    }

    private func consumeAuthReply() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if authRepliesToSkip > 0 {
            authRepliesToSkip -= 1
            return true
        }
        return false
    }

    func onResponse(data: String) {
        if consumeAuthReply() { return }
        takeProxy()?.onResponse(data: data)
    }

    func onResponseError() {}

    func onError(err: String) {
        if consumeAuthReply() {
            print("MPD password rejected: \(err)")
            return
        }
        takeProxy()?.onError(err: err)
    }

    func onConnectionLost(err: String) {
        takeProxy()?.onError(err: err)
    }

    func onInit(version: String) {
        let vsplit = version.split(separator: " ")
        guard vsplit.count > 2 else { return }
        let split = vsplit[2].split(separator: ".")
        guard split.count > 2 else { return }
        majorVersion = Int(split[1]) ?? 0
        minorVersion = Int(split[2]) ?? 0
        //print("Connected to MPD \(majorVersion).\(minorVersion)")
    }
    
    func onStateChange(msg: String) {}
    
    func nnPauseResume() {}
    
    func onTimeout() {}
}

class MPDConnection {
    var host: String = ""
    var port: Int = 6600
    var password: String?
    var channel: Channel!
    var eventLoopGroup: EventLoopGroup
    var listener: PoolListener
    let createdAt: Date
    var lastUsedAt: Date
    var isHealthy: Bool

    init(host: String, port: Int, eventLoopGroup: EventLoopGroup, password: String?) {
        self.host = host
        self.port = port
        self.createdAt = Date()
        self.lastUsedAt = Date()
        self.isHealthy = true
        self.listener = PoolListener()
        self.eventLoopGroup = eventLoopGroup
        self.password = password
    }
    
    func connect() -> EventLoopFuture<Channel>  {
        let bootstrap = ClientBootstrap(group: self.eventLoopGroup)
            .channelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
            .channelInitializer { channel in {
                let handler = MPDMsgHandler()
                handler.delegate = self.listener
                return channel.pipeline.addHandler(handler)
            }()
            }
        print("MPD client connecting to \(host):\(port)")
        let f = bootstrap.connect(host: self.host, port: self.port)
        f.whenSuccess { [weak self] c in
            self!.channel = c
            print("MPD client connected to \(self!.host):\(self!.port)")
        }
        return f
    }
    
    static let defaultCommandTimeout: TimeAmount = .seconds(15)

    /// Sends `password` (if one is configured). The reply is swallowed by the listener.
    func login() {
        guard let password = self.password else { return }
        listener.noteAuthSent()
        do {
            try writeMessage("password \(password)\n")
        } catch {
            print(error)
        }
    }

    func runCommand(_ proxy: MPDProxy, cmd: String, timeout: TimeAmount = MPDConnection.defaultCommandTimeout) throws {
        let token = self.listener.arm(proxy)
        let label = String(cmd.prefix(32))
        // If no reply arrives in time, close the socket (so the pool discards it) and fail the handler,
        // otherwise it would wait forever and keep its pooled connection busy.
        self.channel.eventLoop.scheduleTask(in: timeout) { [weak self] in
            guard let self = self, self.listener.isWaiting(token) else { return }
            print("MPD request timed out: \(label.trimmingCharacters(in: .whitespacesAndNewlines))")
            self.channel.close(promise: nil)
            self.listener.onConnectionLost(err: "MPD request timed out")
        }
        do {
            try self.writeMessage(cmd)
        } catch {
            print(error)
        }
    }

    func writeMessage(_ message: String) throws {
        if message.last != "\n" {
            print("missing newline in Message: \(message)")
        }
        var buffer = self.channel.allocator.buffer(capacity: message.utf8.count)
        buffer.writeString(message)
        self.channel.writeAndFlush(buffer).whenFailure { [weak self] error in
            // A failed write would otherwise leave the waiting handler hanging.
            self?.channel.close(promise: nil)
            self?.listener.onConnectionLost(err: error.localizedDescription)
        }
    }
    
    func disconnect() -> EventLoopFuture<Void> {
        print("MPD client disconnecting from \(host):\(port)")
        return self.channel.close()
    }
    
    func getMajorVersion() -> Int {
        return self.listener.majorVersion
    }
    
    func getMinorVersion() -> Int {
        return self.listener.minorVersion
    }
}

final class MPDMsgHandler: ChannelInboundHandler {
    typealias InboundIn = ByteBuffer
    typealias OutboundOut = ByteBuffer
    var delegate: MPDListener?
    var buffer = [UInt8]()
    var binaryFound = false
    private var greetingHandled = false
    private static let ackPrefix: [UInt8] = Array("ACK [".utf8)
    private static let greetingPrefix = "OK MPD"

    func findBinary() {
        //let length = self.buffer.count
    }

    /// True when the last complete line of the buffer is an `ACK [...]` error. That covers an error as the
    /// whole reply and an error part-way through a command list (output followed by an ACK).
    func findError() -> Bool {
        guard self.buffer.last == 0x0a else { return false }
        var start = self.buffer.count - 1
        while start > 0 && self.buffer[start - 1] != 0x0a {
            start -= 1
        }
        return self.buffer[start...].starts(with: MPDMsgHandler.ackPrefix)
    }

    /// True when the buffer ends with a line that is exactly "OK".
    func findBufferEnd() -> Bool {
        let n = self.buffer.count
        guard n >= 3,
              self.buffer[n - 1] == 0x0a,
              self.buffer[n - 2] == 0x4b,
              self.buffer[n - 3] == 0x4f else { return false }
        return n == 3 || self.buffer[n - 4] == 0x0a
    }

    func channelRead(
        context: ChannelHandlerContext,
        data: NIOAny
    ) {
        let input = self.unwrapInboundIn(data)
        if let bytes = input.getBytes(at: 0, length: input.readableBytes) {
            self.buffer.append(contentsOf: bytes)
        }

        // The server greeting ("OK MPD x.y.z") is consumed once, so it never ends up in the first reply.
        if !self.greetingHandled {
            guard let nl = self.buffer.firstIndex(of: 0x0a) else { return }
            self.greetingHandled = true
            let line = String(decoding: self.buffer[..<nl], as: UTF8.self)
            if line.hasPrefix(MPDMsgHandler.greetingPrefix) {
                self.buffer.removeSubrange(0...nl)
                self.delegate?.onInit(version: line)
            }
        }
        if self.buffer.isEmpty { return }

        findBinary()

        if findError() {
            let err = String(decoding: self.buffer, as: UTF8.self)
            print("MPD Error: \(err)")
            self.buffer.removeAll()
            self.delegate?.onError(err: err)
        } else if findBufferEnd() {
            //print("[End]")
            let data = String(decoding: self.buffer, as: UTF8.self)
            self.buffer.removeAll()
            self.delegate?.onResponse(data: data)
        }
    }

    func errorCaught(
        context: ChannelHandlerContext,
        error: Error
    ) {
        print("Error: \(error)")
        context.close(promise: nil)
        self.delegate?.onConnectionLost(err: error.localizedDescription)
    }

    func channelActive(context: ChannelHandlerContext) {
        self.delegate?.onStateChange(msg: "connected")
    }

    func channelInactive(context: ChannelHandlerContext) {
        self.delegate?.onStateChange(msg: "disconnected")
        // Fail whoever is waiting for a reply on this socket; a no-op when nothing is pending.
        self.buffer.removeAll()
        self.delegate?.onConnectionLost(err: "Connection closed")
    }
    
    func channelReadComplete(context: ChannelHandlerContext) {
        context.flush()
    }
}

private struct WaitingRequest {
    let promise: EventLoopPromise<MPDConnection>
    let enqueuedAt: Date
    let timeoutTask: Scheduled<Void>?
}

struct ConnectionPoolConfiguration {
    let minConnections: Int
    let maxConnections: Int
    let maxIdleTime: TimeInterval
    let connectionTimeout: TimeInterval
    let healthCheckInterval: TimeInterval
    let acquireTimeout: TimeInterval?
    let maxWaitingRequests: Int

    init(
        minConnections: Int = 1,
        maxConnections: Int = 4,
        maxIdleTime: TimeInterval = 300,
        connectionTimeout: TimeInterval = 30,
        healthCheckInterval: TimeInterval = 60,
        acquireTimeout: TimeInterval? = 5,
        maxWaitingRequests: Int = 100
    ) {
        self.minConnections = minConnections
        self.maxConnections = maxConnections
        self.maxIdleTime = maxIdleTime
        self.connectionTimeout = connectionTimeout
        self.healthCheckInterval = healthCheckInterval
        self.acquireTimeout = acquireTimeout
        self.maxWaitingRequests = maxWaitingRequests
    }
}

/// Thread-safe connection pool for NIO channels
final class MPDConnectionPool {
    private let config: ConnectionPoolConfiguration
    private let eventLoopGroup: EventLoopGroup
    private let server: MPDServer
    
    private var availableConnections: [MPDConnection] = []
    private var busyConnections: Set<ObjectIdentifier> = []
    private var waitingQueue: [WaitingRequest] = []
    private var pendingCreations = 0

    private let lock = NIOLock()
    private var isShutdown = false
    private var healthCheckTask: RepeatedTask?
    
    init(
        server: MPDServer,
        eventLoopGroup: EventLoopGroup,
        configuration: ConnectionPoolConfiguration = ConnectionPoolConfiguration()
    ) {
        self.server = server
        self.eventLoopGroup = eventLoopGroup
        self.config = configuration
    }
    
    /// Starts the connection pool and creates minimum connections
    func start() -> EventLoopFuture<Void> {
        print("start")

        let promises = (0..<config.minConnections).map { _ in
            createConnection()
        }
        
        let allConnected = EventLoopFuture.whenAllSucceed(promises, on: eventLoopGroup.next())
        
        allConnected.whenSuccess { [weak self] connections in
            guard let self = self else { return }
            self.lock.withLock {
                self.availableConnections.append(contentsOf: connections)
            }
            self.startHealthCheck()
            self.loginToConnections()
        }
        
        return allConnected.map { _ in () }
    }

    func acquire() -> EventLoopFuture<MPDConnection> {
        let eventLoop = eventLoopGroup.next()
        
        return lock.withLock { () -> EventLoopFuture<MPDConnection> in
            if isShutdown {
                return eventLoop.makeFailedFuture(ConnPoolError.poolShutdown)
            }
            
            // Try to get an available connection immediately
            if let channel = tryGetAvailableConnection() {
                return eventLoop.makeSucceededFuture(channel)
            }
            
            // Check if we can create a new connection
            let totalConnections = availableConnections.count + busyConnections.count + pendingCreations
            if totalConnections < config.maxConnections {
                pendingCreations += 1

                return createConnection().flatMap { [weak self] pooled -> EventLoopFuture<MPDConnection> in
                    guard let self = self else {
                        return eventLoop.makeFailedFuture(ConnPoolError.poolShutdown)
                    }
                    
                    return self.lock.withLock { () -> EventLoopFuture<MPDConnection> in
                        if pooled.channel.isActive {
                            // Only the success path decrements here; any failure (including the
                            // connectionFailed below) is decremented once by flatMapError.
                            self.pendingCreations -= 1
                            pooled.login()
                            self.busyConnections.insert(ObjectIdentifier(pooled.channel))
                            pooled.lastUsedAt = Date()
                            return eventLoop.makeSucceededFuture(pooled)
                        } else {
                            return eventLoop.makeFailedFuture(ConnPoolError.connectionFailed)
                        }
                    }
                }.flatMapError { [weak self] error in
                    self?.lock.withLock {
                        self?.pendingCreations -= 1
                    }
                    return eventLoop.makeFailedFuture(error)
                }
            }
            
            // Pool is at max capacity, queue the request
            if waitingQueue.count >= config.maxWaitingRequests {
                return eventLoop.makeFailedFuture(ConnPoolError.waitQueueFull)
            }
            
            let promise = eventLoop.makePromise(of: MPDConnection.self)
            let timeoutTask: Scheduled<Void>?
            
            // Set up timeout if configured
            if let timeout = config.acquireTimeout {
                timeoutTask = eventLoop.scheduleTask(in: .seconds(Int64(timeout))) { [weak self] in
                    self?.handleAcquireTimeout(promise: promise)
                }
            } else {
                timeoutTask = nil
            }
            
            let request = WaitingRequest(
                promise: promise,
                enqueuedAt: Date(),
                timeoutTask: timeoutTask
            )
            waitingQueue.append(request)
            
            return promise.futureResult
        }
    }

    func getConnection() throws -> MPDConnection {
        let connection = try self.acquire().wait()
        return connection
    }

    func release(connection: MPDConnection) {
        lock.withLock {
            let id = ObjectIdentifier(connection.channel)
            // A connection that isn't marked busy was already released (or never acquired); returning it
            // again would put the same socket in the pool twice and let two requests share it.
            guard busyConnections.remove(id) != nil else { return }

            // Check if there are waiting requests
            if !waitingQueue.isEmpty && connection.channel.isActive && !isShutdown {
                let request = waitingQueue.removeFirst()
                request.timeoutTask?.cancel()
                
                busyConnections.insert(id)
                request.promise.succeed(connection)
                return
            }
            
            // No waiting requests, return to available pool
            if connection.channel.isActive && !isShutdown {
                availableConnections.append(connection)
            } else {
                _ = connection.channel.close()
            }
        }
    }

    
    /// Executes a closure with an acquired connection
    func withConnection<T>(_ closure: @escaping (MPDConnection) -> EventLoopFuture<T>) -> EventLoopFuture<T> {
        return acquire().flatMap { [weak self] mpd in
            let result = closure(mpd)
            result.whenComplete { _ in
                self?.release(connection: mpd)
            }
            return result
        }
    }
    
    func close() {
        do {
            try self.shutdown().wait()
        } catch {
            print(error)
        }
    }
    
    func shutdown() -> EventLoopFuture<Void> {
        let waitingRequests: [WaitingRequest] = lock.withLock {
            isShutdown = true
            healthCheckTask?.cancel()
            
            let requests = waitingQueue
            waitingQueue.removeAll()
            return requests
        }
        
        // Fail all waiting requests
        for request in waitingRequests {
            request.timeoutTask?.cancel()
            request.promise.fail(ConnPoolError.poolShutdown)
        }
        
        let allConnections = lock.withLock { () -> [MPDConnection] in
            let available = availableConnections.map { $0 }
            availableConnections.removeAll()
            return available
        }
        
        let closeFutures = allConnections.map { $0.disconnect() }
        return EventLoopFuture.andAllSucceed(closeFutures, on: eventLoopGroup.next())
    }

    
    // MARK: - Private Methods
    
    private func tryGetAvailableConnection() -> MPDConnection? {
        while !availableConnections.isEmpty {
            let pooled = availableConnections.removeFirst()
            
            if pooled.channel.isActive && pooled.isHealthy {
                pooled.lastUsedAt = Date()
                busyConnections.insert(ObjectIdentifier(pooled.channel))
                return pooled
            } else {
                // Connection is dead, close it
                _ = pooled.channel.close()
            }
        }
        return nil
    }
    
    private func handleAcquireTimeout(promise: EventLoopPromise<MPDConnection>) {
        lock.withLock {
            // Find and remove the request from the queue
            if let index = waitingQueue.firstIndex(where: { $0.promise == promise }) {
                waitingQueue.remove(at: index)
                promise.fail(ConnPoolError.acquireTimeout)
            }
        }
    }
    
    private func createConnection() -> EventLoopFuture<MPDConnection> {
        let connection = MPDConnection(host: server.host, port: server.port, eventLoopGroup: self.eventLoopGroup, password: server.password)
        return connection.connect().map { c in
            connection
        }
    }
    
    private func loginToConnections() {
        lock.withLock {
            for pooled in availableConnections {
                pooled.login()
            }
        }
    }
    
    private func startHealthCheck() {
        let el = eventLoopGroup.next()
        healthCheckTask = el.scheduleRepeatedTask(
            initialDelay: .seconds(Int64(config.healthCheckInterval)),
            delay: .seconds(Int64(config.healthCheckInterval))
        ) { [weak self] _ in
            self?.performHealthCheck()
        }
    }
    
    private func performHealthCheck() {
        lock.withLock {
            let now = Date()
            var toRemove: [Int] = []
            
            for (idx, pooled) in availableConnections.enumerated() {
                // Remove idle connections
                if now.timeIntervalSince(pooled.lastUsedAt) > config.maxIdleTime {
                    toRemove.append(idx)
                    _ = pooled.channel.close()
                    continue
                }
                
                // Check if connection is still active
                if !pooled.channel.isActive {
                    toRemove.append(idx)
                    _ = pooled.channel.close()
                }
            }
            
            // Remove in reverse order to maintain indices
            for idx in toRemove.reversed() {
                availableConnections.remove(at: idx)
            }
            
            // Maintain minimum connections only if no waiting requests
            if waitingQueue.isEmpty {
                let deficit = config.minConnections - availableConnections.count - pendingCreations
                if deficit > 0 {
                    for _ in 0..<deficit {
                        pendingCreations += 1
                        createConnection().whenComplete { [weak self] result in
                            self?.lock.withLock {
                                self?.pendingCreations -= 1
                                if case .success(let pooled) = result {
                                    // Replacement connections need to authenticate too.
                                    pooled.login()
                                    self?.availableConnections.append(pooled)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// Returns pool statistics
    func getStats() -> PoolStats {
        lock.withLock {
            PoolStats(
                available: availableConnections.count,
                busy: busyConnections.count,
                waiting: waitingQueue.count,
                pending: pendingCreations,
                total: availableConnections.count + busyConnections.count + pendingCreations
            )
        }
    }
}

// MARK: - Supporting Types

struct PoolStats: CustomStringConvertible {
    let available: Int
    let busy: Int
    let waiting: Int
    let pending: Int
    let total: Int
    
    var description: String {
        "Available: \(available), Busy: \(busy), Waiting: \(waiting), Pending: \(pending), Total: \(total)"
    }
}

enum ConnPoolError: Error, CustomStringConvertible {
    case poolExhausted
    case poolShutdown
    case connectionTimeout
    case acquireTimeout
    case waitQueueFull
    case connectionFailed
    
    var description: String {
        switch self {
        case .poolExhausted: return "Connection pool exhausted"
        case .poolShutdown: return "Connection pool is shutdown"
        case .connectionTimeout: return "Connection timeout"
        case .acquireTimeout: return "Acquire timeout - no connection available"
        case .waitQueueFull: return "Wait queue is full"
        case .connectionFailed: return "Failed to create connection"
        }
    }
}


class GetAllArtistsHandler: MPDPooledClient {
    var listener: ArtistsListener?
    var connection: MPDConnection?
    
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
            var artist = Artist(id: UUID(), name: "", tags: [], albumCount: 0)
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
    var connection: MPDConnection?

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
        var artists: [Artist] = []
        let lines = data.split(whereSeparator: \.isNewline)
        var currentArtist: String = ""
        for line in lines {
            var album = Album(id: UUID(), name: "", artist: "")
            if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                var artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
                artist = artist.trim()
                if !artist.isEmpty {
                    currentArtist = artist
                    if !useAlbumArtist {
                        if artists.contains(where: { $0.name == artist }) == false {
                            let artist = Artist(id: UUID(), name: artist, tags: [], albumCount: 0)
                            artists.append(artist)
                        }
                    }
                }
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                var artist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
                artist = artist.trim()
                if !artist.isEmpty {
                    currentArtist = artist
                    if useAlbumArtist {
                        if artists.contains(where: { $0.name == artist }) == false {
                            let artist = Artist(id: UUID(), name: artist, tags: [], albumCount: 0)
                            artists.append(artist)
                        }
                    }
                }
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX_NO_SPACE) {
                var name = String(line.dropFirst(Prefixes.ALBUM_PREFIX_NO_SPACE.count))
                name = name.trim()
                if !name.isEmpty {
                    album.name = name
                    album.artist = currentArtist
                    albums.append(album)
                    if let idx = artists.firstIndex(where: {$0.name == currentArtist}) {
                        artists[idx].albumCount += 1
                    }
                }
            }
        }
        if self.sortByArtist {
            albums.sort{ $0.artist < $1.artist }
        } else {
            albums.sort{ $0.name < $1.name }
        }
        artists.sort{ $0.name < $1.name }

        self.listener?.onAlbumsReceived(albums)
        self.listener?.onArtistsReceived(artists)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.listener?.onError(err)
        self.connectionPool.release(connection: self.connection!)
    }
}

class GetAllPlaylistsHandler: MPDPooledClient {
    var listener: PlaylistsListener?
    var connection: MPDConnection?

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
    var connection: MPDConnection?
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
    var connection: MPDConnection?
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
        var i: Int = -1
        for line in lines {
            if line.hasPrefix(Prefixes.TITLE_PREFIX) {
                songs[i].title = String(line.dropFirst(Prefixes.TITLE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                songs[i].artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                songs[i].albumArtist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.TRACK_PREFIX) {
                if let intValue = Int(String(line.dropFirst(Prefixes.TRACK_PREFIX.count))) {
                    songs[i].track = intValue
                }
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                var song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
                song.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                song.b64file = toBase64(song.file)
                songs.append(song)
                i += 1
            } else if line.hasPrefix(Prefixes.DURATION_PREFIX) {
                if let value = Float(String(line.dropFirst(Prefixes.DURATION_PREFIX.count))) {
                    songs[i].duration = value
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

class GetQueueHandler: MPDPooledClient {
    var listener: QueueListener?
    var connection: MPDConnection?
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
        var i: Int = -1
        for line in lines {
            // Ignore anything that arrives before the first "file:" line (e.g. a stray greeting/OK line).
            if i < 0 && !line.hasPrefix(Prefixes.FILE_PREFIX) { continue }
            if line.hasPrefix(Prefixes.TITLE_PREFIX) {
                songs[i].title = String(line.dropFirst(Prefixes.TITLE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                songs[i].artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                songs[i].albumArtist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.TRACK_PREFIX) {
                let track = String(line.dropFirst(Prefixes.TRACK_PREFIX.count))
                if let intValue = Int(track) {
                    songs[i].track = intValue
                }
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                var song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
                song.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                song.title = song.file
                song.b64file = toBase64(song.file)
                songs.append(song)
                i += 1
            } else if line.hasPrefix(Prefixes.DURATION_PREFIX) {
                let duration = String(line.dropFirst(Prefixes.DURATION_PREFIX.count))
                if let value = Float(duration) {
                    songs[i].duration = value
                }
            } else if (line.hasPrefix(Prefixes.TIME_PREFIX)) {
                let time = String(line.dropFirst(Prefixes.TIME_PREFIX.count))
                if let intValue = Int(time) {
                    songs[i].time = intValue
                }
            } else if (line.hasPrefix(Prefixes.ID_PREFIX)) {
                let qid = String(line.dropFirst(Prefixes.ID_PREFIX.count))
                if let intValue = Int(qid) {
                    songs[i].qid = intValue
                }
            } else if (line.hasPrefix(Prefixes.POS_PREFIX)) {
                let pos = String(line.dropFirst(Prefixes.POS_PREFIX.count))
                if let intValue = Int(pos) {
                    songs[i].position = intValue
                }
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                var name = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
                name = name.trim()
                songs[i].album = name
            } else if line.hasPrefix(Prefixes.NAME_PREFIX) {
                var name = String(line.dropFirst(Prefixes.NAME_PREFIX.count))
                name = name.trim()
                songs[i].name = name
            }
        }

        self.listener?.onQueueReceived(songs)
        if let c = self.connection {
            self.connectionPool.release(connection: c)
        }
    }

    override func onError(err: String) {
        print("getQueue Error: \(err)")
        // Tell the model, otherwise its loading spinner stays up forever.
        self.listener?.onError(err)
        if let c = self.connection {
            self.connectionPool.release(connection: c)
        }
    }
}

class GetStatusHandler: MPDPooledClient {
    var listener: StatusListener?
    var connection: MPDConnection?

    func getStatus(listener: StatusListener?) {
        self.listener = listener
        
        do {
            self.connection = try connectionPool.getConnection()
            var command: String = "command_list_begin\n"
            command += "status\n"
            command += "currentsong\n"
            command += "replay_gain_status\n"
            command += "stats\n"
            command += "command_list_end\n"

            try self.connection!.runCommand(self, cmd: command)
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)
        let currentSong = CurrentSong(qid: -1, position: -1,title: "", album: "", artist: "",name: "", file: "", b64file: "", date: "")
        var status = Status(
            currentSong: currentSong,
            replayGainMode: "",
            bitrate: "",
            audio: "", state: "",
            time: 0,
            duration: 0,
            elapsed: 0,
            volume: 0,
            songCount: 0)
        for line in lines {
            if line.hasPrefix(Prefixes.TITLE_PREFIX) {
                status.currentSong.title = String(line.dropFirst(Prefixes.TITLE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                status.currentSong.artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                status.currentSong.album = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
            } else if line.hasPrefix(Prefixes.NAME_PREFIX) {
                status.currentSong.name = String(line.dropFirst(Prefixes.NAME_PREFIX.count))
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                status.currentSong.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                status.currentSong.b64file = toBase64(status.currentSong.file)
            } else if line.hasPrefix(Prefixes.DATE_PREFIX) {
                status.currentSong.date = String(line.dropFirst(Prefixes.DATE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.REPLAY_GAIN_MODE) {
                status.replayGainMode = String(line.dropFirst(Prefixes.REPLAY_GAIN_MODE.count))
            } else if line.hasPrefix(Prefixes.AUDIO_PREFIX) {
                status.audio = String(line.dropFirst(Prefixes.AUDIO_PREFIX.count))
            } else if line.hasPrefix(Prefixes.BITRATE_PREFIX) {
                status.bitrate = String(line.dropFirst(Prefixes.BITRATE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.STATE_PREFIX) {
                status.state = String(line.dropFirst(Prefixes.STATE_PREFIX.count))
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
            } else if (line.hasPrefix(Prefixes.ID_PREFIX)) {
                let qid = String(line.dropFirst(Prefixes.ID_PREFIX.count))
                if let intValue = Int(qid) {
                    status.currentSong.qid = intValue
                }
            } else if (line.hasPrefix(Prefixes.POS_PREFIX)) {
                let pos = String(line.dropFirst(Prefixes.POS_PREFIX.count))
                if let intValue = Int(pos) {
                    status.currentSong.position = intValue
                }
            } else if (line.hasPrefix(Prefixes.SONGS_PREFIX)) {
                let songcount = String(line.dropFirst(Prefixes.SONGS_PREFIX.count))
                if let intValue = Int(songcount) {
                    status.songCount = intValue
                }
            } else if line.hasPrefix(Prefixes.PLAYLIST_PREFIX) {
                // "playlist: N" is the queue version; it changes on every queue modification.
                // ("playlistlength: N" does not match this prefix.)
                let version = String(line.dropFirst(Prefixes.PLAYLIST_PREFIX.count))
                if let intValue = Int(version) {
                    status.playlistVersion = intValue
                }
            }
        }
        //print(status.currentSong)
        // A real status reply always carries "state:". An empty one means this was some other command's
        // reply; publishing it would blank the current song and volume in the UI.
        if status.state.isEmpty {
            self.listener?.onError("Unexpected reply to status request")
        } else {
            self.listener?.onStatus(status)
        }
        if let c = self.connection {
            self.connectionPool.release(connection: c)
        }
    }

    override func onError(err: String) {
        self.listener?.onError(err)
        if let c = self.connection {
            self.connectionPool.release(connection: c)
        }
    }
}

enum MPDCommand {
    case play
    case playid
    case pause
    case stop
    case previous
    case next
    case setVolume
    case clear
    case seek
}

class RunCommandHandler: MPDPooledClient {
    var connection: MPDConnection?
    var songId: Int?
    var volume: Int?
    var position: Float?
    var command: MPDCommand?
    var listener: ErrorListener?
    var cmdlistener: CommandListener?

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
            case .seek:
                command += "seekcur \(self.position!)\n"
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
    
    func setVolume(_ volume: Int, listener: ErrorListener?, cmdlistener: CommandListener?) {
        self.volume = volume
        self.command = .setVolume
        self.listener = listener
        self.cmdlistener = cmdlistener
        self.initConnection()
    }
    
    // cmdlistener.onComplete() is called once MPD has acknowledged the clear.
    func clear(listener: ErrorListener?, cmdlistener: CommandListener? = nil) {
        self.command = .clear
        self.listener = listener
        self.cmdlistener = cmdlistener
        self.initConnection()
    }

    func seek(_ position: Float, listener: ErrorListener?, cmdlistener: CommandListener?) {
        self.position = position
        self.command = .seek
        self.listener = listener
        self.cmdlistener = cmdlistener
        self.initConnection()
    }

    override func onResponse(data: String) {
        // Release first so a follow-up request from the callback can reuse this connection.
        if let c = self.connection {
            self.connectionPool.release(connection: c)
        }
        cmdlistener?.onComplete()
    }

    override func onError(err: String) {
        self.listener?.onError(err)
        if let c = self.connection {
            self.connectionPool.release(connection: c)
        }
    }
}

class AddSongsToQueueHandler: MPDPooledClient {
    var connection: MPDConnection?
    var songs: [Song]?
    
    func addSongs(songs: [Song], autoplay: Bool = false) {
        self.songs = songs
        
        do {
            self.connection = try connectionPool.getConnection()
            var command: String = "command_list_begin\n"
            if autoplay {
                command += "clear\n"
            }
            for song in self.songs! {
                let file = fromBase64(song.b64file)
                if file != nil {
                    command += "add \"\(file!)\"\n"
                }
            }
            if autoplay {
                command += "play\n"
            }
            command += "command_list_end\n"
            print(command)
            try self.connection!.runCommand(self, cmd: command)
        } catch {
        }
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)

        for _ in lines {}
        self.connectionPool.release(connection: self.connection!)
    }

    // Without this an MPD error ("ACK ...") leaked the pooled connection.
    override func onError(err: String) {
        print("AddSongsToQueueHandler err \(err)")
        if let c = self.connection {
            self.connectionPool.release(connection: c)
        }
    }
}

class AddSongsToPlaylistHandler: MPDPooledClient {
    var connection: MPDConnection?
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
        print(data)
        for _ in lines {}
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        print(err)
        if let c = self.connection {
            self.connectionPool.release(connection: c)
        }
    }
}


class SearchDBHandler: MPDPooledClient {
    var listener: SearchListener?
    var connection: MPDConnection?
    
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
        var i: Int = -1
        
        for line in lines {
            if line.hasPrefix(Prefixes.TITLE_PREFIX) {
                songs[i].title = String(line.dropFirst(Prefixes.TITLE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                songs[i].artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                songs[i].albumArtist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                songs[i].album = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
            } else if line.hasPrefix(Prefixes.TRACK_PREFIX) {
                let track = String(line.dropFirst(Prefixes.TRACK_PREFIX.count))
                if let intValue = Int(track) {
                    songs[i].track = intValue
                }
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                var song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
                song.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                song.b64file = toBase64(song.file)
                songs.append(song)
                i += 1
            } else if line.hasPrefix(Prefixes.DURATION_PREFIX) {
                let duration = String(line.dropFirst(Prefixes.DURATION_PREFIX.count))
                if let value = Float(duration) {
                    songs[i].duration = value
                }
            } else if (line.hasPrefix(Prefixes.TIME_PREFIX)) {
                let time = String(line.dropFirst(Prefixes.TIME_PREFIX.count))
                if let intValue = Int(time) {
                    songs[i].time = intValue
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
    var connection: MPDConnection?
    var uri: String?
    
    func list(listener: FilesListener?, uri: String) {
        self.listener = listener
        self.uri = uri
        
        do {
            self.connection = try connectionPool.getConnection()
            var command: String = "command_list_begin\n"
            command += "decoders\n"
            command += "lsinfo"
            if let uri = self.uri {
                command += " \"\(uri)\""
            }
            command += "\n"
            command += "command_list_end\n"
            try self.connection!.runCommand(self, cmd: command)
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onResponse(data: String) {
        var suffixes: [String] = []
        let playlistSuffixes: [String] = ["cue", "pls", "asx", "xspf"]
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
                let idx = file.file.lastIndex(of: "/")
                let nextidx = file.file.index(idx!, offsetBy: 1)
                let filename = file.file.suffix(from: nextidx)
                if !filename.starts(with: "._") {
                    for suffix in suffixes {
                        if file.file.hasSuffix(".\(suffix)") {
                            files.append(file)
                            break
                        }
                    }
                }
                file = File(id: UUID(), file: "", b64file: "", artist: "", album: "", title: "")
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                file.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                file.b64file = toBase64(file.file)
            } else if line.hasPrefix(Prefixes.DIR_PREFIX) {
                let dir = String(line.dropFirst(Prefixes.DIR_PREFIX.count))
                if !files.contains(where: { $0.file == dir }) {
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
            } else if line.hasPrefix(Prefixes.SUFFIX_PREFIX) {
                let suffix = String(line.dropFirst(Prefixes.SUFFIX_PREFIX.count))
                suffixes.append(suffix)
            } else if line.hasPrefix(Prefixes.PLUGIN_PREFIX) {
            } else if line.hasPrefix(Prefixes.PLAYLIST_PREFIX) {
                let playlist = String(line.dropFirst(Prefixes.PLAYLIST_PREFIX.count))
                let idx = playlist.lastIndex(of: "/")
                if idx == nil {
                    continue
                }
                let nextidx = playlist.index(idx!, offsetBy: 1)
                let name = playlist.suffix(from: nextidx)
                if !name.starts(with: "._") {
                    for suffix in playlistSuffixes {
                        if playlist.hasSuffix(".\(suffix)") {
                            files.append(File(id: UUID(), file: playlist, b64file: toBase64(playlist), artist: "", album: "", title: ""))
                        }
                    }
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

enum PLCommand {
    case delete
    case move
    case remove
    case play
}

class PlaylistCommandHandler: MPDPooledClient {
    var connection: MPDConnection?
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

    // Without this an MPD error ("ACK ...") leaked the pooled connection.
    override func onError(err: String) {
        print("PlaylistCommandHandler err \(err)")
        if let c = self.connection {
            self.connectionPool.release(connection: c)
        }
    }
}

class GetAllGenresHandler: MPDPooledClient {
    var listener: GenresListener?
    var connection: MPDConnection?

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
    var connection: MPDConnection?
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
        var i:Int = -1
        
        for line in lines {
            if line.hasPrefix(Prefixes.TITLE_PREFIX) {
                songs[i].title = String(line.dropFirst(Prefixes.TITLE_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                songs[i].artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUMARTIST_PREFIX) {
                songs[i].albumArtist = String(line.dropFirst(Prefixes.ALBUMARTIST_PREFIX.count))
            } else if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                songs[i].album = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
            } else if line.hasPrefix(Prefixes.TRACK_PREFIX) {
                let track = String(line.dropFirst(Prefixes.TRACK_PREFIX.count))
                if let intValue = Int(track) {
                    songs[i].track = intValue
                }
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                var song = Song(id: UUID(), title: "", track: 0, time: 0, duration: 0, artist: "", albumArtist: "", file: "", b64file: "", album:"", qid: 0, position: 0, name: "")
                song.file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                song.b64file = toBase64(song.file)
                songs.append(song)
                i += 1
            } else if line.hasPrefix(Prefixes.DURATION_PREFIX) {
                let duration = String(line.dropFirst(Prefixes.DURATION_PREFIX.count))
                if let value = Float(duration) {
                    songs[i].duration = value
                }
            } else if line.hasPrefix(Prefixes.TIME_PREFIX) {
                let time = String(line.dropFirst(Prefixes.TIME_PREFIX.count))
                if let value = Int(time) {
                    songs[i].time = value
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

enum QueueCommand {
    case delete
    case move
    case moveAfterCurrent
}

class QueueCommandHandler: MPDPooledClient {
    var connection: MPDConnection?
    var id: Int = 0
    var to: Int = 0
    var command: QueueCommand?
    // Called once with nil on success, or with an error message (transport error or MPD "ACK ...").
    private var completion: ((String?) -> Void)?

    func initConnection() {
        let command: String
        switch self.command! {
        case .move:
            command = "swapid \(self.id) \(self.to)\n"
        case .delete:
            command = "deleteid \(self.id)\n"
        case .moveAfterCurrent:
            command = "moveid \(self.id) +0\n"
        }
        print(command)
        do {
            let conn = try connectionPool.getConnection()
            self.connection = conn
            do {
                try conn.runCommand(self, cmd: command)
            } catch {
                release()
                finish(error.localizedDescription)
            }
        } catch {
            print("QueueCommandHandler could not get a connection: \(error)")
            finish(error.localizedDescription)
        }
    }

    private func release() {
        if let c = self.connection {
            self.connectionPool.release(connection: c)
        }
        self.connection = nil
    }

    private func finish(_ error: String?) {
        let c = self.completion
        self.completion = nil   // guarantees the completion fires at most once
        c?(error)
    }
    
    func move(_ id: Int, to: Int, completion: ((String?) -> Void)? = nil) {
        self.id = id
        self.to = to
        self.command = .move
        self.completion = completion
        self.initConnection()
    }
    
    func moveAfterCurrent(_ id: Int, completion: ((String?) -> Void)? = nil) {
        self.id = id
        self.command = .moveAfterCurrent
        self.completion = completion
        self.initConnection()
    }
    
    func delete(_ id: Int, completion: ((String?) -> Void)? = nil) {
        self.id = id
        self.command = .delete
        self.completion = completion
        self.initConnection()
    }
    
    override func onResponse(data: String) {
        release()
        // A command list can fail part-way, so look for an ACK line anywhere in the reply.
        let ack = data.split(whereSeparator: \.isNewline).first { $0.hasPrefix("ACK") }
        finish(ack.map { String($0) })
    }
    
    override func onError(err: String) {
        print("QueueCommandHandler err \(err)")
        release()
        finish(err)
    }
}

class RandomQueueHandler: MPDPooledClient {
    var listener: CommandListener?
    var connection: MPDConnection?
    var count = 0
    // false while waiting for the search results, true once the clear+add batch has been sent
    private var applying = false

    private func release() {
        if let c = self.connection {
            self.connectionPool.release(connection: c)
        }
        self.connection = nil
    }

    func generate(size: Int, songCount: Int, listener: CommandListener?) {
        self.listener = listener
        do {
            self.connection = try connectionPool.getConnection()
            let count = 0...size
            var command: String = "command_list_begin\n"

            for _ in count {
                var random = Float.random(in: 0.0..<1.0)
                random = random * Float(songCount-1)
                let index = Int(floor(random))+1
                let indexstr = "\(index):\(index+1)"
                command += "search title \"\" window \(indexstr)\n";
            }
            command += "command_list_end\n"

            try self.connection!.runCommand(self, cmd: command)
        } catch {
            self.listener?.onError(error.localizedDescription)
        }
    }

    override func onResponse(data: String) {
        if applying {
            // Reply to the clear+add batch. Only now is the connection free for anyone else:
            // releasing it earlier let this reply arrive at an unrelated handler.
            release()
            self.listener?.onComplete()
            return
        }

        let lines = data.split(whereSeparator: \.isNewline)
        var run: Bool = false
        var command: String = "command_list_begin\n"
        command += "clear\n";
        for line in lines {
            if line.hasPrefix(Prefixes.FILE_PREFIX) {
                run = true
                let file = cleanse(String(line.dropFirst(Prefixes.FILE_PREFIX.count)))
                command += "add \"\(file)\"\n";
            }
        }
        command += "command_list_end\n"
        guard run, let connection = self.connection else {
            release()
            return
        }
        applying = true
        do {
            // The connection stays ours until the reply to this batch arrives.
            try connection.runCommand(self, cmd: command)
        } catch {
            release()
            self.listener?.onError(error.localizedDescription)
        }
    }
    
    override func onError(err: String) {
        print("Random Queue error: \(err)")
        release()
        self.listener?.onError(err)
    }
}

class GetSettingsHandler: MPDPooledClient {
    var listener: SettingsListener?
    var connection: MPDConnection?
    
    func getSettings(listener: SettingsListener?) {
        self.listener = listener
        do {
            self.connection = try connectionPool.getConnection()
            var command: String = "command_list_begin\n"
            command += "status\n";
            command += "replay_gain_status\n";
            command += "command_list_end\n";
            try self.connection!.runCommand(self, cmd: command)
        } catch {
        }
    }
    
    override func onResponse(data: String) {
        var settings = MPDSettings(id: UUID(), repeatMode: false, randomMode: false, singleMode: SingleMode.off, consumeMode: ConsumeMode.off, crossfade: 0, replayGainMode: ReplayGain.off)
        
        let lines = data.split(whereSeparator: \.isNewline)
        for line in lines {
            if line.hasPrefix(Prefixes.REPLAY_GAIN_MODE) {
                let replayGain = String(line.dropFirst(Prefixes.REPLAY_GAIN_MODE.count))
                switch replayGain {
                case "off":
                    settings.replayGainMode = .off
                case "track":
                    settings.replayGainMode = .track
                case "album":
                    settings.replayGainMode = .album
                case "auto":
                    settings.replayGainMode = .auto
                default:
                    settings.replayGainMode = .off
                }
            } else if line.hasPrefix(Prefixes.REPEAT_PREFIX) {
                let repeatMode = String(line.dropFirst(Prefixes.REPEAT_PREFIX.count))
                switch repeatMode {
                case "0":
                    settings.repeatMode = false
                case "1":
                    settings.repeatMode = true
                default:
                    settings.repeatMode = false
                }
            } else if line.hasPrefix(Prefixes.CONSUME_PREFIX) {
                let consumeMode = String(line.dropFirst(Prefixes.CONSUME_PREFIX.count))
                switch consumeMode {
                case "0":
                    settings.consumeMode = .off
                case "1":
                    settings.consumeMode = .on
                case "oneshot":
                    settings.consumeMode = .oneshot
                default:
                    settings.consumeMode = .off
                }
            } else if line.hasPrefix(Prefixes.CROSS_FADE_PREFIX) {
                let crossfade = String(line.dropFirst(Prefixes.CROSS_FADE_PREFIX.count))
                if let value = Int(crossfade) {
                    settings.crossfade = value
                }
            } else if line.hasPrefix(Prefixes.SINGLE_PREFIX) {
                let singleMode = String(line.dropFirst(Prefixes.SINGLE_PREFIX.count))
                switch singleMode {
                case "0":
                    settings.singleMode = .off
                case "1":
                    settings.singleMode = .on
                case "oneshot":
                    settings.singleMode = .oneshot
                default:
                    settings.singleMode = .off
                }
            } else if line.hasPrefix(Prefixes.RANDOM_PREFIX) {
                let random = String(line.dropFirst(Prefixes.RANDOM_PREFIX.count))
                switch random {
                case "0":
                    settings.randomMode = false
                case "1":
                    settings.randomMode = true
                default:
                    settings.randomMode = false
                }
            }
        }
        listener?.onSettings(settings: settings)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.connectionPool.release(connection: self.connection!)
    }
}

class SettingsCommandHandler: MPDPooledClient {
    var connection: MPDConnection?
 
    func initConnection(command: String) {
        print("running command \(command)")
        do {
            self.connection = try connectionPool.getConnection()
            try self.connection!.runCommand(self, cmd: command)
        } catch {
        }
    }
    
    func setRandom(value: Bool) {
        self.initConnection(command: value ? "random 1\n" : "random 0\n")
    }
    
    func setRepeat(value: Bool) {
        self.initConnection(command: value ? "repeat 1\n" : "repeat 0\n")
    }
    
    func setSingle(value: SingleMode) {
        var command = "single "
        switch value {
        case .on:
            command += "1\n"
            break
        case .off:
            command += "0\n"
            break
        case .oneshot:
            command += "oneshot\n"
        }
        self.initConnection(command: command)
    }
    
    func setConsume(value: ConsumeMode) {
        var command = "consume "
        switch value {
        case .on:
            command += "1\n"
            break
        case .off:
            command += "0\n"
            break
        case .oneshot:
            command += "oneshot\n"
        }
        self.initConnection(command: command)
    }

    func setReplayGain(value: ReplayGain) {
        var command = "replay_gain_mode "
        switch value {
        case .off:
            command += "off\n"
            break
        case .track:
            command += "track\n"
            break
        case .album:
            command += "album\n"
            break
        case .auto:
            command += "auto\n"
            break
        }
        self.initConnection(command: command)
    }
    
    func setCrossFade(value: Int) {
        self.initConnection(command: "crossfade \(value)\n")
    }
    
    func updateDatabase() {
        self.initConnection(command: "update\n")
    }

    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)

        for line in lines {
            print("settings command result = \(line)")
        }
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.connectionPool.release(connection: self.connection!)
    }
}

class GetAlbumsArtistsSongHandler: MPDPooledClient {
    var listener: AlbumArtistFileListener?

    var connection: MPDConnection?

    func get(listener: AlbumArtistFileListener) {
        self.listener = listener
        do {
            self.connection = try connectionPool.getConnection()
            let command: String = "search \"(track == \\\"1\\\")\"\n"
            try self.connection!.runCommand(self, cmd: command)
        } catch {
        }
    }
    
    override func onResponse(data: String) {
        let lines = data.split(whereSeparator: \.isNewline)
        var details: [(album:Album, uri:String)] = []
        var i: Int = -1
        for line in lines {
            if line.hasPrefix(Prefixes.ALBUM_PREFIX) {
                let album = String(line.dropFirst(Prefixes.ALBUM_PREFIX.count))
                details[i].album.name = album
            } else if line.hasPrefix(Prefixes.ARTIST_PREFIX) {
                let artist = String(line.dropFirst(Prefixes.ARTIST_PREFIX.count))
                details[i].album.artist = artist
            } else if line.hasPrefix(Prefixes.FILE_PREFIX) {
                let file = String(line.dropFirst(Prefixes.FILE_PREFIX.count))
                let rec = (album: Album(id: UUID(), name: "", artist: ""), uri:file)
                details.append(rec)
                i += 1
            }
        }
        self.listener?.onComplete(details: details)
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onError(err: String) {
        self.connectionPool.release(connection: self.connection!)
    }
}

class OutputsHandler: MPDPooledClient {
    var listener: OutputsListener?
    var connection: MPDConnection?
    var processResponse: Bool = true
    
    func get(listener: OutputsListener) {
        processResponse = true
        self.listener = listener
        do {
            self.connection = try connectionPool.getConnection()
            let command: String = "outputs\n"
            try self.connection!.runCommand(self, cmd: command)
        } catch {
        }
    }
    
    func enableOutput(id: String) {
        processResponse = false
        do {
            self.connection = try connectionPool.getConnection()
            let command: String = "enableoutput \(id)\n"
            try self.connection!.runCommand(self, cmd: command)
        } catch {
        }
    }
    
    func disableOutput(id: String) {
        processResponse = false
        do {
            self.connection = try connectionPool.getConnection()
            let command: String = "disableoutput \(id)\n"
            try self.connection!.runCommand(self, cmd: command)
        } catch {
        }
    }
    
    override func onError(err: String) {
        self.connectionPool.release(connection: self.connection!)
    }
    
    override func onResponse(data: String) {
        if !processResponse {
            self.connectionPool.release(connection: self.connection!)
            return
        }
        var outputs: [Output] = []
        let lines = data.split(whereSeparator: \.isNewline)
        var i: Int = -1

        for line in lines {
            if line.hasPrefix(Prefixes.OUTPUTID_PREFIX) {
                let id = String(line.dropFirst(Prefixes.OUTPUTID_PREFIX.count))
                let output: Output = Output(id: UUID(), outputId: id, name: "", enabled: false, plugin: "")
                outputs.append(output)
                i += 1
            } else if line.hasPrefix(Prefixes.OUTPUTNAME_PREFIX) {
                let name = String(line.dropFirst(Prefixes.OUTPUTNAME_PREFIX.count))
                outputs[i].name = name
            } else if line.hasPrefix(Prefixes.OUTPUTENABLED_PREFIX) {
                let enabled = String(line.dropFirst(Prefixes.OUTPUTENABLED_PREFIX.count))
                outputs[i].enabled = enabled == "1" ? true : false
            } else if line.hasPrefix(Prefixes.PLUGIN_PREFIX) {
                let plugin = String(line.dropFirst(Prefixes.PLUGIN_PREFIX.count))
                outputs[i].plugin = plugin
            }
        }
        listener?.onOutputs(outputs: outputs)
        self.connectionPool.release(connection: self.connection!)
    }
}
