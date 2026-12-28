## Unreleased

- Update the ngrok crate to 0.19.2 and muxado to 0.5.5. A session now closes and reconnects when a heartbeat reply doesn't arrive within the heartbeat interval plus tolerance, or when the heartbeat stream fails. Before, a connection that stopped answering heartbeats without erroring, such as a half-open TCP connection, was never closed, and its listeners stopped receiving connections.
- A `SessionBuilder.handleHeartbeat` handler is now called once with `null` when a heartbeat reply doesn't arrive in time, as the session closes. Its type is now `(latency: number | null) => void`.
- Heartbeat tolerances under 1 second, including 0, are treated as 1 second when deciding a heartbeat was missed.
- `SessionBuilder.heartbeatInterval` and `SessionBuilder.heartbeatTolerance` now throw on a negative, fractional or non-finite number of seconds. Before, a negative value wrapped to about 136 years and was accepted, and a fraction was cut to whole seconds.
- Update aws-lc-rs to 1.20.0 and aws-lc-sys to 0.48.0, which rustls 0.23.46 and later need. aws-lc-sys now builds with its target-independent bindings, so no target needs bindgen.
- Drop the unused `rustls-pemfile` dependency.

## 1.8.1

- Publish to npm through npm trusted publishing from GitHub Actions instead of a long-lived npm token. `@ngrok/ngrok` and each platform package (`@ngrok/ngrok-<platform>`) now carry an npm provenance attestation that links the package to the commit and workflow run that built it. No code changes.

## 1.8.0

- Change how a session waits between reconnect attempts after it loses its connection, for every session: the wait starts at 50 ms and doubles up to 30 s, each wait scaled by a random factor in [0, 1). Before, the wait grew 50-fold per attempt with no cap and no random factor: about 2 minutes before the fourth attempt and 1 h 44 min before the fifth.
- Add `SessionBuilder.reconnectBackoff(initialMs, maxMs)`, which sets the first wait between reconnect attempts and the cap the doubling waits stop at, and `SessionBuilder.reconnectJitter(enabled)`, which turns off or on the random scaling of each wait. The defaults are 50 ms, 30 s and jitter on. `reconnectBackoff` refuses a value that is not a whole number of milliseconds, such as a fraction, NaN or Infinity, with an error naming the argument.
- Add `SessionBuilder.reconnectMaxAttempts(attempts)`, which stops a session reconnecting after that many failed attempts in one outage; every listener then stops forwarding, and its `forward()` and `join()` reject with the last attempt's error. `listenAndServe`, `ngrok.listen` and `net.Server.listen(listener)` log that error with `console.error` and leave the process running. It refuses anything but a whole number from 1 to 4294967295. By default a session never stops reconnecting on its own.

## 1.7.0 

- Add support for CEL filtering when listing resources.
- Add support for service users
- Add support for `vault_name` on Secrets
- Make `pooling_enabled` on Endpoints optional

## 1.6.1

- Update Next.js version to 14.2.35 to avoid being flagged for CVE-2025-55183 and CVE-2025-55184

## 1.6.0

- Updated the internal ngrok SDK
- Added support for internal endpoints
- Support manually specifying bindings

## 1.5.0

- Adds `poolingEnabled` to listener builders, allowing the endpoint to pool with
  other endpoints with the same host/port/binding

## 1.4.1

- Fix `traffic_policy` naming for `ngrok.forward`

## 1.4.0

- Rename `policy` to `traffic_policy`
- Fix quickstart example in README
- Add Microsoft Visual C++ Redistributable requirement for Windows to
  documentation

## 1.3.0:

- Add `rootCas` to session builder and `root_cas` to `ngrok.forward`. Setting
  this to `host` will use the host's trusted certificates to connect for the
  ngrok session.
- Add `session_ca_cert` and `server_addr` to `ngrok.forward`, which correspond
  to the same functions in the session builder.

## 1.2.0:

- Add `verifyUpstreamTls` to listener builders and `verify_upstream_tls` to
  `ngrok.forward`. Setting this to false will skip verification of the upstream
  application's TLS certificate.

## 1.1.1:

- Add `appProtocol(string)` to the labeled listener builder. Setting this to
  "http2" will enable HTTP/2 support to the backend application.

## 1.1.0:

- Add `appProtocol(string)` to http listener builder, and `app_protocol: string`
  as a `ngrok.forward()` argument. Setting this to "http2" will enable HTTP/2
  support to the backend application.

## 1.0.0:

- Add policy support to Listener builders and `ngrok.forward`

## 0.9.1:

- Move to `ngrok.forward` from `ngrok.connect`, keeping an alias.
- Rename to `ngrok-javascript`.
- Smaller number of files packaged.

## 0.9.0:

- `ngrok.connect` now returns the full `Listener` object.

## 0.8.0:

- Add `allowUserAgent` and `denyUserAgent` options to HTTP listeners.
- Add `clientId` and `clientSecret` options to OAuth.

## 0.7.1:

- Fix for windows pipe pathing.

## 0.7.0:

- Add `listen_and_forward` and `listen_and_serve` to listener builders.
- Update to latest version of underlying rust library, allowing TLS backends.

## 0.6.0:

- Flattened `listener.forwardPipe()` and `listener.forwardTcp()` into
  `listener.forward()`. Determination will be made based on `addr` input.
- Add `ngrok.listeners()` and `session.listeners()` to get a list of current
  non-closed listeners for the process or session, respectively.
- Add `errorCode` field to thrown errors, where possible.
- More heuristics for automatic unix socket file placement.
- Connect heuristic improved for strings parseable as numbers.

## 0.5.2:

- Cleanly return from a listener forward call after a `session.close()`.

## 0.5.1:

- `consoleLog` return signature.

## 0.5.0:

- Add `Session.clientInfo()`.
- Rename to `ngrok-nodejs`.

## 0.4.1:

- Clean shutdown when run from npm.
- Unblock Svelte postinstall script.

## 0.4.0:

- Move to a single listener type for simplicity.
- Documentation updates.

## 0.3.0:

- Added `ngrok.connect(Config)`, `ngrok.authtoken()`, and
  `ngrok.disconnect(url)`.
- Examples cleanup.

## 0.2.0:

- Now have examples for Express, Fastify, Hapi, Koa, Nest.js, Next.js, Remix,
  Svelte, and Vue.
- Add `prettier` auto code formatting.

## 0.1.1:

- Bump `ngrok-rust` to `0.11.3`.
- Migrate `ca_cert` to the upstream call in `ngrok-rust`.

## 0.1.0:

- Added `ca_cert`, `handle_heartbeat`, and `handle_disconnection` to Session.

## 0.0.12:

- Added Session.close().
- Cleanly shutdown when listen is called with a pre-configured listener.

## 0.0.11:

- Cleanly shutdown on all platforms when there are callbacks registered.

## 0.0.10:

- Child client versioning support.

## 0.0.9:

- Support for named pipes on Windows.

## 0.0.8:

- Support callbacks for logging, include console.log and Winston handlers.
- Can now pass listeners directly to net.Server.listen().
- Clean shutdown on SIGINT after ngrok.listen(server).
- Typedoc generation of documentation.

## 0.0.7:

- Improved memory management, removing need to keep NodeJS from garbage
  collecting certain objects.
- Support callbacks for remote operations (stop, restart, update).
- Typescript support for getSocket and listen.

## 0.0.6:

- Initial public release.
