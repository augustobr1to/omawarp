# To do

## Confirm on a real machine

- [ ] **DNS filter state**: `warp-cli --json settings list` showed no families field in the output this was built from, so the tile only lights up if a `families`, `family_mode` or `dns_families` key exists. Find the real key, or read it with another command.
- [ ] **Organization name**: where `registration show` puts the Zero Trust organization.
- [ ] **Every fix**: the terms, the stopped service, registration and enrollment were checked with demo data only.

## Features

- [ ] **Split tunnel**: list, add and remove exclusions (`warp-cli tunnel ip`, `warp-cli tunnel host`).
- [ ] **Proxy port**: show and change the local proxy port in proxy mode.
- [ ] **Virtual networks**: pick a Zero Trust virtual network (`warp-cli vnet`).
- [ ] **Diagnostics**: run `warp-diag` in a terminal and show where the archive went.
- [ ] **Notifications**: optionally announce when WARP drops or reconnects on its own.
- [ ] **More languages**: only English and Portuguese ship; Omarchy runs in 50.

## Project

- [ ] **QML tests**: `tests/` covers `Model.js`, the translations and the manifest. Add offscreen tests for the panel and the keyboard handling.
- [ ] **Shared service**: with several monitors, each bar runs its own polling; share one.
