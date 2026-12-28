// Static checks on the QML for rules that tests of Model.js can't reach.
const test = require("node:test")
const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")

const root = path.join(__dirname, "..")
const read = (name) => fs.readFileSync(path.join(root, name), "utf8")
const qmlFiles = fs.readdirSync(root).filter((f) => f.endsWith(".qml"))

test("IPC calls never open the fix terminal", () => {
  const panel = read("Panel.qml")
  for (const name of ["connect", "disconnect", "toggleWarp"]) {
    const line = panel.split("\n").find((l) => l.includes("function " + name + "(): string"))
    assert.ok(line, name)
    assert.match(line, /if \(warp\.problem !== ""\) return warp\.problem;/, name)
  }
})

test("every process has a watchdog and runs in the home directory", () => {
  const run = read("Run.qml")
  assert.match(run, /property int timeoutMs:/)
  assert.match(run, /run\.timedOut = true; run\.running = false/)
  assert.match(run, /workingDirectory: Quickshell\.env\("HOME"\)/)
  const service = read("Service.qml")
  const bare = service.match(/^\s*Process \{[\s\S]*?\n  \}/gm) || []
  for (const block of bare) assert.match(block, /workingDirectory:/, "a bare Process without a working directory")
  // Every process is a Run, which carries both, the `which` probe included.
  assert.equal(bare.length, 0)
})

test("every Text sets PlainText, and the palette is always qualified", () => {
  for (const f of qmlFiles) {
    const src = read(f)
    const texts = src.match(/\n\s*Text \{/g) || []
    const plain = src.match(/textFormat: Text\.PlainText/g) || []
    assert.equal(plain.length, texts.length, f)
    assert.doesNotMatch(src, /(^|[^.\w])Color\./m, f + " uses an unqualified Color")
  }
})

test("rows mirror for right-to-left: labels are anchored, never placed by x", () => {
  const panel = fs.readFileSync(path.join(root, "Panel.qml"), "utf8")
  const label = panel.slice(panel.indexOf("id: rowLabel"), panel.indexOf("id: rowLabel") + 300)
  assert.match(label, /anchors\.left: parent\.left/)
  assert.doesNotMatch(panel, /actions\.x - x/)
  assert.doesNotMatch(panel, /^\s+x: Style\.space/m)
})

test("no translated text is glued together in QML", () => {
  const panel = fs.readFileSync(path.join(root, "Panel.qml"), "utf8")
  assert.doesNotMatch(panel, /" · " \+|\+ " · "/)
  const service = fs.readFileSync(path.join(root, "Service.qml"), "utf8")
  assert.doesNotMatch(service, /"warp-cli exited with/)
})

test("the which probe has a time limit", () => {
  const service = fs.readFileSync(path.join(root, "Service.qml"), "utf8")
  assert.match(service, /Run \{\s+id: whichProc\s+timeoutMs:/)
})

test("the DNS filter never claims a state warp-cli didn't report", () => {
  const service = read("Service.qml")
  assert.match(service, /readonly property bool familiesUnverified: wantFamilies === "" && warpSettings\.families === ""/)
  const panel = read("Panel.qml")
  assert.match(panel, /note: !warp\.familiesUnverified \? ""/)
  assert.match(panel, /strings\.t\("families\.lastSet"\)/)
})

test("connection check results are gated on the current generation", () => {
  const service = read("Service.qml")
  for (const handler of ["onConnectedChanged", "onLinkStateChanged", "onModeChanged"])
    assert.match(service, new RegExp(handler + ": if \\(!demoing\\) staleTrace\\(\\)"), handler)
  assert.match(service, /Model\.settleTrace\(stamp, now, out, traceProc\.timedOut\)/)
  const panel = read("Panel.qml")
  assert.match(panel, /function trace\(\): string \{ return warp\.traceCurrent \?/)
})
