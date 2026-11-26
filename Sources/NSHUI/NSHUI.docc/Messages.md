# Exchange messages with SwiftUI

Model each event in Swift and declare its wire name in the NSH module.

## Define the contract

~~~swift
enum Metrics: NSHContract {
    struct Arguments: Encodable { let region: String }
    struct Selection: Codable, Sendable { let id: String }
    struct Empty: Encodable {}

    static let selected = NSHEvent<Metrics, Selection>("metric.selected")
    static let show = NSHCommand<Metrics, Selection>("metric.show")
    static let current = NSHRequest<Metrics, Empty, Selection>(
        "metric.current", reply: "metric.current.reply"
    )
}
~~~

In `nsh.json`, declare the names the module sends to its host in `capabilities.host`, including `metric.selected` and `metric.current.reply`. The module defines its command handlers with `host.on`.

## Receive an event or send a command

~~~swift
NSHView(session: overview)
    .on(Metrics.selected) { value in selectedID = value.id }
    .onNSHError { error in problem = error.localizedDescription }

// From a button action:
try detail.send(Metrics.show, .init(id: "orders"))
~~~

The callback runs on the main actor. A successful send means NSH accepted the command. For a query that needs an answer, await a correlated request:

~~~swift
let selection = try await detail.request(Metrics.current, .init(),
                                         timeout: .seconds(2))
~~~

The bundle receives an object containing `id` and `value`. Copy its request ID into the reply. Pending requests are scoped to one instance and end on reply, cancellation, timeout or teardown.

~~~typescript
host.on<{ id: string; value: object }>("metric.current", request => {
  host.post("metric.current.reply", {
    id: request.id,
    value: { id: selected() }
  });
});
~~~

A view model can consume the same event via `for try await value in try overview.events(Metrics.selected)`. Each subscription has an independent buffer. The default retains the newest 64 events. For high-frequency position updates, pass `bufferingPolicy: .bufferingNewest(1)`. A SwiftUI task can cancel its own subscription without interrupting other listeners.

## Extend the public view

An app or companion Swift package can expose domain-specific modifiers using just the public API:

~~~swift
extension NSHView where Contract == Metrics {
    func onMetricSelected(_ action: @escaping @MainActor (Metrics.Selection) -> Void) -> Self {
        on(Metrics.selected, perform: action)
    }
}
~~~

Runtime decoding verifies payloads received from the bundle. A handler declared for one contract cannot attach to a view of another contract.
