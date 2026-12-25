import Foundation
import CryptoKit
import NIOCore
import NIOPosix
import NIOSSH

/// Why the ssh link failed, in words `trouble` reads.
public enum SSHFailure: Error, CustomStringConvertible, Sendable {
    /// The machine's key is not known yet: the person trusts it once.
    case newHost(fingerprint: String, key: String)
    case changedHost(fingerprint: String)
    case refused
    case closed
    case other(String)

    public var description: String {
        switch self {
        case .newHost: "is new to this iPhone"
        case .changedHost: "host key has changed"
        case .refused: "permission denied (publickey)"
        case .closed: "connection closed"
        case let .other(s): s
        }
    }
}

/// What the app knows of machines' keys: trust on first use, a changed key refused.
public protocol HostKeys: Sendable {
    func known(_ host: String) -> String?
}

/// The SHA-256 fingerprint of an OpenSSH public key line, as ssh prints it.
public func fingerprint(_ openSSH: String) -> String {
    let parts = openSSH.split(separator: " ")
    guard parts.count >= 2, let raw = Data(base64Encoded: String(parts[1])) else { return "" }
    let digest = SHA256.hash(data: raw)
    return "SHA256:" + Data(digest).base64EncodedString().replacingOccurrences(of: "=", with: "")
}

private final class KeyAuth: NIOSSHClientUserAuthenticationDelegate, @unchecked Sendable {
    let user: String
    let key: NIOSSHPrivateKey
    var tried = false
    init(user: String, key: NIOSSHPrivateKey) { self.user = user; self.key = key }

    func nextAuthenticationType(availableMethods: NIOSSHAvailableUserAuthenticationMethods, nextChallengePromise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>) {
        guard !tried, availableMethods.contains(.publicKey) else {
            nextChallengePromise.fail(SSHFailure.refused)
            return
        }
        tried = true
        nextChallengePromise.succeed(NIOSSHUserAuthenticationOffer(username: user, serviceName: "", offer: .privateKey(.init(privateKey: key))))
    }
}

private final class HostCheck: NIOSSHClientServerAuthenticationDelegate, @unchecked Sendable {
    let host: String
    let keys: HostKeys
    init(host: String, keys: HostKeys) { self.host = host; self.keys = keys }

    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        let line = String(openSSHPublicKey: hostKey)
        let print = fingerprint(line)
        switch keys.known(host) {
        case nil: validationCompletePromise.fail(SSHFailure.newHost(fingerprint: print, key: line))
        case let k? where k == line: validationCompletePromise.succeed(())
        default: validationCompletePromise.fail(SSHFailure.changedHost(fingerprint: print))
        }
    }
}

/// Bytes a channel printed, and its end.
public enum Output: Sendable { case bytes([UInt8]), end }

private final class ChannelHandler: ChannelDuplexHandler, @unchecked Sendable {
    typealias InboundIn = SSHChannelData
    typealias InboundOut = Never
    typealias OutboundIn = SSHChannelData
    typealias OutboundOut = SSHChannelData

    let command: String
    let sink: AsyncStream<Output>.Continuation
    init(command: String, sink: AsyncStream<Output>.Continuation) { self.command = command; self.sink = sink }

    func handlerAdded(context: ChannelHandlerContext) {
        context.channel.setOption(ChannelOptions.allowRemoteHalfClosure, value: true).whenFailure { _ in }
    }

    func channelActive(context: ChannelHandlerContext) {
        context.triggerUserOutboundEvent(SSHChannelRequestEvent.ExecRequest(command: command, wantReply: false), promise: nil)
        context.fireChannelActive()
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let d = unwrapInboundIn(data)
        guard case let .byteBuffer(buf) = d.data else { return }
        sink.yield(.bytes(Array(buf.readableBytesView)))
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        if case ChannelEvent.inputClosed? = event as? ChannelEvent { sink.yield(.end) }
        context.fireUserInboundEventTriggered(event)
    }

