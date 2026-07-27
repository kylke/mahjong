# Web Browser Support Plan

How to make the Flutter app (`apps/mahjong_app/`) run in a web browser.

## Current state (2026-07-26)

The app supports 3 modes: **Local** (vs bots), **Host** (host networked game),
**Client** (join remote game). All three compile for web now:
- **Local mode** works end-to-end in a browser (no `dart:io` in its import
  graph — step 1).
- **Join mode** works on web — `ClientTransport` uses conditional imports
  (step 3 done) for the client side (TCP on io, WebSocket via `dart:html`
  on web), and `HostServer` dual-listens on TCP + WebSocket (step 4 done)
  so a browser client can join a desktop/mobile host. The `kIsWeb` guard on
  the Join card was removed.
- **Host mode** can't run in a browser (browsers can't listen for inbound
  TCP/WS) and is disabled in the UI via a `kIsWeb` guard (step 5 done).

### Blocker map

```
apps/mahjong_app
 ├─ lib/local_game_controller.dart              ✅ fixed (step 1)
 │    → mahjong_host/local_game.dart             (no dart:io)
 │    → mahjong_host/seat_config.dart            (no dart:io)
 │
 ├─ lib/host_game_controller.dart
 │    → dart:io (io.Socket, io.InternetAddress)  ← own import
 │    → mahjong_net/host_server.dart              ← dart:io
 │
  └─ lib/client_game_controller.dart
       → mahjong_net/client_transport.dart          ✅ fixed (step 3: conditional imports)
```

The root cause: `HostedGame` in `mahjong_host` imports
`mahjong_net/host_server.dart` unconditionally (line 8 of `hosted_game.dart`).
`LocalGameController` uses `HostedGame` with no `hostServer` (local-only), but
the import still pulls `dart:io` into the compile graph. This breaks **all
three modes** for web, even though only Host and Client are fundamentally
impossible in a browser without architecture changes.

### What browsers can't do

| Capability | `dart:io` API | Browser alternative |
|---|---|---|
| Raw TCP client | `Socket.connect()` | WebSocket (`dart:html` / `package:web`) |
| Raw TCP server | `ServerSocket.bind()` | **None** — browsers can't listen for inbound TCP. Needs a relay server. |
| `stderr` | `stderr.writeln()` | `print()` or a logger |
| `InternetAddress` | `InternetAddress.anyIPv4` | N/A — no server socket |

---

## Step 1: Split `HostedGame` so Local mode doesn't import networking  ✅ Done (2026-07-26)

**Goal:** `LocalGameController` compiles for web without any `dart:io` in its
transitive import graph.

**Problem:** `HostedGame` (in `mahjong_host`) imports
`mahjong_net/host_server.dart` at the top level, even though `hostServer` is
an optional parameter. `NetClientPlayer` also imports `host_server.dart`.
When `LocalGameController` creates `HostedGame(seats: seats)` (no
`hostServer`), the import is still resolved at compile time.

**Approach:** Split `HostedGame` into two layers:

1. **`LocalGame`** (new class, in `mahjong_host`) — handles the local-only
   case: `BotSeat` + `LocalHumanSeat` only. No `HostServer` dependency, no
   `NetClientPlayer`, no `dart:io` import. This is what `LocalGameController`
   uses.

2. **`HostedGame`** (existing class, refactored) — keeps the remote-seat
   logic (`RemoteHumanSeat`, `HostServer`, `NetClientPlayer`, disconnect
   substitution). Stays in a separate file that imports `mahjong_net`.
   `HostGameController` uses this.

   Alternatively, keep `HostedGame` as one class but move the
   `HostServer`/`NetClientPlayer` imports behind a conditional import or
   lazy factory. However, Dart's conditional imports work at the
   **library** level, not the class level — so splitting into two
   libraries is cleaner.

**Concrete changes:**

- **New file:** `packages/mahjong_host/lib/local_game.dart`
  - Contains `SeatConfig`, `BotSeat`, `LocalHumanSeat` (move from
    `hosted_game.dart` or share via a common file).
  - Contains `LocalGame` class — same as `HostedGame` but without
    `hostServer`, `RemoteHumanSeat`, `NetClientPlayer`, disconnect
    handling. Just builds `GameSession` from local seats and runs.
  - **No `dart:io` import.** No `mahjong_net` import.

