import AppKit
import Darwin

typealias NativeCallback = @convention(c) (UInt64, UnsafePointer<CChar>?, UnsafePointer<CChar>?) -> Void
private typealias StringPointer = UnsafePointer<CChar>

@MainActor
final class Native {
    private typealias Mount = @convention(c) (StringPointer, StringPointer, StringPointer, StringPointer, StringPointer, UInt64, NativeCallback) -> OpaquePointer?
    private typealias View = @convention(c) (OpaquePointer) -> UnsafeMutableRawPointer
    private typealias Send = @convention(c) (OpaquePointer, StringPointer, StringPointer) -> Bool
    private typealias Stop = @convention(c) (OpaquePointer) -> Void
    private let mountNative: Mount
    private let viewNative: View
    private let sendNative: Send
    private let stopNative: Stop
    private static var loaded: Native?

    private static var loadedPath: String?

    static func load(runtimeLibrary: URL?) throws -> Native {
        let defaultPath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/NSHUI/0.1/libnsh_swift_runtime.dylib").path
        let path = runtimeLibrary?.path ?? ProcessInfo.processInfo.environment["NSHUI_BRIDGE_PATH"] ?? defaultPath
        if let loaded {
            guard loadedPath == path else { throw NSHError("A different NSH runtime is already loaded in this process.") }
            return loaded
        }
        guard let library = dlopen(path, RTLD_NOW | RTLD_LOCAL) else {
            let detail = dlerror().map { String(cString: $0) } ?? path
            throw NSHError("Could not load the local NSH bridge. Run Scripts/install-bridge.sh. \(detail)")
        }
        do {
            let runtime = try Native(library)
            loadedPath = path
            loaded = runtime
            return runtime // AppKit classes registered by the runtime must stay loaded.
        } catch {
            dlclose(library)
            throw error
        }
    }

    private init(_ library: UnsafeMutableRawPointer) throws {
        func symbol<T>(_ name: String, _: T.Type) throws -> T {
            guard let ptr = dlsym(library, name) else { throw NSHError("Bridge is missing \(name). Rebuild the local bridge.") }
            return unsafeBitCast(ptr, to: T.self)
        }
        let abi = try symbol("nsh_swift_abi", (@convention(c) () -> UInt32).self)
        guard abi() == 1 else { throw NSHError("Unsupported NSHUI bridge version.") }
        mountNative = try symbol("nsh_mount", Mount.self)
        viewNative = try symbol("nsh_native_view", View.self)
        sendNative = try symbol("nsh_send", Send.self)
        stopNative = try symbol("nsh_unmount", Stop.self)
    }

    func mount<M>(_ bundle: NSHBundle<M>, arguments: String, id: UInt64) throws -> (OpaquePointer, NSView) {
        guard let instance = mountNative(bundle.source, bundle.capabilities, arguments, bundle.directory.path, bundle.id, id, { id, name, json in
            guard let name, let json else { return }
            let event = String(cString: name), data = Data(bytes: json, count: strlen(json))
            DispatchQueue.main.async { Native.listeners[id]?(event, data) }
        }) else { throw NSHError("NSH could not mount '\(bundle.id)'. Check its capabilities and arguments.") }
        return (instance, Unmanaged<NSView>.fromOpaque(viewNative(instance)).takeUnretainedValue())
    }

    static var listeners: [UInt64: (String, Data) -> Void] = [:]
    private static var next: UInt64 = 0
    static func nextID() -> UInt64 { next += 1; return next }
    func send(_ instance: OpaquePointer, _ command: String, _ json: String) throws {
        guard !command.contains("\0"), sendNative(instance, command, json) else { throw NSHError("NSH rejected command '\(command)'.") }
    }
    func stop(_ instance: OpaquePointer) { stopNative(instance) }
}
