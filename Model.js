.pragma library

// Pure parsing and command building for Omawarp. No QML types in here, so the
// tests in tests/ can run this file under plain Node.
//
// warp-cli talks JSON with `--json`. Everything it prints, and everything the
// trace endpoint returns, is treated as untrusted: strings are bounded, enums
// are checked against fixed lists, and nothing read from output is ever put on
// a command line.

var MAX_STRING = 200

function str(value, max) {
  var text = value === undefined || value === null ? "" : String(value)
  var limit = max || MAX_STRING
  return text.length > limit ? text.slice(0, limit) : text
}

// Text for display: no control characters, and none of the invisible
// direction or zero-width marks that can make one string look like another.
function clean(value, max) {
  return str(value, max).replace(/[\u0000-\u001f\u007f\u200b-\u200f\u202a-\u202e\u2066-\u2069]/g, "")
}

// The first non-empty line of a command's output, cleaned, for an error line.
function firstLine(output) {
  var lines = str(output, 4000).split("\n")
  for (var i = 0; i < lines.length; i++) {
    var line = clean(lines[i], 400).trim()
    if (line !== "") return line.slice(0, 200)
  }
  return ""
}

function num(value) {
  var n = Number(value)
  return isFinite(n) && n >= 0 ? n : 0
}

function json(text) {
  var raw = String(text || "").trim()
  if (raw === "" || raw.length > 262144) return null
  try {
    var data = JSON.parse(raw)
    return data && typeof data === "object" && !Array.isArray(data) ? data : null
  } catch (e) {
    return null
  }
}

// "PerformingHappyEyeballs" -> "Performing happy eyeballs".
function words(tag) {
  var text = str(tag, 80).replace(/[^A-Za-z0-9 ]/g, "").replace(/([a-z0-9])([A-Z])/g, "$1 $2").trim()
  if (text === "") return ""
  return text.charAt(0).toUpperCase() + text.slice(1).toLowerCase()
}

// A reason is a string ("Manual") or a one-key object ({"EstablishingConnection": "…"}).
function reasonKey(reason) {
  if (typeof reason === "string") return clean(reason, 80)
  if (reason && typeof reason === "object" && !Array.isArray(reason)) {
    var keys = Object.keys(reason)
    if (keys.length > 0) return clean(keys[0], 80)
  }
  return ""
}

// `warp-cli --json status`:
//   {"status":"Connected","reason":"NetworkHealthy"}
//   {"status":"Connecting","reason":{"EstablishingConnection":"162.159.198.2:443"}}
//   {"status":"Disconnected","reason":"Manual"}
// state is one of connected, connecting, disconnected, unable or unknown.
function parseStatus(text) {
  var out = { ok: false, state: "unknown", reason: "", reasonText: "" }
  var data = json(text)
  if (!data || typeof data.status !== "string") return out
  out.ok = true
  var s = data.status.trim().toLowerCase()
  out.state = s === "connected" || s === "connecting" || s === "disconnected" || s === "unable" ? s : "unknown"
  out.reason = reasonKey(data.reason)
  out.reasonText = words(out.reason)
  return out
}

// What one status read means for the panel. A read that fails or is killed
// twice in a row, or a stopped service, drops the last known state to
// "unknown" so a dead tunnel never keeps showing as connected.
//   prev      the status shown so far
//   failures  failed reads in a row before this one
function afterStatusRead(prev, exitCode, out, err, timedOut, failures) {
  var found = problem(String(out || "") + "\n" + String(err || ""))
  var parsed = timedOut ? parseStatus("") : parseStatus(out)
  if (parsed.ok) {
    return {
      status: parsed, failures: 0,
      problem: parsed.state === "unable" && /registration/i.test(parsed.reason) ? "register" : found
    }
  }
  var count = failures + 1
  var stale = found === "daemon" || count >= 2
  return {
    status: stale ? parseStatus("") : prev,
    failures: count,
    problem: found
  }
}

