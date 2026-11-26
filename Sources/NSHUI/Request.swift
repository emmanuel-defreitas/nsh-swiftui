import Foundation

/// A command with a correlated reply event. Both envelopes contain an id and a value.
public struct NSHRequest<Module: NSHContract, Input: Encodable, Reply: Decodable & Sendable>: Sendable {
    public let name: String
    public let replyEvent: String
    public init(_ name: String, reply: String) {
        self.name = name
        self.replyEvent = reply
    }
}

private struct Outgoing<Value: Encodable>: Encodable { let id: String; let value: Value }
private struct Incoming<Value: Decodable & Sendable>: Decodable, Sendable { let id: String; let value: Value }

extension NSHSession {
    /// Waits for this request's reply. Cancellation, timeout or unmount releases the subscription.
    public func request<Input, Reply>(_ request: NSHRequest<Module, Input, Reply>, _ input: Input,
                                      timeout: Duration = .seconds(10)) async throws -> Reply {
        try Task.checkCancellation()
        let id = UUID()
        let token = id.uuidString
        let replyName = request.replyEvent
        let (responses, continuation) = AsyncThrowingStream<Reply, Error>.makeStream(bufferingPolicy: .bufferingNewest(1))
        try check(replyName)
        // Read the id first; different requests may share a reply channel and use different schemas.
        listeners[id] = { name, data in
            guard name == replyName,
                  let header = try? JSONDecoder().decode(ReplyID.self, from: data), header.id == token else { return }
            do {
                let response = try JSONDecoder().decode(Incoming<Reply>.self, from: data)
                continuation.yield(response.value)
                continuation.finish()
            } catch { continuation.finish(throwing: error) }
        }
        completions[id] = { continuation.finish(throwing: NSHError("The requesting pane closed.")) }
        defer { remove(id); continuation.finish() }
        try send(NSHCommand<Module, Outgoing<Input>>(request.name), Outgoing(id: token, value: input))
        return try await withThrowingTaskGroup(of: Reply.self) { group in
            defer { group.cancelAll() }
            group.addTask {
                for try await value in responses { return value }
                throw CancellationError()
            }
            group.addTask {
                try await Task.sleep(for: timeout)
                throw NSHError("Timed out waiting for '\(replyName)'.")
            }
            guard let reply = try await group.next() else { throw CancellationError() }
            return reply
        }
    }
}
private struct ReplyID: Decodable { let id: String }
