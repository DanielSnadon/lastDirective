# LAN: one host, one guest

The host runs the actual match. The guest sees a simplified live tactical
board, not a second simulation. The same resources, towers, enemies, health,
waves and readiness exist exclusively on the host. A guest cannot send an
amount of money, enemy object, method name or arbitrary script.

Transport: Godot ENet, UDP port 26840 by default. The host can bind explicitly;
no router changes, matchmaking, Internet discovery, external server or account
are performed. Only connect to people you trust on the same LAN or a private
virtual LAN. The protocol is not encrypted or authenticated beyond matching
a transport connection, role, version and random session identifier.

## Wire contract (protocol 2)

All packets are bounded UTF-8 JSON dictionaries. ENet reliably orders them on
one channel. A guest connects, sends a hello, and receives a welcome with a
fresh random session ID. Every subsequent packet carries that ID. A new
connection has a new session and a new command sequence starting at 1.

- Guest -> host: canonical `{slot, action_key}` order with monotonically
  increasing sequence, or readiness boolean with the current plan epoch.
- Host -> guest: authoritative snapshot, plus acknowledgement for each order.
  A duplicate order repeats its acknowledgement without executing again.
- Either side: heartbeat and explicit goodbye.

Protocol 2 uses the single 16×9 virtual grid, lowercase ASCII addresses a1–p9.
The older named pads and 12×7-grid semantics are not accepted; mixed protocol
versions are rejected before sharing a match.

Client commands are limited to known virtual map addresses and in-game action
keys: select, build, upgrade, branch, repair, skill, and support. Actual
availability/resources/ownership are rechecked synchronously by the host game.
Invalid messages, different roles/sessions and skipped sequences cannot mutate
the shared match. New snapshots replace the old view rather than replaying
simulation. On disconnect, the guest view is cleared and actions disabled.

## Automated checks

```sh
godot --headless --path . --script res://tests/qa/coop_network.gd
godot --headless --path . --script res://tests/qa/coop_remote_panel.gd
```

These open two ENet peers on localhost only. They exercise handshake, canonical
orders/acknowledgements, duplicate/gap/malformed/oversized packets, role and
session boundaries, ready epochs, incompatible protocol, extra guest refusal,
disconnect/reconnect, and real mouse input on the guest display. No external
network is contacted.
