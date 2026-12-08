# Omawarp

[![CI](https://github.com/augustobr1to/omawarp/actions/workflows/ci.yml/badge.svg)](https://github.com/augustobr1to/omawarp/actions/workflows/ci.yml)

Cloudflare WARP in the [Omarchy](https://omarchy.org) bar.

<img src="preview.png" alt="The Omawarp panel: connected through a data centre, with latency, traffic, and tiles for mode, protocol and DNS filter" width="420">

The picture uses the built-in demo data, not a real connection.

- **Bar icon**: a cloud with a lock while WARP is connected, a struck-out cloud while it's off, and the urgent color when something is in the way (terms not accepted, service stopped, device not registered). Left click opens the panel, right click connects or disconnects, middle click refreshes.
- **Header**: the state and data centre, and three buttons: open the dashboard (1.1.1.1, or Zero Trust for a team device), check the connection, and connect or disconnect. The power button stays in the accent color while connected.
- **Tunnel**: the Cloudflare data centre, latency with a bar, packet loss, protocol, traffic both ways and the endpoint, from `warp-cli tunnel stats`.
- **Account**: Free, WARP+ or Zero Trust, with the organization, and the current mode.
- **Connection check**: asks `https://www.cloudflare.com/cdn-cgi/trace` whether your traffic arrives through WARP, and shows the public IP and country Cloudflare sees. It runs only when you ask.
- **Mode**: WARP, WARP with DNS over HTTPS, DNS only, or the local proxy, with `warp-cli mode`.
- **Protocol**: MASQUE or WireGuard, with `warp-cli tunnel protocol set`.
- **DNS filter**: off, malware, or malware and adult content, with `warp-cli dns families`. warp-cli never reports which filter is active, so the tiles show the one you last picked in Omawarp and say so. Hidden on Zero Trust devices, whose DNS policy comes from the organization.
- **Fixes**: when warp-cli refuses to work, a line says why, and a click opens a terminal that fixes it: accepting the terms, starting `warp-svc`, registering the device, or enrolling in your Zero Trust team.

## Keyboard

| Key | Action |
| --- | --- |
| `j` / `k`, arrows | move |
| `Enter` | activate the button or tile |
| `t` | connect or disconnect |
| `v` | check the connection with Cloudflare |
| `1`–`4` | pick a mode |
| `d` | open the dashboard |
| `r` | refresh |
| `Esc` | close |

## Install

```bash
omarchy plugin add https://github.com/augustobr1to/omawarp --enable
omarchy bar put augustobr1to.omawarp --section right
```

Requires the Cloudflare WARP client (`warp-cli` and the `warp-svc` service), for example `yay -S cloudflare-warp-bin` then `sudo systemctl enable --now warp-svc`. Register once with `warp-cli registration new`, or let the panel do it. The connection check needs `curl`.

## Remove

```bash
omarchy plugin remove augustobr1to.omawarp
```

This removes the widget only; WARP and its settings stay as they are.

## Settings

| Setting | Default | What it does |
| --- | --- | --- |
| `label` | `Off` | Optional text beside the bar icon while connected: `Colo` (the data centre), `Mode`, or `Title` (Omawarp). |
| `refreshIntervalSec` | `30` | How often the status is read while the panel is closed. |
| `teamName` | empty | Your Zero Trust team, as in `<team>.cloudflareaccess.com`. When set, an unregistered device offers to enroll in it. |
| `dnsFilter` | empty | The DNS filter Omawarp last set. warp-cli never reports the filter, so this is what the tiles show; it isn't meant to be edited by hand. |

While the panel is closed, only `warp-cli --json status` runs, a local call to `warp-svc`. While it's open, the status and the tunnel stats are read every 3 seconds.

## Commands

For scripts and Hyprland key bindings, through `omarchy-shell augustobr1to.omawarp <command>`:

| Command | What it does |
| --- | --- |
| `toggle`, `open`, `close` | show or hide the panel |
| `connect`, `disconnect`, `toggleWarp` | connect or disconnect WARP |
| `status` | print `connected`, `connecting`, `disconnected`, `unable`, or what's in the way (`tos`, `daemon`, `register`, `missing`) |
| `refresh` | read everything now |
| `mode <warp\|warp+doh\|doh\|proxy>` | change the mode |
| `protocol <MASQUE\|WireGuard>` | change the tunnel protocol |
| `families <off\|malware\|full>` | change the DNS filter |
| `verify`, `trace` | run the connection check, then print its result |
| `demo <connected\|off\|connecting\|teams\|proxy\|tos\|unregistered>` | show invented data instead of your client; `demo ""` goes back |

A key binding, in `~/.config/hypr/bindings.lua` (pick a key that's free on your setup; `omarchy menu keybindings --print` lists the ones in use):

```lua
o.bind("SUPER + ALT + W", "Toggle WARP", "omarchy-shell augustobr1to.omawarp toggleWarp")
```

What's planned is in [TODO.md](TODO.md), and what changed is in [CHANGELOG.md](CHANGELOG.md).

## Safety

- Every command runs as an argv list, never through a shell, and only with values from fixed lists (modes, protocols, filters). Nothing warp-cli prints ever reaches a command line.
- Omawarp never passes `--accept-tos`. Accepting Cloudflare's terms is yours to do, once, in the terminal the panel opens.
- The terminal fixes run fixed scripts. The one variable part, your team name, is checked against a strict pattern and passed as an argument, not pasted into the script.
- Everything warp-cli and the trace endpoint return is bounded, checked against known values, and shown as plain text. Device and account identifiers are dropped on read.
- The only network request Omawarp makes itself is the connection check, to a fixed HTTPS address with a 6 second timeout and a 4 KB limit, and only when you ask. It ignores `~/.curlrc` and proxy settings.
- Every warp-cli call has a time limit, runs in your home directory, and a read that fails twice in a row shows the state as unknown rather than the last one seen.
- "Connected" with the locked cloud means every connection goes through WARP; DNS-only and proxy modes say so. The `connect`, `disconnect` and `toggleWarp` commands never open a terminal.

`tests/` covers this, including markup-shaped input.

## Develop

```bash
node --test tests/*.test.js
omarchy plugin validate .
omarchy agent look plugin . --set demoState=connected   # or off, connecting, teams, proxy, tos, unregistered
```

To run your changes, push them and run `omarchy plugin update augustobr1to.omawarp`.

## License

MIT. Omawarp is not affiliated with Cloudflare, Inc. or with Omarchy. Cloudflare and WARP are trademarks of Cloudflare, Inc.
