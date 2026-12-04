import Foundation

/// A module's startup arguments and the namespace for its events and commands.
public protocol NSHContract: Sendable {
    associatedtype Arguments: Encodable
}

/// A bundle-to-host event and its decoded payload type.
public struct NSHEvent<Module: NSHContract, Payload: Decodable>: Sendable {
    public let name: String
    public init(_ name: String) { self.name = name }
}

/// A host-to-bundle message and its encoded payload type.
public struct NSHCommand<Module: NSHContract, Payload: Encodable>: Sendable {
    public let name: String
    public init(_ name: String) { self.name = name }
}

/// A validated local output folder produced by the NSH CLI.
/// Supply `runtimeLibrary` to use an app-bundled bridge for all sessions in the process.
public struct NSHBundle<Module: NSHContract> {
    let runtimeLibrary: URL?
    let directory: URL
    let source: String
    let capabilities: String
    let events: Set<String>
    public let id: String

    public init(resource: String, in bundle: Bundle, runtimeLibrary: URL? = nil) throws {
        guard let url = bundle.url(forResource: resource, withExtension: nil) else {
            throw NSHError("Missing NSH resource folder '\(resource)'.")
        }
        try self.init(directory: url, runtimeLibrary: runtimeLibrary)
    }

    public init(directory: URL, runtimeLibrary: URL? = nil) throws {
        self.runtimeLibrary = runtimeLibrary
        let app = try JSONDecoder().decode(AppInfo.self, from: Data(contentsOf: directory.appendingPathComponent("app.json")))
        guard !app.id.isEmpty else { throw NSHError("Missing NSH application ID.") }
        let data = try Data(contentsOf: directory.appendingPathComponent("capabilities.json"))
        let names = try JSONDecoder().decode(HostPermissions.self, from: data).host ?? []
        guard names.allSatisfy({ !$0.isEmpty && !$0.contains("\0") && $0 != "*" }) else {
            throw NSHError("Declare individual host event names in nsh.json.")
        }
        self.directory = directory
        self.id = app.id
        self.events = Set(names)
        self.capabilities = String(decoding: data, as: UTF8.self)
        self.source = try String(contentsOf: directory.appendingPathComponent("bundle.js"), encoding: .utf8)
        guard !source.isEmpty, !source.contains("\0") else { throw NSHError("Invalid bundle.js.") }
    }

    /// Creates an independent instance. The native view mounts when SwiftUI presents it.
    @MainActor
    public func makeSession(arguments: Module.Arguments) throws -> NSHSession<Module> {
        let data = try JSONEncoder().encode(arguments)
        guard try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) is [String: Any] else {
            throw NSHError("Startup arguments must encode a JSON object.")
        }
        return NSHSession(bundle: self, arguments: String(decoding: data, as: UTF8.self))
    }
}

private struct AppInfo: Decodable { let id: String }
private struct HostPermissions: Decodable { let host: [String]? }

public struct NSHError: LocalizedError, Sendable {
    public let message: String
    init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}
