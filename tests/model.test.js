// Run with: node --test tests/*.test.js
// Loads Model.js the way QML would, minus the `.pragma library` line. The
// payloads are the shapes warp-cli 2026.7 prints with --json.
const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")
const vm = require("node:vm")

const source = fs.readFileSync(path.join(__dirname, "..", "Model.js"), "utf8").replace(/^\.pragma library\s*/, "")
const sandbox = { module: { exports: {} } }
vm.runInNewContext(source, sandbox)
const M = sandbox.module.exports
const plain = (v) => JSON.parse(JSON.stringify(v))

test("status: string and object reasons", () => {
  assert.deepEqual(plain(M.parseStatus('{  "status": "Connected",  "reason": "NetworkHealthy"}')),
    { ok: true, state: "connected", reason: "NetworkHealthy", reasonText: "Network healthy" })
  const c = M.parseStatus('{"status":"Connecting","reason":{"EstablishingConnection":"162.159.198.2:443"}}')
  assert.equal(c.state, "connecting")
  assert.equal(c.reasonText, "Establishing connection")
  assert.equal(M.parseStatus('{"status":"Disconnected","reason":{"SettingsChanged":{"current":{},"previous":{}}}}').reason, "SettingsChanged")
  assert.equal(M.parseStatus('{"status":"Unable","reason":"RegistrationMissing"}').state, "unable")
  assert.equal(M.parseStatus('{"status":"Sideways"}').state, "unknown")
  assert.equal(M.parseStatus("nope").ok, false)
  assert.equal(M.parseStatus("[1]").ok, false)
})

test("problems are recognized from warp-cli's own messages", () => {
  assert.equal(M.problem("Please accept the WARP Terms of Service by running …"), "tos")
  assert.equal(M.problem("Unable to connect to the CloudflareWARP daemon: No such file"), "daemon")
  assert.equal(M.problem("IPC client reached EOF, daemon connection lost"), "daemon")
  assert.equal(M.problem("Error: Registration Missing"), "register")
  assert.equal(M.problem("Success"), "")
})

test("registration keeps the account kind and drops identifiers", () => {
  const r = M.parseRegistration(JSON.stringify({
    id: "00000000-0000-0000-0000-000000000000", device_id: "x", public_key: "k", managed: false,
    account: { type: "free", id: "secret", license: "secret" }
  }))
  assert.deepEqual(plain(r), { ok: true, registered: true, account: "free", managed: false, organization: "" })
  assert.equal(M.parseRegistration('{"id":"x","account":{"type":"unlimited"}}').account, "plus")
  assert.equal(M.parseRegistration('{"id":"x","managed":true,"account":{"type":"team","organization":"acme"}}').organization, "acme")
  assert.equal(M.parseRegistration('{"id":"x","account":{"organization":"<img src=x>"}}').organization, "")
  assert.equal(M.parseRegistration("{}").registered, false)
})

test("settings: mode, protocol, lock and the filter when present", () => {
  const s = M.parseSettings(JSON.stringify({ settings: {
    always_on: true, switch_locked: false, operation_mode: "warp", warp_tunnel_protocol: "masque"
  } }))
  assert.equal(s.ok, true)
  assert.equal(s.mode, "warp")
  assert.equal(s.protocol, "MASQUE")
  assert.equal(s.families, "")
  assert.equal(M.parseSettings('{"settings":{"operation_mode":"WarpWithDnsOverHttps","warp_tunnel_protocol":"wireguard","switch_locked":true,"families":"full"}}').mode, "warp+doh")
  assert.equal(M.parseSettings('{"settings":{"families":"full"}}').families, "full")
  assert.equal(M.parseSettings('{"settings":{"switch_locked":true}}').switchLocked, true)
  assert.equal(M.parseSettings('{"nope":1}').ok, false)
})

test("modes normalize from every spelling seen", () => {
  for (const [raw, want] of [["Warp", "warp"], ["warp+doh", "warp+doh"], ["DnsOverHttps", "doh"], ["TunnelOnly", "tunnel_only"],
    ["tunnel_only", "tunnel_only"], ["WarpProxy on port 40000", "proxy"], ["proxy", "proxy"], ["warp+dot", "warp+dot"], ["", ""], ["rm -rf", ""]]) {
    assert.equal(M.normalizeMode(raw), want, raw)
  }
})

test("tunnel stats while up, nothing while down", () => {
  const s = M.parseStats(JSON.stringify({
    v4_endpoint: "162.159.198.2", v6_endpoint: "::", bytes_sent: 876162833, bytes_received: 1261869238,
    estimated_latency_ms: 56, estimated_loss: 0.0002215079, protocol: "MASQUE (HTTPS via UDP)",
    secs_since_last_handshake: 22289, edge: { colo: "del", metal: "678f17" }
  }))
  assert.equal(s.ok, true)
  assert.equal(s.colo, "DEL")
  assert.equal(s.latencyMs, 56)
  assert.equal(s.endpoint, "162.159.198.2")
  assert.equal(s.protocol, "MASQUE (HTTPS via UDP)")
  assert.equal(M.parseStats('{"code":"WarpNotConnected","error":"WARP is not connected."}').ok, false)
  assert.equal(M.parseStats('{"edge":{"colo":"<b>x</b>"}}').colo, "")
})

