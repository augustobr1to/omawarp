import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

// Talks to warp-cli. Every command goes in as an argv list, never through a
// shell, and never with `--accept-tos`: the terms are the person's to accept.
//
// Polling: `warp-cli --json status` is a local IPC call to warp-svc, so it is
// cheap. It runs every refreshIntervalSec (default 30s) while the panel is
// closed, and every 3 seconds while it is open, together with the tunnel
// stats. Settings and registration are read when the panel opens and after
// every change. Nothing here touches the network except the trace check,
// which runs only when asked for.
Item {
  id: root
  visible: false

  property var settings: ({})
  property bool panelOpen: false
  // "connected", "off", "connecting", "teams", "proxy", "tos" or
  // "unregistered": show canned data and run nothing.
  property string demo: ""
  readonly property bool demoing: demo !== ""

  readonly property int idleInterval: {
    var s = Number(settings && settings.refreshIntervalSec)
    return Math.max(3, Math.min(3600, isFinite(s) && s > 0 ? s : 30)) * 1000
  }
  readonly property string teamName: Model.safeTeam(settings ? settings.teamName : "")

  property bool installed: true
  // Nothing runs until `which` has answered, so a missing CLI never gets spawned.
  property bool probed: false
  property var status: Model.parseStatus("")
  property var stats: Model.parseStats("")
  property var warpSettings: Model.parseSettings("")
  property var registration: Model.parseRegistration("")
  property var trace: Model.parseTrace("")
  readonly property bool tracing: traceProc.running
  // Connection checks are stamped with a generation; anything that makes a
  // check's answer stale bumps it, and an answer from an older one is dropped.
  property int _traceGeneration: 0
  property int _traceShownGeneration: -1
  property var _traceStamp: null
  // True only for a result from the current generation: what the panel and
  // the `trace` command may report.
  readonly property bool traceCurrent: trace.ok && _traceShownGeneration === _traceGeneration
  readonly property string linkState: status.state
  // "tos", "daemon", "register" or "": what stops warp-cli from working.
  property string problem: ""
  property string lastError: ""
  property string flashKey: ""
  // Status reads that failed in a row; two drop the shown state to unknown.
  property int _statusFailures: 0

  // A switch flips the instant it is clicked; this holds the requested state
  // until the next status read confirms or undoes it.
  property int wantConnected: -1
  property string wantMode: ""
  property string wantProtocol: ""
  property string wantFamilies: ""

  readonly property bool connected: wantConnected === -1 ? status.state === "connected" : wantConnected === 1
  readonly property bool connecting: wantConnected === -1 && status.state === "connecting"
  readonly property bool usable: installed && problem === ""
  readonly property string mode: wantMode !== "" ? wantMode : warpSettings.mode
  readonly property string protocol: wantProtocol !== "" ? wantProtocol : warpSettings.protocol
  // warp-cli can set the DNS filter but never reports it (2026.9: not in
  // `settings list`, text or JSON). So the filter shown is the one Omawarp
  // last set, kept in the plugin's own `dnsFilter` setting.
  readonly property string rememberedFamilies: Model.FAMILIES.indexOf(String((settings && settings.dnsFilter) || "")) !== -1 ? String(settings.dnsFilter) : ""
  readonly property string families: wantFamilies !== "" ? wantFamilies : (warpSettings.families !== "" ? warpSettings.families : rememberedFamilies)
  // True while the filter shown is only what Omawarp last set, not something
  // warp-cli confirmed: the panel must say so rather than claim protection.
  readonly property bool familiesUnverified: wantFamilies === "" && warpSettings.families === ""
  signal familiesApplied(string filter)
  property string _familiesPending: ""
  readonly property bool busy: actionProc.running
  // How much traffic the tunnel carries in the current mode: full, dns,
  // proxy, or "" while the mode isn't known.
  readonly property string coverage: Model.coverage(mode)

  function flash(key) {
    flashKey = key
    flashTimer.restart()
  }

  function applyDemo() {
    if (demo === "") {
      status = Model.parseStatus("")
      stats = Model.parseStats("")
      warpSettings = Model.parseSettings("")
      registration = Model.parseRegistration("")
      trace = Model.parseTrace("")
      problem = ""
      Qt.callLater(refresh)
      Qt.callLater(readDetails)
      return
    }
    var canned = Model.demo(demo)
    installed = true
    lastError = ""
    wantConnected = -1
    wantMode = ""
    wantProtocol = ""
    wantFamilies = ""
    problem = canned.problem
    status = Model.parseStatus(canned.status)
    stats = Model.parseStats(canned.stats)
    warpSettings = Model.parseSettings(canned.settings)
    registration = Model.parseRegistration(canned.registration)
    trace = Model.parseTrace("")
  }

  function refresh() {
    if (demoing || !probed) return
    if (!installed) { whichProc.start(["which", "warp-cli"]); return }
    statusProc.start(Model.statusCommand())
    if (panelOpen && status.state === "connected") statsProc.start(Model.statsCommand())
  }

  // The slower reads: what the panel's tiles and account line show.
  function readDetails() {
    if (demoing || !probed || !installed) return
    settingsProc.start(Model.settingsCommand())
    registrationProc.start(Model.registrationCommand())
  }

  function runAction(command) {
    if (demoing || command.length === 0) return false
    lastError = ""
    return actionProc.start(command)
  }

  function setConnected(next) {
    if (demoing) { demo = next ? "connected" : "off"; return }
    if (problem !== "") { fix(); return }
    if (next === connected) return
    if (runAction(Model.powerCommand(next))) { wantConnected = next ? 1 : 0; staleTrace() }
  }

  function toggle() { setConnected(!connected) }

  function setMode(mode) {
    if (mode === root.mode) return false
    if (demoing) { wantMode = mode; return true }
    if (!runAction(Model.modeCommand(mode))) return false
    wantMode = mode
    staleTrace()
    return true
  }

  function setProtocol(protocol) {
    if (protocol === root.protocol) return false
    if (demoing) { wantProtocol = protocol; return true }
    if (!runAction(Model.protocolCommand(protocol))) return false
    wantProtocol = protocol
    return true
  }

  function setFamilies(filter) {
    if (filter === root.families) return false
    if (demoing) { wantFamilies = filter; return true }
    if (!runAction(Model.familiesCommand(filter))) return false
    wantFamilies = filter
    _familiesPending = filter
    return true
  }

  // Run what clears the current problem in a terminal: accept the terms,
  // start the service, or register this device.
  function fix() {
    var command = Model.setupCommand(problem)
    if (!demoing && command.length > 0) Quickshell.execDetached(command)
  }

  function enroll() {
    var command = Model.setupCommand("enroll", teamName)
    if (!demoing && command.length > 0) Quickshell.execDetached(command)
  }

  // Whatever a check found, or will find, no longer holds.
  function staleTrace() {
    _traceGeneration++
    trace = Model.parseTrace("")
  }

  function verify() {
    if (demoing) {
      trace = Model.parseTrace(Model.demo(demo).trace)
      _traceShownGeneration = _traceGeneration
      return
    }
    if (traceProc.running) return
    staleTrace()
    _traceStamp = Model.traceStamp(_traceGeneration, connected, status.state, mode)
    if (!traceProc.start(Model.traceCommand())) _traceStamp = null
  }

  function openDashboard() {
    if (!demoing) Quickshell.execDetached(["xdg-open", registration.account === "team"
      ? "https://one.dash.cloudflare.com/" : "https://1.1.1.1/"])
  }

  function settleAction(exitCode, output, timedOut) {
    if (timedOut) {
      _familiesPending = ""
      lastError = "timeout"
      wantConnected = -1
      wantMode = ""
      wantProtocol = ""
      wantFamilies = ""
      refresh()
      return
    }
    var found = Model.problem(output)
    if (found !== "") problem = found
    if (exitCode === 0 && found === "") {
      lastError = ""
      if (_familiesPending !== "") familiesApplied(_familiesPending)
    }
    else if (Model.refusedBySwitchLock(output)) lastError = "locked"
    else if (found === "") lastError = Model.firstLine(output) || ("exit:" + exitCode)
    _familiesPending = ""
    wantConnected = -1
    wantMode = ""
    wantProtocol = ""
    wantFamilies = ""
    refresh()
    readDetails()
    delayedRefresh.restart()
  }

  onPanelOpenChanged: if (panelOpen) { refresh(); readDetails() }
  // A connection check describes the moment it ran; once the tunnel or the
  // mode changes it no longer holds, nor does one still running.
  onConnectedChanged: if (!demoing) staleTrace()
  onLinkStateChanged: if (!demoing) staleTrace()
  onModeChanged: if (!demoing) staleTrace()
  onDemoChanged: applyDemo()
  Component.onCompleted: if (demoing) applyDemo()

  Timer {
    interval: root.panelOpen ? 3000 : root.idleInterval
    running: !root.demoing && root.probed && root.installed
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  // A connect takes a moment to settle.
  Timer {
    id: delayedRefresh
    interval: 1500
    onTriggered: root.refresh()
  }

  Timer {
    id: flashTimer
    interval: 2200
    onTriggered: root.flashKey = ""
  }

  // `which` through Run, so even this probe has a time limit.
  Run {
    id: whichProc
    timeoutMs: 5000
    Component.onCompleted: start(["which", "warp-cli"])
    onFinished: function(exitCode, out, err) {
      root.probed = true
      if (root.demoing) return
      root.installed = !timedOut && exitCode === 0
      if (root.installed) { root.refresh(); root.readDetails() }
    }
  }

  Run {
    id: statusProc
    timeoutMs: 10000
    onFinished: function(exitCode, out, err) {
      if (root.demoing) return
      var next = Model.afterStatusRead(root.status, exitCode, out, err, statusProc.timedOut, root._statusFailures)
      root._statusFailures = next.failures
      root.problem = next.problem
      if (next.status !== root.status) {
        root.status = next.status
        root.wantConnected = -1
      }
      if (root.status.state === "connected" && root.panelOpen) statsProc.start(Model.statsCommand())
      if (root.status.state !== "connected") root.stats = Model.parseStats("")
    }
  }

  Run {
    id: statsProc
    timeoutMs: 10000
    onFinished: function(exitCode, out, err) {
      if (!root.demoing) root.stats = statsProc.timedOut ? Model.parseStats("") : Model.parseStats(out)
    }
  }

  Run {
    id: settingsProc
    onFinished: function(exitCode, out, err) {
      if (root.demoing || settingsProc.timedOut) return
      var parsed = Model.parseSettings(out)
      if (parsed.ok) root.warpSettings = parsed
    }
  }

  Run {
    id: registrationProc
    onFinished: function(exitCode, out, err) {
      if (root.demoing || registrationProc.timedOut) return
      var found = Model.problem(out + "\n" + err)
      if (found === "tos" || found === "daemon") { root.problem = found; return }
      var parsed = Model.parseRegistration(out)
      if (exitCode === 0 && parsed.ok) {
        root.registration = parsed
        if (!parsed.registered) root.problem = "register"
        else if (root.problem === "register" || root.problem === "tos") root.problem = ""
      } else if (found === "register") {
        root.registration = Model.parseRegistration("{}")
        root.problem = "register"
      }
    }
  }

  Run {
    id: actionProc
    onFinished: function(exitCode, out, err) { root.settleAction(exitCode, out + "\n" + err, actionProc.timedOut) }
  }

  Run {
    id: traceProc
    timeoutMs: 10000
    onFinished: function(exitCode, out, err) {
      var stamp = root._traceStamp
      root._traceStamp = null
      if (root.demoing) return
      var now = Model.traceStamp(root._traceGeneration, root.connected, root.status.state, root.mode)
      var result = Model.settleTrace(stamp, now, out, traceProc.timedOut)
      if (!result.accepted) return
      root.trace = result.trace
      root._traceShownGeneration = root._traceGeneration
      if (!root.trace.ok) root.lastError = "trace"
    }
  }
}