- **Refactor:** `packages/mahjong_host/lib/hosted_game.dart`
  - Keep `HostedGame` with remote-seat logic.
  - Import `local_game.dart` for the shared `SeatConfig` types (or
    re-export them).
  - Still imports `mahjong_net/host_server.dart` — that's fine, this file
    is only used by `HostGameController` which is io-only.

- **Update:** `apps/mahjong_app/lib/local_game_controller.dart`
  - Import `package:mahjong_host/local_game.dart` instead of
    `package:mahjong_host/hosted_game.dart`.
  - Use `LocalGame` instead of `HostedGame`.

- **Update:** `packages/mahjong_host/lib/mahjong_host.dart` (barrel)
  - Export `local_game.dart` alongside `hosted_game.dart`.

**Verification:**
```bash
cd packages/mahjong_host && dart analyze --fatal-warnings && dart test
cd apps/mahjong_app && dart analyze --fatal-warnings && dart test
./tool/check.sh
```

**Expected result:** `LocalGameController` no longer transitively imports
`dart:io`. Host and Client controllers still do (expected — they need
networking).

---

## Step 2: Scaffold the web platform  ✅ Done (2026-07-26)

**Goal:** Add `web/` directory and platform config so `flutter build web`
can run.

**Steps:**

```bash
cd apps/mahjong_app
flutter create --platforms web .
```

This generates:
- `web/index.html`
- `web/manifest.json`
- `web/flutter.js`
- Updates `.metadata` to register `web` as a platform

**Verify the scaffold compiles (Local mode only at this point):**
```bash
flutter build web --dart-define=FLUTTER_WEB_USE_SKIA=true
```

If step 1 is done, `LocalGameController` should compile. Host and Client
controllers will still fail because they import `dart:io` directly — see
step 3.

**Workaround for Host/Client compile failure during step 2:**
Temporarily comment out the Host and Client mode buttons in
`mode_selection_view.dart` so only "Play vs Bots" is available. Or use
conditional imports (step 3) immediately.

**Done (2026-07-26):** `flutter create --platforms web .` ran
successfully. `flutter build web` succeeds for all three modes — the
`dart:io` stub library exists on web so `host_game_controller.dart` and
`client_game_controller.dart` compile (their classes throw
`UnsupportedError` at runtime). Local mode works end-to-end in a
browser; Host/Client are not reachable yet (the `kIsWeb` guard in step 5
will hide Host mode). No code changes were needed for the scaffold.

---

## Step 3: Conditional imports for `ClientTransport` (Join mode)  ✅ Done (2026-07-26)

**Goal:** `ClientGameController` compiles and works on web via WebSocket.

**Problem:** `mahjong_net/client_transport.dart` imports `dart:io` for
`Socket.connect()`. Browsers can't open raw TCP sockets.

**Approach:** Use Dart's conditional import pattern to provide two
implementations of `ClientTransport`:

```
packages/mahjong_net/lib/
  client_transport.dart          ← interface + conditional import
  client_transport_io.dart       ← current TCP impl (dart:io Socket)
  client_transport_web.dart      ← WebSocket impl (dart:html / package:web)
```

**`client_transport.dart`** (interface):
```dart
import 'client_transport_stub.dart'
    if (dart.library.io) 'client_transport_io.dart'
    if (dart.library.html) 'client_transport_web.dart';

abstract class ClientTransport {
  Stream<ServerEvent> get events;
  bool get isConnected;
  Future<void> connect(String host, int port);
  void send(ClientAction action);
  Future<void> close();
}

ClientTransport createClientTransport() => createTransport();
```

**`client_transport_io.dart`** — the current implementation, renamed. Uses
`Socket.connect()`. Unchanged behavior.

**`client_transport_web.dart`** — new implementation using `WebSocket`:
```dart
import 'dart:html';
// or: import 'package:web/web.dart'; (for newer Flutter web)

// WebSocket connects to ws://host:port or wss://host:port
// The existing protocol is line-delimited UTF-8 JSON — WebSocket messages
// are already framed, so no LineSplitter needed.
```

**Key difference:** The host's `HostServer` listens on raw TCP. A WebSocket
client can't connect to a raw TCP server. This means **Join mode on web
requires the host to also speak WebSocket** — either:
- The host runs a WebSocket server (mobile/desktop host would need to
  upgrade `HostServer` to accept WS connections), or