// How much of the machine's traffic a connected client carries, by mode:
//   full   everything goes through the tunnel
//   dns    only DNS queries (doh, dot)
//   proxy  only apps pointed at the local SOCKS5 proxy
//   ""     the mode isn't known yet
function coverage(mode) {
  var m = normalizeMode(mode)
  if (m === "warp" || m === "warp+doh" || m === "warp+dot" || m === "tunnel_only") return "full"
  if (m === "doh" || m === "dot") return "dns"
  if (m === "proxy") return "proxy"
  return ""
}

// Without a terminal and without `--accept-tos`, every warp-cli command prints
// this and does nothing. Omawarp never passes the flag: accepting Cloudflare's
// terms is for the person, once, in a terminal.
function needsTos(output) {
  return /accept the warp terms of service/i.test(str(output, 4000))
}

// warp-cli could not reach warp-svc: the service is stopped.
function daemonDown(output) {
  return /unable to connect to the cloudflarewarp daemon|failed to communicate with warp service|error communicating with daemon|daemon connection lost/i
    .test(str(output, 4000))
}

function notRegistered(output) {
  return /registration missing|not registered|no registration/i.test(str(output, 4000))
}

// `warp-cli --json registration show`. Only what the panel shows: whether the
// device is registered, the account type, and whether it is a Zero Trust
// enrolment. Device and account identifiers are deliberately dropped.
function parseRegistration(text) {
  var out = { ok: false, registered: false, account: "", managed: false, organization: "" }
  var data = json(text)
  if (!data) return out
  out.ok = true
  if (!data.id && !data.device_id && !data.account) return out
  out.registered = true
  out.managed = data.managed === true
  var account = data.account && typeof data.account === "object" ? data.account : {}
  out.account = accountKind(account.type)
  var org = str(account.organization || data.organization, 64)
  out.organization = /^[A-Za-z0-9][A-Za-z0-9 ._-]*$/.test(org) ? org : ""
  if (out.managed && out.account === "free") out.account = "team"
  return out
}

function accountKind(type) {
  var t = str(type, 32).toLowerCase()
  if (t === "free") return "free"
  if (t === "limited" || t === "unlimited" || t === "plus") return "plus"
  if (t === "team") return "team"
  return t === "" ? "" : "other"
}

// The modes Omawarp offers, in tile order, with what warp-cli takes to set them.
var MODES = ["warp", "warp+doh", "doh", "proxy"]
var PROTOCOLS = ["MASQUE", "WireGuard"]
var FAMILIES = ["off", "malware", "full"]

// operation_mode has been seen as "warp" and "Warp"; the long names are what
// the Zero Trust docs print. All of them map to the `warp-cli mode` argument.
var MODE_ALIASES = {
  warp: "warp", "warp+doh": "warp+doh", warpwithdnsoverhttps: "warp+doh", warpwithdoh: "warp+doh",
  doh: "doh", dnsoverhttps: "doh", dot: "dot", dnsovertls: "dot",
  "warp+dot": "warp+dot", warpwithdnsovertls: "warp+dot", warpwithdot: "warp+dot",
  proxy: "proxy", warpproxy: "proxy", tunnel_only: "tunnel_only", tunnelonly: "tunnel_only",
  postureonly: "posture_only", posture_only: "posture_only"
}

function normalizeMode(value) {
  var raw = str(value, 40).toLowerCase().trim()
  if (MODE_ALIASES[raw]) return MODE_ALIASES[raw]
  var squashed = raw.replace(/[^a-z+_]/g, "").replace(/_/g, "")
  if (MODE_ALIASES[squashed]) return MODE_ALIASES[squashed]
  // "WarpProxy on port 40000"
  if (/^warpproxy/.test(squashed)) return "proxy"
  return ""
}

function normalizeProtocol(value) {
  var p = str(value, 40).toLowerCase()
  if (p.indexOf("masque") === 0) return "MASQUE"
  if (p.indexOf("wireguard") === 0) return "WireGuard"
  return ""
}

