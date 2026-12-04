import AppKit

/// One live module instance and its communication channel. Own the session above the view body.
@MainActor
public final class NSHSession<Module: NSHContract> {
    public let bundle: NSHBundle<Module>
    private let arguments: String
    private var native: Native?
    private var instance: OpaquePointer?
    private var generation: UInt64?
    typealias Listener = (String, Data) -> Void
    var listeners: [UUID: Listener] = [:]
    var completions: [UUID: () -> Void] = [:]
    var viewListener: Listener?
    fileprivate var afterMount: [UUID: () -> Void] = [:]
    fileprivate var mounted: Bool { instance != nil }
    weak var scope: NSHScope?
    public private(set) var address: String?

    init(bundle: NSHBundle<Module>, arguments: String) {
        self.bundle = bundle
        self.arguments = arguments
    }

    func mount() throws -> NSView {
        guard instance == nil else { throw NSHError("This session already has a mounted view. Make a session for each pane.") }
        let runtime = try Native.load(runtimeLibrary: bundle.runtimeLibrary)
        let id = Native.nextID()
        let (handle, view) = try runtime.mount(bundle, arguments: arguments, id: id)
        native = runtime
        instance = handle
        generation = id
        Native.listeners[id] = { [weak self] name, data in self?.receive(name, data) }
        for action in Array(afterMount.values) { action() }
        return view
    }

    func receive(_ name: String, _ data: Data) {
        viewListener?(name, data)
        for listener in Array(listeners.values) { listener(name, data) }
    }

    func unmount() {
        if let generation { Native.listeners.removeValue(forKey: generation) }
        generation = nil
        viewListener = nil
        if let instance { native?.stop(instance) }
        instance = nil
        for finish in Array(completions.values) { finish() }
        for id in completions.keys { listeners.removeValue(forKey: id) }
        completions.removeAll()
    }

    /// Encodes a command and hands it to this mounted instance. Delivery does not wait for a reply.
    public func send<P>(_ command: NSHCommand<Module, P>, _ payload: P) throws {
        guard let native, let instance else { throw NSHError("The destination pane is not mounted.") }
        try native.send(instance, command.name, String(decoding: try JSONEncoder().encode(payload), as: UTF8.self))
    }

    func check(_ name: String) throws {
        guard bundle.events.contains(name) else { throw NSHError("Event '\(name)' is absent from \(bundle.id)'s host capabilities.") }
    }

    func observe<P>(_ event: NSHEvent<Module, P>, id: UUID, receive: @escaping (Result<P, Error>) -> Void) throws {
        try check(event.name)
        listeners[id] = { name, data in
            guard event.name == name else { return }
            receive(Result { try JSONDecoder().decode(P.self, from: data) })
        }
    }

    func remove(_ id: UUID) { listeners[id] = nil; completions[id] = nil }

    /// Yields decoded events to one consumer. Each call creates an independent subscription.
    /// Cancellation detaches the consumer. Unmounting finishes the sequence.
    public func events<P: Sendable>(_ event: NSHEvent<Module, P>,
        bufferingPolicy: AsyncThrowingStream<P, Error>.Continuation.BufferingPolicy = .bufferingNewest(64)
    ) throws -> AsyncThrowingStream<P, Error> {
        try check(event.name)
        let id = UUID()
        let (stream, channel) = AsyncThrowingStream<P, Error>.makeStream(bufferingPolicy: bufferingPolicy)
        try observe(event, id: id) { result in
            switch result {
            case .success(let value): channel.yield(value)
            case .failure(let error): channel.finish(throwing: error)
            }
        }
        completions[id] = { channel.finish() }
        channel.onTermination = { [weak self] _ in Task { @MainActor in self?.remove(id) } }
        return stream
    }

    fileprivate func setAddress(_ address: String, scope: NSHScope) {
        self.address = address
        self.scope = scope
    }
}

/// Chooses whether a route represents a one-time action or current state.
public enum NSHRouteDelivery {
    /// Forward immediately and report an unavailable destination through the route's error handler.
    case event
    /// Keep the latest value and apply it when the destination mounts again.
    case latest
}

/// A host-owned namespace. Create one per window or independent pane group.
@MainActor
public final class NSHScope {
    private var addresses: [String: AnyObject] = [:]
    private var routes: [UUID: () -> Void] = [:]
    public init() {}

    /// Allocates a named instance. Addresses are unique for the lifetime of this scope.
    public func pane<M>(_ address: String, bundle: NSHBundle<M>, arguments: M.Arguments) throws -> NSHSession<M> {
        guard !address.isEmpty, addresses[address] == nil else { throw NSHError("Empty or duplicate pane address '\(address)'.") }
        let pane = try bundle.makeSession(arguments: arguments)
        pane.setAddress(address, scope: self)
        addresses[address] = pane
        return pane
    }

    /// Forwards an event as a command to another pane. A view handler can observe the same event.
    @discardableResult
    public func route<A, B, Input, Output>(from source: NSHSession<A>, event: NSHEvent<A, Input>,
        to destination: NSHSession<B>, command: NSHCommand<B, Output>,
        delivery: NSHRouteDelivery = .event, transform: @escaping (Input) throws -> Output, onError: @escaping (Error) -> Void
    ) throws -> UUID {
        guard source.scope === self, destination.scope === self else { throw NSHError("Both panes must belong to this scope.") }
        let id = UUID()
        var replay: (() throws -> Void)?
        try source.observe(event, id: id) { [weak self, weak destination] result in
            guard self != nil, let destination else { return }
            do {
                let value = try transform(result.get())
                if delivery == .latest {
                    replay = { [weak destination] in try destination?.send(command, value) }
                    if !destination.mounted { return }
                }
                try destination.send(command, value)
            } catch { onError(error) }
        }
        if delivery == .latest {
            destination.afterMount[id] = { [weak self] in
                guard self != nil else { return }
                do { try replay?() } catch { onError(error) }
            }
        }
        routes[id] = { [weak source, weak destination] in
            source?.remove(id)
            destination?.afterMount.removeValue(forKey: id)
        }
        return id
    }

    /// Stops forwarding one route without disturbing other subscriptions.
    public func disconnect(_ route: UUID) { routes.removeValue(forKey: route)?() }
}
