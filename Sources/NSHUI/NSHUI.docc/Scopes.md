# Connect panes in one window

Create a scope in the window model so independent windows can reuse the same pane addresses.

## Connect an overview and a detail pane

The dashboard loads one bundle twice with different arguments. The overview emits a metric selection. The detail pane receives a command. A SwiftUI handler can observe the same selection to update its toolbar.

~~~swift
let scope = NSHScope()
let overview = try scope.pane("overview", bundle: module, arguments: overviewArguments)
let detail = try scope.pane("detail", bundle: module, arguments: detailArguments)

let route = try scope.route(
    from: overview, event: Metrics.selected,
    to: detail, command: Metrics.show,
    transform: { $0 },
    onError: { error in report(error) }
)
~~~

Register routes once in the window model. `transform` maps the source event type to the destination command type. The bridge calls the route on the main actor without a SwiftUI body update. Duplicate pane names or connections across scopes throw. To stop forwarding, call `scope.disconnect(route)`. SwiftUI may instead handle an event in `.on` and decide which session should receive a command.

## Choose a delivery behavior

Use the default `.event` for one-time actions. A closed destination reports a delivery error and the click is discarded. For current state, pass `delivery: .latest` to the route. The scope keeps the latest transformed value and reapplies it when the destination mounts. Disconnecting the route removes its retained state.

For synchronized readers, exchange a verse identifier and relative offset. For dashboards, exchange the selected metric ID. If both panes originate changes, define a route in each direction and emit changes only for user input. Applying an incoming command should update the displayed state without emitting another user-input event.