function normalizeFamilies(value) {
  if (value === null || value === undefined) return ""
  if (typeof value === "object") {
    // { "malware": true, "adult": false } or similar.
    if (value.adult === true || value.full === true) return "full"
    if (value.malware === true) return "malware"
    return "off"
  }
  var f = str(value, 20).toLowerCase()
  return FAMILIES.indexOf(f) !== -1 ? f : ""
}

// `warp-cli --json settings list`. The families filter isn't in every
// version's output; when it is missing, `families` stays "" and the panel
// shows no filter as selected.
function parseSettings(text) {
  var out = { ok: false, mode: "", protocol: "", families: "", switchLocked: false, alwaysOn: false }
  var data = json(text)
  var s = data && data.settings && typeof data.settings === "object" ? data.settings : null
  if (!s) return out
  out.ok = true
  out.mode = normalizeMode(s.operation_mode)
  out.protocol = normalizeProtocol(s.warp_tunnel_protocol)
  out.families = normalizeFamilies(s.families !== undefined ? s.families : (s.family_mode !== undefined ? s.family_mode : s.dns_families))
  out.switchLocked = s.switch_locked === true
  out.alwaysOn = s.always_on === true
  return out
}

function safeIp(value) {
  var ip = str(value, 64)
  // 0.0.0.0 and :: are placeholders (warp-cli 2026.9 reports 0.0.0.0 as
  // the MASQUE endpoint), not addresses worth showing.
  if (/^(?:\d{1,3}\.){3}\d{1,3}$/.test(ip) && ip !== "0.0.0.0") return ip
  if (/^[0-9A-Fa-f:]+$/.test(ip) && ip.indexOf(":") !== -1 && ip !== "::") return ip
  return ""
}

function colo(value) {
  var c = str(value, 8).toUpperCase()
  return /^[A-Z]{3,4}$/.test(c) ? c : ""
}

// `warp-cli --json tunnel stats` while connected. While down it answers
// {"code":"WarpNotConnected","error":"WARP is not connected."}.
function parseStats(text) {
  var out = { ok: false, colo: "", protocol: "", latencyMs: -1, loss: -1, sent: 0, received: 0, handshakeSecs: -1, endpoint: "" }
  var data = json(text)
  if (!data || data.code !== undefined || data.error !== undefined) return out
  out.ok = true
  out.colo = colo(data.edge && data.edge.colo)
  out.protocol = str(data.protocol, 40).replace(/[^A-Za-z0-9 ()+.-]/g, "")
  if (typeof data.estimated_latency_ms === "number" && isFinite(data.estimated_latency_ms)) out.latencyMs = Math.max(0, Math.round(data.estimated_latency_ms))
  if (typeof data.estimated_loss === "number" && isFinite(data.estimated_loss)) out.loss = Math.max(0, Math.min(1, data.estimated_loss))
  out.sent = num(data.bytes_sent)
  out.received = num(data.bytes_received)
  if (typeof data.secs_since_last_handshake === "number") out.handshakeSecs = num(data.secs_since_last_handshake)
  out.endpoint = safeIp(data.v4_endpoint) || safeIp(data.v6_endpoint)
  return out
}

// https://www.cloudflare.com/cdn-cgi/trace answers key=value lines. `warp` is
// on, plus or off: whether Cloudflare sees this request arriving through WARP.
var TRACE_URL = "https://www.cloudflare.com/cdn-cgi/trace"

function traceCommand() {
  // -q first: ignore ~/.curlrc. --noproxy: report this machine's own route.
  return ["curl", "-q", "--noproxy", "*", "--silent", "--show-error", "--max-time", "6", "--max-filesize", "4096", "--proto", "=https", TRACE_URL]
}

