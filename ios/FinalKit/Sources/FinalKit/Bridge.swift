#if DEBUG
import Foundation
import Network

/// A debug build's stand-in for ssh, so a simulator reaches a scratch server on this Mac with no
/// sshd: `-bridge <port>` sends each command to a bridge on 127.0.0.1 that runs it with `sh -c`
/// (its first line, the command in base64), and the bytes go both ways as an ssh channel's do.
public enum Bridge {
    public static var port: UInt16? {
        let p = UserDefaults.standard.integer(forKey: "bridge")
        return p > 0 && p < 65536 ? UInt16(p) : nil
    }

    public static func open(_ port: UInt16, _ command: String) async throws -> any Exec {
        let ch = BridgeChannel(NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp))
        try await ch.start()
        ch.write(Data(command.utf8).base64EncodedString() + "\n")
        ch.receive()
        return ch
    }
}

final class BridgeChannel: Exec, @unchecked Sendable {
    let conn: NWConnection
    let output: AsyncStream<Output>
    private let sink: AsyncStream<Output>.Continuation
    private let queue = DispatchQueue(label: "final.bridge")
    private var started = false

    init(_ c: NWConnection) {
        conn = c
        (output, sink) = AsyncStream.makeStream(bufferingPolicy: .unbounded)
    }

    func start() async throws {
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in
            conn.stateUpdateHandler = { [self] st in
                switch st {
                case .ready:
                    if !started { started = true; k.resume() }
                case let .failed(e), let .waiting(e):
                    if !started { started = true; k.resume(throwing: SSHFailure.other("bridge: \(e)")) }
                    conn.cancel()
                case .cancelled:
                    sink.yield(.end)
                    sink.finish()
                default: break
                }
            }
            conn.start(queue: queue)
        }
    }

    func receive() {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [self] data, _, end, err in
            if let d = data, !d.isEmpty { sink.yield(.bytes(Array(d))) }
            if end || err != nil {
                sink.yield(.end)
                sink.finish()
                return
            }
            receive()
        }
    }

    func write(_ text: String) { conn.send(content: Data(text.utf8), completion: .contentProcessed { _ in }) }
    func close() { conn.cancel() }
}
#endif