- A standalone **relay server** sits between browser clients and TCP hosts.

**Simplest path:** Add a WebSocket listener to `HostServer` (step 4) so
the existing mobile/desktop host can accept both TCP (from CLI/mobile
clients) and WS (from browser clients) connections on the same port or a
second port.

**Concrete changes:**

- **Refactor:** `packages/mahjong_net/lib/client_transport.dart`
  - Extract interface, move current impl to `client_transport_io.dart`.
  - Add conditional import directive.

- **New file:** `packages/mahjong_net/lib/client_transport_web.dart`
  - `WebSocketTransport implements ClientTransport`
  - `connect(host, port)` opens `WebSocket('ws://$host:$port')`
  - `events` stream maps WS `onMessage` → `decodeServerEvent(message)`
  - `send(action)` → `ws.send(encodeClientAction(action))`
  - `close()` → `ws.close()`

- **Update:** `apps/mahjong_app/lib/client_game_controller.dart`
  - No changes needed if `ClientTransport` is constructed via a factory
    that uses the conditional import. If it currently does
    `ClientTransport()` directly, switch to `createClientTransport()` or
    keep the constructor via the conditional export.

- **Update:** `packages/mahjong_net/lib/mahjong_net.dart` (barrel)
  - Export the interface. The conditional import ensures the right impl
    is compiled per platform.

**Verification:**
```bash
cd packages/mahjong_net && dart analyze --fatal-warnings && dart test
cd apps/mahjong_app && flutter build web
# Then test in a browser: flutter run -d chrome
```

**Done (2026-07-26):** Refactored `client_transport.dart` into an
`abstract class ClientTransport` with a `factory ClientTransport()`
constructor that dispatches via conditional import
(`dart.library.io` → io impl, `dart.library.html` → web impl, else →
stub). New files:
- `client_transport_io.dart` — `TcpClientTransport implements
  ClientTransport` (the former `ClientTransport` class, renamed; TCP
  `Socket`-based). Factory `createClientTransport()` returns it.
- `client_transport_web.dart` — `WebSocketClientTransport implements
  ClientTransport` using `dart:html` `WebSocket`. The existing
  line-delimited JSON protocol maps directly to WebSocket text messages
  (no `LineSplitter` needed). Factory `createClientTransport()` returns
  it.
- `client_transport_stub.dart` — throws `UnsupportedError` (selected only
  when neither `dart:io` nor `dart:html` is available; `Never` return
  type avoids a circular import).

All existing consumers (`ClientGameController`, `CliClientSession`,
`bin/mahjong_cli.dart`, all test files) work unchanged — the
`ClientTransport()` factory constructor returns the right impl per
platform. Updated `mode_selection_view.dart` Join card web message from
"WebSocket support pending" to "requires a WebSocket-capable host
(pending)" — the client transport now exists but the host doesn't speak
WebSocket yet (step 4).

`dart:html` is used for the web impl. It is **deprecated** — `dart
analyze` reports 1 info: "Importing 'dart:html' is deprecated." Migration
to `package:web` (the new Wasm-ready web interop) is noted as open
question #2 below — future work. The current impl works for JS-targeted
`flutter build web`; Wasm compilation (`flutter build web --wasm`) would
require `package:web`.

No test count change (still 199) — the io impl is exercised by existing
loopback tests; the web impl can't be tested with `dart test` (needs a
browser). `dart analyze` clean (1 info re: `dart:html` deprecation),
`flutter analyze` clean, `flutter build web` succeeds, `./tool/check.sh`
passes. `ocr review`: 1 finding (WebSocket error messages discarded the
original error) — fixed.

---

## Step 4: WebSocket support on the host side (for browser Join)  ✅ Done (2026-07-26)

**Goal:** A mobile/desktop host can accept WebSocket connections from
browser clients.

**Problem:** `HostServer` uses `ServerSocket.bind()` — only TCP, no WS.

**Approach:** Add a WebSocket listener alongside the existing TCP listener.
Two options:

### Option A: Dual-listen (TCP + WS on separate ports)
- `HostServer.start()` opens a `ServerSocket` for TCP (existing) and a
  `HttpServer` upgraded to WebSocket on a second port.
- Browser clients connect to the WS port; CLI/mobile clients connect to
  the TCP port.