function parseTrace(text) {
  var out = { ok: false, warp: "", colo: "", ip: "", loc: "", gateway: "" }
  var lines = str(text, 4096).split("\n")
  for (var i = 0; i < lines.length && i < 40; i++) {
    var m = /^([a-z_]+)=(.*)$/.exec(lines[i].trim())
    if (!m) continue
    var key = m[1], value = m[2]
    if (key === "warp" && /^(on|plus|off)$/.test(value)) out.warp = value
    else if (key === "colo") out.colo = colo(value)
    else if (key === "ip") out.ip = safeIp(value)
    else if (key === "loc" && /^[A-Z]{2}$/.test(value)) out.loc = value
    else if (key === "gateway" && /^(on|off)$/.test(value)) out.gateway = value
  }
  out.ok = out.warp !== ""
  return out
}

// A connection check describes the moment it started. Its stamp is the check
// generation (bumped on every connection or mode change, connect or
// disconnect, and new check) together with the connection and mode then. A
// result is kept only while all of that still holds, and a check started while
// not connected never reports traffic going through WARP.
function traceStamp(generation, connected, state, mode) {
  return { generation: Number(generation) || 0, connected: connected === true, state: str(state, 40), mode: str(mode, 40) }
}

// { accepted, trace }: accepted is false when the result was superseded and is
// dropped; trace is the parsed result to show, or an empty one.
function settleTrace(stamp, now, text, timedOut) {
  var empty = parseTrace("")
  if (!stamp || !now || stamp.generation !== now.generation || stamp.connected !== now.connected ||
      stamp.state !== now.state || stamp.mode !== now.mode) return { accepted: false, trace: empty }
  var parsed = timedOut ? empty : parseTrace(text)
  if (!stamp.connected && (parsed.warp === "on" || parsed.warp === "plus")) return { accepted: false, trace: empty }
  return { accepted: true, trace: parsed }
}

// Commands. Each is an argv list; the values come from the fixed lists above,
// never from output.
function statusCommand() { return ["warp-cli", "--json", "status"] }
function statsCommand() { return ["warp-cli", "--json", "tunnel", "stats"] }
function settingsCommand() { return ["warp-cli", "--json", "settings", "list"] }
function registrationCommand() { return ["warp-cli", "--json", "registration", "show"] }
function powerCommand(on) { return ["warp-cli", on ? "connect" : "disconnect"] }

function modeCommand(mode) {
  return MODES.indexOf(mode) !== -1 ? ["warp-cli", "mode", mode] : []
}

function protocolCommand(protocol) {
  return PROTOCOLS.indexOf(protocol) !== -1 ? ["warp-cli", "tunnel", "protocol", "set", protocol] : []
}

function familiesCommand(filter) {
  return FAMILIES.indexOf(filter) !== -1 ? ["warp-cli", "dns", "families", filter] : []
}

// A Zero Trust team name, as in <team>.cloudflareaccess.com.
function safeTeam(value) {
  var team = str(value, 63).trim().toLowerCase()
  return /^[a-z0-9]([a-z0-9-]*[a-z0-9])?$/.test(team) ? team : ""
}

// The fixes that need a person at the keyboard run in a terminal. The script
// is fixed text; the only variable part, a team name, is validated and passed
// as "$1", never pasted into the script.
var DONE = "; code=$?; omarchy-show-done $code"

function setupCommand(kind, team) {
  var script = ""
  if (kind === "tos") script = "warp-cli registration show" + DONE
  else if (kind === "daemon") script = "sudo systemctl enable --now warp-svc" + DONE
  else if (kind === "register") script = "warp-cli registration new" + DONE
  else if (kind === "enroll") {
    var t = safeTeam(team)
    if (t === "") return []
    return ["omarchy-launch-tui", "--title=Cloudflare Zero Trust", "bash", "-c", "warp-cli registration new \"$1\"" + DONE, "_", t]
  }
  if (script === "") return []
  return ["omarchy-launch-tui", "--title=Cloudflare WARP", "bash", "-c", script]
}

// What is wrong, from a command's combined output, or "" if nothing known is.
function problem(output) {
  if (needsTos(output)) return "tos"
  if (daemonDown(output)) return "daemon"
  if (notRegistered(output)) return "register"
  return ""
}