test("trace parses only known keys and values", () => {
  const t = M.parseTrace("fl=1\nh=www.cloudflare.com\nip=198.51.100.23\ncolo=GRU\nloc=BR\nwarp=on\ngateway=off\n")
  assert.deepEqual(plain(t), { ok: true, warp: "on", colo: "GRU", ip: "198.51.100.23", loc: "BR", gateway: "off" })
  assert.equal(M.parseTrace("warp=<img src=x>").ok, false)
  assert.equal(M.parseTrace("").ok, false)
  const cmd = [...M.traceCommand()]
  assert.equal(cmd[0], "curl")
  assert.ok(cmd.includes("--max-time"))
  assert.equal(cmd[cmd.length - 1], "https://www.cloudflare.com/cdn-cgi/trace")
})

test("commands are argv lists of fixed values", () => {
  assert.deepEqual([...M.statusCommand()], ["warp-cli", "--json", "status"])
  assert.deepEqual([...M.powerCommand(true)], ["warp-cli", "connect"])
  assert.deepEqual([...M.powerCommand(false)], ["warp-cli", "disconnect"])
  assert.deepEqual([...M.modeCommand("warp+doh")], ["warp-cli", "mode", "warp+doh"])
  assert.deepEqual([...M.modeCommand("warp; rm -rf ~")], [])
  assert.deepEqual([...M.protocolCommand("WireGuard")], ["warp-cli", "tunnel", "protocol", "set", "WireGuard"])
  assert.deepEqual([...M.protocolCommand("wireguard")], [])
  assert.deepEqual([...M.familiesCommand("malware")], ["warp-cli", "dns", "families", "malware"])
  assert.deepEqual([...M.familiesCommand("$(id)")], [])
  for (const c of [M.statusCommand(), M.statsCommand(), M.settingsCommand(), M.registrationCommand()]) {
    assert.ok(!c.includes("--accept-tos"))
  }
})

test("fixes run fixed scripts, with the team name passed as an argument", () => {
  const tos = [...M.setupCommand("tos")]
  assert.equal(tos[0], "omarchy-launch-tui")
  assert.match(tos[4], /^warp-cli registration show; /)
  assert.deepEqual([...M.setupCommand("nothing")], [])
  const enroll = [...M.setupCommand("enroll", "Acme-Corp")]
  assert.equal(enroll[enroll.length - 1], "acme-corp")
  assert.ok(!enroll[4].includes("acme"))
  for (const bad of ["a b", "x;id", "$(id)", "-oops", ""]) assert.deepEqual([...M.setupCommand("enroll", bad)], [], bad)
})

test("bytes", () => {
  assert.equal(M.formatBytes(900).unit, "B")
  const g = M.formatBytes(1261869238)
  assert.equal(g.unit, "GB")
  assert.equal(g.decimals, 1)
})

test("demo data covers each state with documentation addresses", () => {
  const on = M.demo("connected")
  assert.equal(M.parseStatus(on.status).state, "connected")
  assert.equal(M.parseStats(on.stats).colo, "GRU")
  assert.equal(M.parseRegistration(on.registration).account, "free")
  assert.equal(M.parseTrace(on.trace).warp, "on")
  assert.equal(M.parseStatus(M.demo("off").status).state, "disconnected")
  assert.equal(M.parseStatus(M.demo("connecting").status).state, "connecting")
  assert.equal(M.demo("tos").problem, "tos")
  assert.equal(M.demo("unregistered").problem, "register")
  assert.equal(M.parseRegistration(M.demo("teams").registration).account, "team")
  assert.match(M.parseStats(on.stats).endpoint, /^192\.0\.2\./)
})

test("display text drops control, direction and zero-width characters", () => {
  assert.equal(M.clean("a‮b​c\u0007d⁦e"), "abcde")
  assert.equal(M.firstLine("\n\n  Error: boom‮\nsecond"), "Error: boom")
  assert.equal(M.firstLine(""), "")
  assert.equal(M.parseStatus('{"status":"Connecting","reason":"Est‮ablishing"}').reason, "Establishing")
})