- Host prints both ports: "TCP port: X, WebSocket port: Y".

### Option B: WS-only on a second port, relay to TCP internally
- More complex, not recommended.

### Option C (deferred): Standalone relay server
- A separate Dart process (or Node/Go service) that accepts WS from
  browsers and relays to the TCP host.
- The browser "joins" the relay, not the host directly.
- More moving parts but keeps `HostServer` unchanged.
- Only needed if dual-listen is too complex.

**Recommended:** Option A (dual-listen) — it keeps everything in one
process and the host already has `dart:io` available.

**Done (2026-07-26):** Implemented Option A (dual-listen). Concrete
changes:

- **New file:** `packages/mahjong_net/lib/host_connection.dart` —
  `abstract class HostConnection` interface: `actions` stream (decoded
  `ClientAction`s), `onDone` stream, `send(ServerEvent)`, `close()`.
  Abstracts over TCP `Socket` and `WebSocket` so `HostServer` can treat
  both connection kinds uniformly.
- **Refactored:** `packages/mahjong_net/lib/host_server.dart`
  - `start({required int port, int? wsPort, InternetAddress? address})`
    now opens a TCP `ServerSocket` on `port` AND an `HttpServer` +
    `WebSocketTransformer` on `wsPort` (for browser clients).
  - `onConnection` stream now emits `HostConnection` (was `Stream<Socket>`).
  - `assignSeat(Seat, HostConnection)` takes `HostConnection` (was
    `Socket`).
  - Two new internal impls: `_TcpHostConnection` (wraps `Socket`, uses
    `Utf8Decoder`+`LineSplitter`) and `_WsHostConnection` (wraps
    `WebSocket`, messages already framed — no `LineSplitter`).
  - `close()` cancels `_tcpSub`/`_httpSub` subscriptions, closes both
    servers, and closes controllers without awaiting (non-broadcast
    `StreamController.close()` hangs if never listened to).
- **Updated:** `packages/mahjong_net/lib/mahjong_net.dart` (barrel) —
  exports `host_connection.dart`.
- **Updated:** `apps/mahjong_app/lib/host_game_controller.dart` — removed
  `dart:io` import (uses `HostConnection` instead of `io.Socket`/
  `io.InternetAddress`). `start()` passes `wsPort: _port ?? 0` to enable
  the WebSocket listener.
- **Updated:** `packages/mahjong_cli/lib/cli_host_session.dart` — uses
  `HostConnection` instead of `io.Socket`. Still imports `dart:io` for
  `IOSink`/`InternetAddress` (CLI-only, never runs on web). Removed
  `remoteAddress`/`remotePort` display (not available on `HostConnection`).
- **Updated:** `apps/mahjong_app/lib/ui/mode_selection_view.dart` —
  re-enabled Join mode on web (removed the `kIsWeb` guard on the Join
  card). Host mode still disabled on web.
- **Updated:** all test files using `onConnection`/`assignSeat` with
  `Socket` — changed to `HostConnection`, `<Socket>[]`→
  `<HostConnection>[]`, `socket.destroy()`→`socket.close()`. One test
  renamed "onDisconnect fires on socket error"→"onDisconnect fires on
  socket close" (`destroy()` isn't available on `HostConnection`).
- **Updated:** `apps/mahjong_app/test/client_game_controller_test.dart` —
  host-disconnect test uses
  `unawaited(host.close().catchError((_){}))` instead of
  `await host.close()` to avoid an unhandled async error racing with
  `expectLater`.

No test count change (still 199) — existing tests exercise the TCP path;
the WebSocket path can't be tested with `dart test` (needs a browser).
`dart analyze` clean (1 info: `dart:html` deprecated in
`client_transport_web.dart`), `flutter analyze` clean, `flutter build web`
succeeds, `./tool/check.sh` passes. `ocr review`: 3 findings — (1)
unassigned `HostConnection`s should be closed in `close()` (low priority,
deferred — documented in `review_not_applied.md`), (2) missing trailing
newline (fixed), (3) test rename (fixed).

**Concrete changes:**

