import SwiftUI

/// Embeds one module session in the current SwiftUI window.
@MainActor
public struct NSHView<Contract: NSHContract>: NSViewRepresentable {
    public let session: NSHSession<Contract>
    private var handlers: [String: [(Data) throws -> Void]] = [:]
    private var errorHandler: ((Error) -> Void)?

    public init(session: NSHSession<Contract>) { self.session = session }

    /// Delivers a decoded module event on the main actor.
    public func on<P>(_ event: NSHEvent<Contract, P>, perform: @escaping @MainActor (P) -> Void) -> Self {
        var copy = self
        copy.handlers[event.name, default: []].append { data in
            perform(try JSONDecoder().decode(P.self, from: data))
        }
        return copy
    }

    /// Reports resource, lifecycle and event decoding errors on the main actor.
    public func onNSHError(_ action: @escaping @MainActor (Error) -> Void) -> Self {
        var copy = self
        copy.errorHandler = action
        return copy
    }

    public final class Coordinator {
        fileprivate var bound: NSHSession<Contract>?
        fileprivate var mounted = false
    }
    public func makeCoordinator() -> Coordinator { Coordinator() }
    public func makeNSView(context: Context) -> NSView { NSView() }
    public func updateNSView(_ container: NSView, context: Context) {
        let coordinator = context.coordinator
        if coordinator.bound !== session {
            if coordinator.mounted { coordinator.bound?.unmount() }
            coordinator.bound = session
            coordinator.mounted = false
            container.subviews.forEach { $0.removeFromSuperview() }
            do {
                for name in handlers.keys { try session.check(name) }
                let child = try session.mount()
                child.frame = container.bounds
                child.autoresizingMask = [.width, .height]
                container.addSubview(child)
                coordinator.mounted = true
            } catch {
                let label = NSTextField(wrappingLabelWithString: error.localizedDescription)
                label.frame = container.bounds
                label.autoresizingMask = [.width, .height]
                container.addSubview(label)
                if let errorHandler { DispatchQueue.main.async { errorHandler(error) } }
            }
        }
        guard coordinator.mounted else { return }
        let handlers = handlers, errorHandler = errorHandler
        session.viewListener = { name, data in
            for handler in handlers[name] ?? [] {
                do { try handler(data) }
                catch { errorHandler?(NSHError("Event '\(name)': \(error.localizedDescription)")) }
            }
        }
    }
    public static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if coordinator.mounted { coordinator.bound?.unmount() }
        coordinator.bound = nil
        coordinator.mounted = false
    }
}
