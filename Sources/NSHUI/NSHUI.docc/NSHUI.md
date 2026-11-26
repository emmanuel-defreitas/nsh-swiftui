# ``NSHUI``

Embed Native Shell views in macOS SwiftUI and exchange typed messages with each mounted module.

## Overview

Load a compiled module once with ``NSHBundle``. Give each pane a separate ``NSHSession``, then display it using ``NSHView``. A window can group its sessions in an ``NSHScope`` to forward events or restore the latest state when a pane reopens.

## Topics

### Guides

- <doc:Setup>
- <doc:Messages>
- <doc:Scopes>

### Hosting

- ``NSHContract``
- ``NSHBundle``
- ``NSHView``
- ``NSHSession``

### Communication

- ``NSHEvent``
- ``NSHCommand``
- ``NSHRequest``
- ``NSHScope``
- ``NSHRouteDelivery``
- ``NSHError``