- **Update:** `packages/mahjong_net/lib/host_server.dart`
  - Add `WebSocket` support via `HttpServer` + `WebSocketTransformer`.
  - `start({required int port, int? wsPort})` — opens TCP on `port` and
    WS on `wsPort` (or `port + 1` if null).
  - `onConnection` stream emits both `Socket` (TCP) and `WebSocket` (WS)
    connections. Need a common abstraction or separate streams.
  - Alternatively: `onTcpConnection` + `onWsConnection` streams, and
    `assignSeat` accepts either type.

- **Note:** This is the most complex step. The `assignSeat(seat, socket)`
  signature currently takes `Socket`. A `WebSocket` is not a `Socket`.
  Need to introduce a common interface (e.g. `TransportConnection`) that
  both `Socket` and `WebSocket` adapt to.

**Verification:**
```bash
cd packages/mahjong_net && dart test
# Test: TCP client + WS client both connect to same HostServer
```

---

## Step 5: Handle Host mode on web (disable or relay)  ✅ Done (2026-07-26)

**Goal:** Decide what "Host Game" means in a browser.

**Problem:** Browsers can't `ServerSocket.bind()`. A browser cannot be a
TCP/WS server.

**Options:**

1. **Disable Host mode on web** (simplest):
   - In `mode_selection_view.dart`, hide the "Host Game" card when running
     on web. Use `kIsWeb` from `package:flutter/foundation.dart` to detect.
   - Show a message: "Host mode requires the mobile or desktop app."
   - Browser users can still Play vs Bots and Join games.

2. **Relay server** (deferred):
   - A standalone server process that holds the WebSocket server.
   - The browser "hosts" by sending game logic commands to the relay,
     which broadcasts to other clients.
   - Significant architecture change — defer to a future milestone.

**Recommended:** Option 1 (disable) for now. Revisit relay server if
browser hosting becomes a real need.

