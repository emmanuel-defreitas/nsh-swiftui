import AppKit
import XCTest
@testable import NSHUI

private enum Metrics: NSHContract {
    struct Arguments: Encodable {
        var mode = "detail", title = "Metrics", prompt = "Choose"
        var metrics: [String] = []
    }
    struct Selection: Codable, Sendable { let id: String }
    struct Empty: Encodable {}
    static let selected = NSHEvent<Metrics, Selection>("metric.selected")
    static let show = NSHCommand<Metrics, Selection>("metric.show")
    static let current = NSHRequest<Metrics, Empty, Selection>("metric.current", reply: "metric.current.reply")
}
private func dashboard() throws -> NSHBundle<Metrics> {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try NSHBundle(directory: root.appendingPathComponent("Examples/Dashboard/Sources/Dashboard/DashboardModule"))
}

final class SessionTests: XCTestCase {
    @MainActor func testScopeIsolationAndNonReplayedEvents() async throws {
        let module = try dashboard()
        let a = NSHScope(), b = NSHScope()
        let source = try a.pane("left", bundle: module, arguments: .init())
        let target = try a.pane("right", bundle: module, arguments: .init())
        let other = try b.pane("right", bundle: module, arguments: .init())
        XCTAssertThrowsError(try a.pane("left", bundle: module, arguments: .init()))
        XCTAssertThrowsError(try a.route(from: source, event: Metrics.selected, to: other, command: Metrics.show, transform: { $0 }, onError: { _ in }))
        var misses = 0
        let route = try a.route(from: source, event: Metrics.selected, to: target, command: Metrics.show,
                                transform: { $0 }, onError: { _ in misses += 1 })
        source.receive("metric.selected", Data(#"{"id":"orders"}"#.utf8))
        XCTAssertEqual(misses, 1)
        a.disconnect(route)
        source.receive("metric.selected", Data(#"{"id":"orders"}"#.utf8))
        XCTAssertEqual(misses, 1)
    }

    @MainActor func testIndependentStreamsAndUnmount() async throws {
        let session = try dashboard().makeSession(arguments: .init())
        XCTAssertThrowsError(try session.events(NSHEvent<Metrics, String>("absent")))
        var first = try session.events(Metrics.selected).makeAsyncIterator()
        var second = try session.events(Metrics.selected).makeAsyncIterator()
        session.receive("metric.selected", Data(#"{"id":"returns"}"#.utf8))
        let a = try await first.next(), b = try await second.next()
        XCTAssertEqual(a?.id, "returns"); XCTAssertEqual(b?.id, "returns")
        session.unmount()
        let end = try await first.next()
        XCTAssertNil(end)
    }

    @MainActor func testInstalledBridgeRequestAndStateReplay() async throws {
        guard ProcessInfo.processInfo.environment["NSHUI_TEST_NATIVE"] == "1" else {
            throw XCTSkip("Set NSHUI_TEST_NATIVE=1 after installing the development bridge.")
        }
        _ = NSApplication.shared
        let scope = NSHScope(), bundle = try dashboard()
        let source = try scope.pane("source", bundle: bundle, arguments: .init())
        let target = try scope.pane("target", bundle: bundle, arguments: .init())
        try scope.route(from: source, event: Metrics.selected, to: target, command: Metrics.show, delivery: .latest,
                        transform: { $0 }, onError: { XCTFail($0.localizedDescription) })
        source.receive("metric.selected", Data(#"{"id":"orders"}"#.utf8))
        for _ in 0..<2 {
            let view = try target.mount()
            let reply = try await target.request(Metrics.current, .init(), timeout: .seconds(3))
            XCTAssertEqual(reply.id, "orders")
            withExtendedLifetime(view) { target.unmount() }
        }
        _ = try target.mount()
        defer { target.unmount() }
        let silent = NSHRequest<Metrics, Metrics.Empty, Metrics.Selection>("metric.silent", reply: "metric.current.reply")
        do {
            _ = try await target.request(silent, .init(), timeout: .milliseconds(50))
            XCTFail("Expected a timeout")
        } catch { XCTAssertTrue(error.localizedDescription.contains("Timed out")) }
        let pending = Task { try await target.request(silent, .init()) }
        await Task.yield()
        pending.cancel()
        do { _ = try await pending.value; XCTFail("Expected cancellation") }
        catch { XCTAssertTrue(error is CancellationError) }
    }
}