    func channelInactive(context: ChannelHandlerContext) {
        sink.yield(.end)
        sink.finish()
        context.fireChannelInactive()
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        sink.finish()
        context.close(promise: nil)
    }
}

/// Keeps the first error the connection meets (NIOSSH sends them down the pipeline) and closes it.
private final class ConnectionErrors: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = Any
    private let lock = NSLock()
    private var error: Error?
    var first: Error? { lock.withLock { error } }
    func errorCaught(context: ChannelHandlerContext, error: Error) {
        lock.withLock { if self.error == nil { self.error = error } }
        context.close(promise: nil)
    }
}

/// A command running on the machine: its output as it comes, and its input. An ssh channel, or
/// in a debug build the bridge's (`Bridge`).
public protocol Exec: AnyObject, Sendable {
    var output: AsyncStream<Output> { get }
    func write(_ text: String)
    func close()
}

/// All a command printed once it ends, up to 8 MB.
public func collect(_ ch: any Exec) async -> String {
    var bytes: [UInt8] = []
    for await o in ch.output {
        switch o {
        case let .bytes(b): if bytes.count < 8_000_000 { bytes.append(contentsOf: b) }
        case .end: ch.close()
        }
    }
    return String(decoding: bytes, as: UTF8.self)
}

/// One channel on a connection: a command running on the machine, its output as it comes.
public final class SSHChannel: Exec {
    let channel: Channel
    public let output: AsyncStream<Output>

    init(channel: Channel, output: AsyncStream<Output>) { self.channel = channel; self.output = output }

    public func write(_ text: String) {
        var buf = channel.allocator.buffer(capacity: text.utf8.count)
        buf.writeString(text)
        channel.writeAndFlush(SSHChannelData(type: .channel, data: .byteBuffer(buf)), promise: nil)
    }

    public func close() { channel.close(promise: nil) }
}

/// A connection to a machine over ssh, with the device's key. Channels on it run commands.
public final class SSHConnection: Sendable {
    let channel: Channel
    public let lost: AsyncStream<Void>

    init(channel: Channel, lost: AsyncStream<Void>) { self.channel = channel; self.lost = lost }

    public var isActive: Bool { channel.isActive }

    /// Connects to `host`:`port` as `user`, checking the machine's key against `keys`; with
    /// `probe` it first opens a channel to know the login worked (a pairing's door runs one
    /// command whatever is asked, so it is not probed).
    public static func connect(host: String, port: Int, user: String, key: Curve25519.Signing.PrivateKey, keys: HostKeys, probe: Bool = true) async throws -> SSHConnection {
        let (lost, lostSink) = AsyncStream<Void>.makeStream()
        let errors = ConnectionErrors()
        let id = port == 22 ? host : "[\(host)]:\(port)"
        let bootstrap = ClientBootstrap(group: MultiThreadedEventLoopGroup.singleton)
            .connectTimeout(.seconds(10))
            .channelOption(ChannelOptions.socket(SocketOptionLevel(IPPROTO_TCP), TCP_NODELAY), value: 1)
            .channelOption(ChannelOptions.socket(SocketOptionLevel(SOL_SOCKET), SO_KEEPALIVE), value: 1)
            .channelInitializer { ch in
                ch.eventLoop.makeCompletedFuture {
                    let ssh = NIOSSHHandler(role: .client(.init(userAuthDelegate: KeyAuth(user: user, key: NIOSSHPrivateKey(ed25519Key: key)), serverAuthDelegate: HostCheck(host: id, keys: keys))), allocator: ch.allocator, inboundChildChannelInitializer: nil)
                    try ch.pipeline.syncOperations.addHandler(ssh)
                    try ch.pipeline.syncOperations.addHandler(errors)
                }
            }
        let channel: Channel
        do { channel = try await bootstrap.connect(host: host, port: port).get() } catch { throw SSHFailure.other(String(describing: error)) }
        channel.closeFuture.whenComplete { _ in
            lostSink.yield(())
            lostSink.finish()
        }
        let conn = SSHConnection(channel: channel, lost: lost)
        if !probe { return conn }
        // The connection is only known to work once a channel opens: that waits for the key
        // exchange and the login, and says why either failed.
        do {
            let probe = try await conn.open("true")
            probe.close()
        } catch {
            channel.close(promise: nil)
            // Why it failed is known once the connection has gone.
            for await _ in lost { break }
            if let e = errors.first as? SSHFailure { throw e }
            if let e = errors.first { throw SSHFailure.other(String(describing: e)) }
            throw error
        }
        return conn
    }