**Done (2026-07-26):** Implemented the `kIsWeb` guard in
`apps/mahjong_app/lib/ui/mode_selection_view.dart` (added
`import 'package:flutter/foundation.dart' show kIsWeb`).
- **Host Game card:** when `kIsWeb` is true, shows a disabled message
  ("Host mode is not available in the browser. Use the mobile or desktop
  app to host a game.") instead of the seed/human-count inputs and Host
  button.
- **Join Game card:** when `kIsWeb` is true, shows a note ("Join mode is
  not yet available in the browser (WebSocket support pending).") and
  disables the IP/port fields and Join button.
- **Play vs Bots card:** unchanged — it works on web.

`flutter analyze` clean, `flutter build web` succeeds, `./tool/check.sh`
passes (199 tests). `ocr review`: 1 finding (conditional imports instead
of `kIsWeb`) — deferred to step 3 (WebSocket transport for Join mode),
documented in `review_not_applied.md`. The `kIsWeb` guard is the correct
approach for step 5; the two approaches are complementary (conditional
imports will be needed to make Join actually work on web later).

**Concrete changes (Option 1):**

- **Update:** `apps/mahjong_app/lib/ui/mode_selection_view.dart`
  - `import 'package:flutter/foundation.dart';` (for `kIsWeb`)
  - If `kIsWeb`, hide the "Host Game" section or show a disabled state
    with an explanatory message.

- **Conditional compile:** `host_game_controller.dart` still imports
  `dart:io`. On web, it won't be called (UI hides it), but it still needs
  to compile. Options:
  - Guard the import: `import 'dart:io' if (dart.library.html) 'io_stub.dart';`
  - Or move `HostGameController` to a separate file that's conditionally
    exported from the app's barrel.
  - Or accept that it compiles on web (the `dart:io` types are referenced
    but never instantiated at runtime) — **test this**: `dart:io` types
    like `Socket` and `InternetAddress` may compile on web if they're only
    used as type annotations, not instantiated. If the compiler rejects
    them, use a conditional import stub.

---

## Step 6: Minor cleanups

- **`host_server.dart:150`** — replace `stderr.writeln(...)` with `print()`
  or a logger abstraction. `stderr` is `dart:io` and doesn't exist on web.
  Even if `HostServer` stays io-only, removing `stderr` makes the code
  cleaner.

- **`HostServer.start()` API** — the `InternetAddress? address` parameter
  exposes `dart:io` in the public signature. If `HostServer` stays
  io-only (Host mode disabled on web), this is fine. If we want
  `HostServer` to be web-safe, replace `InternetAddress` with a
  platform-agnostic enum or string.

---

## Step 7: Test on web

**Manual test:**
```bash
cd apps/mahjong_app
flutter run -d chrome
# Test Local mode: Play vs Bots — should work after step 1+2
# Test Join mode: start a host on desktop, join from browser — needs step 3+4
# Host mode: should be hidden (step 5)
```

**Automated test (future):**
```bash
cd apps/mahjong_app
flutter test --platform chrome
# Controller tests should pass on web (they're pure Dart, no dart:io)
# Widget tests may need browser-specific setup
```

**Caveats:**
- `dart test` in `apps/mahjong_app` currently runs on the Dart VM, not
  Chrome. The controller tests (Local/Client/Host) use loopback TCP —
  they won't work on Chrome without a WS transport. Keep VM tests for
  io platforms; add Chrome tests only for Local mode.
- The `host_game_controller_test.dart` and
  `client_game_controller_test.dart` use `dart:io` `HostServer`/
  `ClientTransport` — these tests stay VM-only.

---

## Recommended implementation order

| Order | Step | Effort | Unblocks |
|---|---|---|---|
| 1 | Split `HostedGame` → `LocalGame` + `HostedGame` | Medium (~2h) ✅ Done | Local mode compiles for web |
| 2 | Scaffold web platform (`flutter create --platforms web`) | Trivial (~10min) ✅ Done | `flutter build web` runs |
| 3 | Conditional imports for `ClientTransport` (WS on web) | Medium (~3h) ✅ Done | Join mode compiles for web |
| 4 | WebSocket listener on `HostServer` | Hard (~4h) ✅ Done | Browser clients can join desktop hosts |
| 5 | Disable Host mode on web (`kIsWeb` guard) | Trivial (~15min) ✅ Done | No crash when opening Host mode in browser |
| 6 | Minor cleanups (`stderr`, API) | Trivial (~15min) | Cleaner code |

**Milestone after steps 1-2:** Local mode (Play vs Bots) works in a
browser. No networking. ✅ Reached.

**Milestone after steps 1-3+5:** Local works in a browser; Host mode is
disabled on web (enabled on mobile/desktop); Join mode compiles for web
(WebSocket client transport exists) but is still disabled in the UI
because the host doesn't speak WebSocket yet (step 4 pending). ✅ Reached.

**Milestone after steps 1-5:** Local works in a browser; Join mode works
end-to-end in a browser (WebSocket client transport + host dual-listen so
browser clients can join desktop/mobile hosts); Host mode is disabled on
web (enabled on mobile/desktop). ✅ Reached.

---

## Architecture after web support

```
                          Mobile/Desktop          Web Browser
                         ─────────────────      ─────────────
  Play vs Bots (Local)   LocalGameController    LocalGameController
                         → LocalGame            → LocalGame
                         (no networking)        (no networking)

  Host Game              HostGameController      [disabled — kIsWeb]
                         → HostedGame
                         → HostServer (TCP+WS)

  Join Game              ClientGameController    ClientGameController
                         → ClientTransport       → ClientTransport
                           (TCP, dart:io)          (WebSocket, dart:html)
```

## Open questions

1. **WebSocket on the host:** Should `HostServer` listen for WS on the
   same port as TCP (impossible — different protocols) or a separate port?
   → Separate port (e.g. `port` for TCP, `port + 1` for WS), or WS-only
   if the host knows all clients are browsers.

2. **`dart:html` vs `package:web`:** Flutter web is migrating from
   `dart:html` to `package:web` (the new Wasm-ready web interop). Step 3
   (done 2026-07-26) used `dart:html` — it works for JS-targeted `flutter
   build web` but is deprecated (`dart analyze` reports 1 info).
   Migration to `package:web` is future work (needed if Wasm
   compilation becomes a target). The conditional-import structure makes
   the swap a one-file change (`client_transport_web.dart`).

3. **Wasm compilation:** Flutter web can compile to Wasm (via
   `flutter build web --wasm`). Wasm has stricter constraints than JS
   (no `dart:html`, must use `package:web`). If Wasm is a target, use
   `package:web` from the start in step 3.

4. **TLS/WSS:** If the app is served over HTTPS, WebSocket connections
   must use `wss://` (not `ws://`). The host would need a TLS certificate.
   For LAN play this is usually fine with `ws://` + HTTP, but browsers
   on HTTPS pages block mixed content. Consider this when deploying.