test("a failed or killed status read never leaves a dead tunnel showing as connected", () => {
  const up = M.parseStatus('{"status":"Connected","reason":"NetworkHealthy"}')
  // One hiccup keeps what was shown.
  const once = M.afterStatusRead(up, 1, "", "garbage", false, 0)
  assert.equal(once.status, up)
  assert.equal(once.failures, 1)
  // The second in a row drops to unknown.
  const twice = M.afterStatusRead(up, 1, "", "garbage", false, once.failures)
  assert.equal(twice.status.state, "unknown")
  // A killed read counts as a failure even if it printed something.
  assert.equal(M.afterStatusRead(up, 0, '{"status":"Connected"}', "", true, 1).status.state, "unknown")
  // A stopped service drops it at once.
  const down = M.afterStatusRead(up, 1, "", "Unable to connect to the CloudflareWARP daemon: x", false, 0)
  assert.equal(down.status.state, "unknown")
  assert.equal(down.problem, "daemon")
  // A good read resets the count.
  const ok = M.afterStatusRead(twice.status, 0, '{"status":"Disconnected","reason":"Manual"}', "", false, 5)
  assert.equal(ok.status.state, "disconnected")
  assert.equal(ok.failures, 0)
  assert.equal(M.afterStatusRead(up, 0, '{"status":"Unable","reason":"RegistrationMissing"}', "", false, 0).problem, "register")
})

test("coverage says how much traffic a mode carries", () => {
  for (const m of ["warp", "Warp", "warp+doh", "WarpWithDnsOverHttps", "warp+dot", "tunnel_only"]) assert.equal(M.coverage(m), "full", m)
  assert.equal(M.coverage("doh"), "dns")
  assert.equal(M.coverage("DnsOverTls"), "dns")
  assert.equal(M.coverage("proxy"), "proxy")
  assert.equal(M.coverage("WarpProxy on port 40000"), "proxy")
  assert.equal(M.coverage(""), "")
  assert.equal(M.coverage("posture_only"), "")
})

test("the trace ignores ~/.curlrc and proxies", () => {
  const cmd = [...M.traceCommand()]
  assert.equal(cmd[1], "-q")
  assert.deepEqual(cmd.slice(2, 4), ["--noproxy", "*"])
})

test("the proxy demo is connected in proxy mode", () => {
  const d = M.demo("proxy")
  assert.equal(M.parseStatus(d.status).state, "connected")
  assert.equal(M.coverage(M.parseSettings(d.settings).mode), "proxy")
})

test("placeholder endpoints are hidden", () => {
  assert.equal(M.parseStats('{"v4_endpoint":"0.0.0.0","v6_endpoint":"::","edge":{"colo":"GRU"}}').endpoint, "")
  assert.equal(M.parseStats('{"v4_endpoint":"0.0.0.0","v6_endpoint":"2606:4700:103::2"}').endpoint, "2606:4700:103::2")
})

test("a connection check is kept only while its generation, connection and mode hold", () => {
  const on = "ip=198.51.100.23\ncolo=GRU\nloc=BR\nwarp=on\ngateway=off"
  const start = M.traceStamp(4, true, "connected", "warp")

  // Current result accepted.
  const kept = M.settleTrace(start, M.traceStamp(4, true, "connected", "warp"), on, false)
  assert.equal(kept.accepted, true)
  assert.equal(kept.trace.warp, "on")

  // Result after a disconnect is discarded: the generation moved and the link is down.
  const afterOff = M.settleTrace(start, M.traceStamp(5, false, "disconnected", "warp"), on, false)
  assert.equal(afterOff.accepted, false)
  assert.equal(afterOff.trace.ok, false)
  // Even if the generation somehow matched, a changed connection still discards it.
  assert.equal(M.settleTrace(start, M.traceStamp(4, false, "disconnected", "warp"), on, false).accepted, false)

  // Result after a mode change is discarded.
  assert.equal(M.settleTrace(start, M.traceStamp(5, true, "connected", "doh"), on, false).accepted, false)
  assert.equal(M.settleTrace(start, M.traceStamp(4, true, "connected", "doh"), on, false).accepted, false)

  // A check started while not connected never says traffic goes through WARP.
  const offStart = M.traceStamp(7, false, "disconnected", "warp")
  const offNow = M.traceStamp(7, false, "disconnected", "warp")
  assert.equal(M.settleTrace(offStart, offNow, on, false).accepted, false)
  assert.equal(M.settleTrace(offStart, offNow, on.replace("warp=on", "warp=plus"), false).accepted, false)
  const off = M.settleTrace(offStart, offNow, on.replace("warp=on", "warp=off"), false)
  assert.equal(off.accepted, true)
  assert.equal(off.trace.warp, "off")

  // No stamp (no check of ours running) and timeouts.
  assert.equal(M.settleTrace(null, M.traceStamp(4, true, "connected", "warp"), on, false).accepted, false)
  const timedOut = M.settleTrace(start, M.traceStamp(4, true, "connected", "warp"), on, true)
  assert.equal(timedOut.accepted, true)
  assert.equal(timedOut.trace.ok, false)
})
