# Changelog

## 1.0.5

- Marketplace review: a connection check that was still running when the connection or the mode changed can no longer fill the panel or the `trace` command with its result. Each check is stamped with a generation and the connection and mode it started under, and its answer is dropped unless all of them still hold; a check started while disconnected never reports traffic going through WARP. `trace` answers `unknown` when there is no current result.

## 1.0.4

- The DNS filter tiles say when the filter shown is only the one last set in Omawarp. warp-cli doesn't report the filter, so a change made elsewhere can't show here, and the panel no longer implies it can verify it.

## 1.0.3

- Right-to-left languages: the labels in the panel's rows are anchored, so they mirror instead of overlapping the values.
- The status is read every 30 seconds while the panel is closed (was 10), in line with Omarchy's own widgets. `refreshIntervalSec` still changes it.
- The `which warp-cli` probe has a time limit too.
- "warp-cli exited with …" and the account and organization line are translated as whole strings.

## 1.0.2

Found by testing against a real WARP client (2026.9.3927.0):

- The DNS filter tiles now show the filter you last picked in Omawarp. warp-cli can set the filter but never reports it, so Omawarp remembers your choice in its `dnsFilter` setting.
- The Endpoint line is hidden when warp-cli reports the placeholder `0.0.0.0` (as it does over MASQUE).

## 1.0.1

- The bar and panel only show the locked cloud and plain "Connected" when every connection goes through WARP. In DNS-only and proxy modes they say "DNS only" or "proxy only", with an open cloud.
- If warp-cli stops answering, or the WARP service stops, the state drops to "Status unknown" instead of showing the last known connection.
- Every warp-cli call has a time limit, so a stuck service can no longer leave the panel unable to connect or disconnect.
- The connection check is cleared when the connection or the mode changes, and it ignores `~/.curlrc` and proxy settings, so it reports this machine's own route.
- The `connect`, `disconnect` and `toggleWarp` commands no longer open a terminal (or a password prompt) when something is in the way; they print what it is.
- Demo data is marked "(demo)".
- Error lines drop control and invisible direction characters.

## 1.0.0

First release.

- Bar icon: a locked cloud while WARP is connected, a struck-out cloud while it's off, and the urgent color when the terms, the service or the registration is in the way. Left click opens the panel, right click connects or disconnects, middle click refreshes.
- Panel: the tunnel's data centre, latency, loss, protocol, traffic and endpoint; the account type; and tiles for the mode, the tunnel protocol and the DNS filter.
- Connection check against Cloudflare's trace endpoint, on request only.
- One-click fixes in a terminal: accept the terms, start `warp-svc`, register, or enroll in a Zero Trust team (`teamName` setting).
- Commands for scripts and key bindings: `toggle`, `connect`, `disconnect`, `toggleWarp`, `status`, `refresh`, `mode`, `protocol`, `families`, `verify`, `trace` and `demo`.
- English and Portuguese.