function refusedBySwitchLock(output) {
  return /switch.*locked|not allowed|disallowed by your organization/i.test(str(output, 4000))
}

// [value, unit] so the caller can localize the number.
function formatBytes(bytes) {
  var n = num(bytes)
  var units = ["B", "KB", "MB", "GB", "TB"]
  var i = 0
  while (n >= 1024 && i < units.length - 1) { n /= 1024; i++ }
  return { value: n, decimals: i === 0 || n >= 100 ? 0 : 1, unit: units[i] }
}

// Canned data for looking at every state without a WARP client, or without
// showing a real one. Documentation addresses only.
function demo(kind) {
  var stats = JSON.stringify({
    v4_endpoint: "192.0.2.10", v6_endpoint: "::", warp_is_on: true, secs_since_last_handshake: 42,
    bytes_sent: 87616283, bytes_received: 1261869238, estimated_latency_ms: 18, estimated_loss: 0.0004,
    protocol: "MASQUE (HTTPS via UDP)", edge: { colo: "GRU", metal: "000000" }
  })
  var settings = JSON.stringify({ settings: {
    always_on: kind !== "off", switch_locked: false, operation_mode: kind === "proxy" ? "proxy" : "warp", warp_tunnel_protocol: "masque", families: "malware"
  } })
  var registration = JSON.stringify({
    id: "00000000-0000-0000-0000-000000000000", managed: kind === "teams",
    account: { type: kind === "teams" ? "team" : "free", organization: kind === "teams" ? "example" : "" }
  })
  var status = { status: "Connected", reason: "NetworkHealthy" }
  if (kind === "off") status = { status: "Disconnected", reason: "Manual" }
  else if (kind === "connecting") status = { status: "Connecting", reason: { EstablishingConnection: "192.0.2.10:443" } }
  else if (kind === "unregistered") status = { status: "Unable", reason: "RegistrationMissing" }
  return {
    status: kind === "tos" ? "" : JSON.stringify(status),
    problem: kind === "tos" ? "tos" : kind === "unregistered" ? "register" : "",
    stats: kind === "off" || kind === "tos" || kind === "unregistered" ? JSON.stringify({ code: "WarpNotConnected", error: "WARP is not connected." }) : stats,
    settings: settings,
    registration: kind === "unregistered" || kind === "tos" ? "{}" : registration,
    trace: kind === "off" ? "ip=203.0.113.7\ncolo=GRU\nloc=BR\nwarp=off\ngateway=off" : "ip=198.51.100.23\ncolo=GRU\nloc=BR\nwarp=" + (kind === "teams" ? "plus" : "on") + "\ngateway=" + (kind === "teams" ? "on" : "off")
  }
}

if (typeof module !== "undefined") {
  module.exports = {
    clean: clean, firstLine: firstLine, afterStatusRead: afterStatusRead, coverage: coverage,
    words: words, parseStatus: parseStatus, needsTos: needsTos, daemonDown: daemonDown, notRegistered: notRegistered,
    parseRegistration: parseRegistration, accountKind: accountKind, normalizeMode: normalizeMode,
    normalizeProtocol: normalizeProtocol, normalizeFamilies: normalizeFamilies, parseSettings: parseSettings,
    parseStats: parseStats, parseTrace: parseTrace, traceStamp: traceStamp, settleTrace: settleTrace, traceCommand: traceCommand, statusCommand: statusCommand,
    statsCommand: statsCommand, settingsCommand: settingsCommand, registrationCommand: registrationCommand,
    powerCommand: powerCommand, modeCommand: modeCommand, protocolCommand: protocolCommand,
    familiesCommand: familiesCommand, safeTeam: safeTeam, setupCommand: setupCommand, problem: problem,
    refusedBySwitchLock: refusedBySwitchLock, formatBytes: formatBytes, demo: demo,
    MODES: MODES, PROTOCOLS: PROTOCOLS, FAMILIES: FAMILIES
  }
}
