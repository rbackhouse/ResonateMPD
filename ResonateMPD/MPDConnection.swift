//
//  MPDConnection.swift
//  ResonateMPD
//
//  Created by Richard Backhouse on 4/20/25.
//

import NIO
/*
protocol MPDListener {
    func onResponse(data: String)
    func onResponseError()
    func onError(err: String)
    func onInit(version: String)
    func onStateChange(msg: String)
    func nnPauseResume()
    func onTimeout()
}

class MPDConnection {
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
    
    func connect(delegate: MPDListener?) throws {
        let bootstrap = ClientBootstrap(group: self.eventLoopGroup)
            .channelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
            .channelInitializer { channel in {
                let handler = MPDMsgHandler()
                handler.delegate = delegate
                return channel.pipeline.addHandler(handler)
            }()
            }
        print("MPD client connecting to \(host):\(port)")
        self.channel = try bootstrap.connect(host: self.host, port: self.port).wait()
        print("MPD client connected to \(host):\(port)")
    }
    
    func connectAsync(delegate: MPDListener?) -> EventLoopFuture<Channel>  {
        let bootstrap = ClientBootstrap(group: self.eventLoopGroup)
            .channelOption(ChannelOptions.socketOption(.so_reuseaddr), value: 1)
            .channelInitializer { channel in {
                let handler = MPDMsgHandler()
                handler.delegate = delegate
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
    
    func writeMessage(_ message: String) throws {
        if message.last != "\n" {
            print("missing newline in Message: \(message)")
        }
        var buffer = self.channel.allocator.buffer(capacity: message.utf8.count)
        buffer.writeString(message)
        let _ = self.channel.writeAndFlush(buffer)
    }
    
    func disconnect() throws {
        print("MPD client disconnecting from \(host):\(port)")
        let _ = self.channel.close()
    }
}

final class MPDMsgHandler: ChannelInboundHandler {
    typealias InboundIn = ByteBuffer
    typealias OutboundOut = ByteBuffer
    var delegate: MPDListener?
    var buffer = [UInt8]()
    var binaryFound = false
    
    func findInit() -> Bool {
        let data = String(bytes: self.buffer, encoding: String.Encoding.utf8)
        let response = data ?? ""
        return response.hasPrefix("OK MPD")
    }
    
    func findBinary() {
        //let length = self.buffer.count
    }
    
    func findError() -> Bool {
        let data = String(bytes: self.buffer, encoding: String.Encoding.utf8)
        let response = data ?? ""
        let err = response.hasPrefix("ACK [")
        return err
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
    
    func channelRead(
        context: ChannelHandlerContext,
        data: NIOAny
    ) {
        let input = self.unwrapInboundIn(data)
        let bytes = input.getBytes(at: 0, length: input.readableBytes)
        self.buffer.append(contentsOf: bytes ?? [])
        
        findBinary()

        if findBufferEnd() {
            let data = String(bytes: buffer, encoding: String.Encoding.utf8)
            self.buffer.removeAll()
            self.delegate?.onResponse(data: data ?? "")
        }
        
        if findInit() {
            let data = String(bytes: self.buffer, encoding: String.Encoding.utf8) ?? ""
            self.buffer.removeAll()
            self.delegate?.onInit(version: data)
        }
            
        if findError() {
            let err = String(bytes: buffer, encoding: String.Encoding.utf8)
            print("MPD Error: \(err ?? "Unknown")")
            self.buffer.removeAll()
            self.delegate?.onError(err: err ?? "")
        }
    }
    
    func errorCaught(
        context: ChannelHandlerContext,
        error: Error
    ) {
        print("Error: \(error)")
        context.close(promise: nil)
        self.delegate?.onError(err: error.localizedDescription)
    }
    
    func channelActive(context: ChannelHandlerContext) {
        self.delegate?.onStateChange(msg: "connected")
    }
    
    func channelInactive(context: ChannelHandlerContext) {
        self.delegate?.onStateChange(msg: "disconnected")
    }
    
    func channelReadComplete(context: ChannelHandlerContext) {
        context.flush()
    }
}
*/
