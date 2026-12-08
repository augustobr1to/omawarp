# To do

## Confirm on a real machine

- [x] **DNS filter state**: confirmed on warp-cli 2026.9 that the filter is never reported (not in `settings list`, text or JSON); Omawarp now remembers the filter it last set. A filter set outside Omawarp still shows as unknown.
- [ ] **Organization name**: where `registration show` puts the Zero Trust organization.
- [ ] **Every fix**: the terms detection was confirmed on a real client (2026.9); the stopped-service, registration and enrollment fixes were checked with demo data only.
- [x] **Real client** (2026.9.3927.0, Free): status, registration, settings, tunnel stats, the connection check, connect, disconnect, mode and protocol changes all confirmed.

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