    /// Opens a channel running `command` (an exec request; the login shell runs it).
    public func open(_ command: String) async throws -> SSHChannel {
        let (output, sink) = AsyncStream<Output>.makeStream(bufferingPolicy: .unbounded)
        let promise = channel.eventLoop.makePromise(of: Channel.self)
        let ch = channel
        channel.eventLoop.execute {
            do {
                let ssh = try ch.pipeline.syncOperations.handler(type: NIOSSHHandler.self)
                ssh.createChannel(promise, channelType: .session) { child, type in
                    guard type == .session else { return child.eventLoop.makeFailedFuture(SSHFailure.other("unexpected channel")) }
                    return child.eventLoop.makeCompletedFuture { try child.pipeline.syncOperations.addHandler(ChannelHandler(command: command, sink: sink)) }
                }
            } catch { promise.fail(error) }
        }
        do {
            let child = try await promise.futureResult.get()
            return SSHChannel(channel: child, output: output)
        } catch let e as SSHFailure { throw e } catch { throw SSHFailure.other(String(describing: error)) }
    }

    /// Runs `command` and gives all it printed once it ends, up to 8 MB.
    public func run(_ command: String) async throws -> String {
        let ch = try await open(command)
        var bytes: [UInt8] = []
        for await o in ch.output {
            switch o {
            case let .bytes(b): if bytes.count < 8_000_000 { bytes.append(contentsOf: b) }
            case .end: ch.close()
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    public func close() { channel.close(promise: nil) }
}

/// The device's key: an Ed25519 key made on it, its public half as an authorized_keys line.
public enum DeviceKey {
    public static func make() -> Curve25519.Signing.PrivateKey { Curve25519.Signing.PrivateKey() }

    public static func authorizedLine(_ key: Curve25519.Signing.PrivateKey, comment: String) -> String {
        String(openSSHPublicKey: NIOSSHPrivateKey(ed25519Key: key).publicKey) + " " + comment
    }

    /// An unencrypted OpenSSH Ed25519 private key file's key (`ssh-keygen -t ed25519 -N ''`):
    /// for the simulator to use a key of the Mac it runs on, never asked of a person.
    public static func fromOpenSSH(_ pem: String) -> Curve25519.Signing.PrivateKey? {
        let body = pem.components(separatedBy: "\n").filter { !$0.hasPrefix("-----") }.joined()
        guard let data = Data(base64Encoded: body) else { return nil }
        var b = [UInt8](data)
        let magic = Array("openssh-key-v1".utf8) + [0]
        guard b.starts(with: magic) else { return nil }
        b.removeFirst(magic.count)
        func u32() -> Int? {
            guard b.count >= 4 else { return nil }
            let v = Int(b[0]) << 24 | Int(b[1]) << 16 | Int(b[2]) << 8 | Int(b[3])
            b.removeFirst(4)
            return v
        }
        func blob() -> [UInt8]? {
            guard let n = u32(), b.count >= n else { return nil }
            let v = Array(b[0..<n])
            b.removeFirst(n)
            return v
        }
        guard let cipher = blob(), String(decoding: cipher, as: UTF8.self) == "none", blob() != nil, blob() != nil, u32() == 1, blob() != nil, var priv = blob() else { return nil }
        b = priv
        guard u32() != nil, u32() != nil, let type = blob(), String(decoding: type, as: UTF8.self) == "ssh-ed25519", blob() != nil, let secret = blob(), secret.count == 64 else { return nil }
        priv = Array(secret[0..<32])
        return try? Curve25519.Signing.PrivateKey(rawRepresentation: priv)
    }
}
