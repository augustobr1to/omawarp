import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Omawarp: Cloudflare WARP from the bar.
//
// The bar shows the icon alone. The panel follows the composition of
// Omarchy's agents panel and of Omascale: a hero with square buttons in its
// corner, labelled lines for the tunnel, and grids of tiles for the mode, the
// tunnel protocol and the DNS filter.
//
// Keyboard: j/k or arrows move, Enter activates, t connect or disconnect,
// v check the connection, 1-4 pick a mode, r refresh, d dashboard, Esc closes.
Panel {
  id: omawarp
  moduleName: "augustobr1to.omawarp"
  ipcTarget: "augustobr1to.omawarp"
  manageIpc: false

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color accent: Commons.Color.accent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property color track: Style.selectedFillFor(foreground, accent)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property real labelColumnRatio: 0.34

  readonly property var modes: [
    { name: "warp", glyph: "\u{F11F1}" },
    { name: "warp+doh", glyph: "\u{F0582}" },
    { name: "doh", glyph: "\u{F01D6}" },
    { name: "proxy", glyph: "\u{F0484}" }
  ]
  readonly property var protocols: [
    { name: "MASQUE", glyph: "\u{F0582}" },
    { name: "WireGuard", glyph: "\u{F0483}" }
  ]
  readonly property var families: [
    { name: "off", glyph: "\u{F14EF}" },
    { name: "malware", glyph: "\u{F13B6}" },
    { name: "full", glyph: "\u{F0565}" }
  ]

  // One flat cursor over everything focusable, top to bottom.
  readonly property int dashIndex: 0
  readonly property int verifyIndex: 1
  readonly property int powerIndex: 2
  readonly property int firstMode: 3
  readonly property int firstProtocol: firstMode + modes.length
  readonly property int firstFamily: firstProtocol + protocols.length
  readonly property int lastIndex: firstFamily + families.length - 1
  property int cursor: powerIndex
  property bool cursorActive: false
  property string demoState: ""

  readonly property bool vertical: bar ? bar.vertical : false
  readonly property string labelMode: String(setting("label", "Off"))
  readonly property string barLabel: {
    if (vertical || labelMode === "Off") return ""
    if (labelMode === "Title") return "Omawarp"
    if (!warp.connected) return ""
    if (labelMode === "Colo") return warp.stats.colo
    if (labelMode === "Mode") return modeTitle(warp.mode)
    return ""
  }
  readonly property real openPanelIndicatorWidth: barLabel !== "" ? button.paintedContentWidth : 0

  readonly property bool warning: warp.installed && warp.problem !== ""
  // "Connected" claims protection only in a mode that tunnels every
  // connection; DNS-only and proxy modes say what they carry.
  readonly property string connectedText: warp.coverage === "dns" ? strings.t("meta.connectedDns")
    : warp.coverage === "proxy" ? strings.t("meta.connectedProxy")
    : warp.stats.colo !== "" ? strings.t("meta.connectedColo").arg(warp.stats.colo)
    : strings.t("meta.connected")
  readonly property string liveStateText: !warp.installed ? strings.t("meta.missing")
    : warp.problem !== "" ? strings.t("problem." + warp.problem)
    : warp.connecting ? strings.t("meta.connecting")
    : warp.connected ? omawarp.connectedText
    : warp.status.state === "unknown" ? strings.t("meta.unknown")
    : strings.t("meta.disconnected")
  // Canned data is marked, so a demo left running is never mistaken for a
  // real connection.
  readonly property string stateText: warp.demoing ? strings.t("meta.demo").arg(liveStateText) : liveStateText
  readonly property string stateGlyph: !(warp.connected || warp.connecting) ? "\u{F0164}"
    : warp.coverage === "full" ? "\u{F11F1}"
    : warp.coverage === "" ? "\u{F015F}" : "\u{F0163}"
  readonly property string powerHint: warp.problem !== "" ? strings.t("power.fix")
    : warp.connected ? strings.t("power.off") : strings.t("power.on")

  function hoverAt(index) {
    cursorActive = true
    cursor = index
  }

  function moveCursor(dx, dy) {
    if (!cursorActive) { cursorActive = true; return }
    cursor = Math.max(0, Math.min(lastIndex, cursor + (dy !== 0 ? dy : dx)))
  }

  function activate() {
    if (cursor === dashIndex) warp.openDashboard()
    else if (cursor === verifyIndex) warp.verify()
    else if (cursor === powerIndex) warp.toggle()
    else if (cursor < firstProtocol) warp.setMode(modes[cursor - firstMode].name)
    else if (cursor < firstFamily) warp.setProtocol(protocols[cursor - firstProtocol].name)
    else warp.setFamilies(families[cursor - firstFamily].name)
  }

  function modeTitle(name) {
    return name === "" ? "" : strings.t("mode." + (["warp", "warp+doh", "doh", "proxy", "dot", "warp+dot", "tunnel_only", "posture_only"].indexOf(name) !== -1 ? name : "other"))
  }

  function bytesText(n) {
    var b = Model.formatBytes(n)
    return strings.t("bytes").arg(Commons.I18n.formatNumber(b.value, b.decimals)).arg(b.unit)
  }

  function errorText(key) {
    if (key === "locked") return strings.t("error.locked")
    if (key === "trace") return strings.t("error.trace")
    if (key === "timeout") return strings.t("error.timeout")
    if (key.indexOf("exit:") === 0) return strings.t("error.exit").arg(Commons.I18n.formatNumber(Number(key.slice(5))))
    return key
  }

  function ensureVisible(item) {
    var flick = panel.loadedContent ? panel.loadedContent.flick : null
    if (!flick || !item) return
    var pos = item.mapToItem(flick.contentItem, 0, 0)
    var margin = Style.space(8)
    if (pos.y < flick.contentY + margin) flick.contentY = Math.max(0, pos.y - margin)
    else if (pos.y + item.height > flick.contentY + flick.height - margin)
      flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), pos.y + item.height + margin - flick.height)
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: if (opened) {
    cursorActive = false
    cursor = powerIndex
    if (panel.loadedContent) panel.loadedContent.flick.contentY = 0
    Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() })
  }

  // Applied locally first so the panel redraws at once; the shell.json write
  // comes back through the bar as the same value. Only Omawarp's own entry.
  function persistSettings(values) {
    var entry = { id: omawarp.moduleName }
    for (var existing in omawarp.settings) if (existing !== "id") entry[existing] = omawarp.settings[existing]
    for (var key in values) entry[key] = values[key]
    omawarp.settings = entry
    if (omawarp.bar && omawarp.bar.shell && typeof omawarp.bar.shell.updateEntryInline === "function")
      omawarp.bar.shell.updateEntryInline(omawarp.moduleName, entry)
  }

  Service {
    id: warp
    settings: omawarp.settings
    onFamiliesApplied: function(filter) { omawarp.persistSettings({ dnsFilter: filter }) }
    panelOpen: omawarp.opened
    demo: omawarp.demoState
  }

  ShellIpc {
    target: omawarp.ipcTarget
    function open(): void { omawarp.open() }
    function close(): void { omawarp.close() }
    function show(): void { omawarp.open() }
    function hide(): void { omawarp.close() }
    function toggle(): void { omawarp.toggle() }
    function refresh(): string { warp.refresh(); warp.readDetails(); return "ok" }
    // These never open the fix terminal (a sudo prompt, the terms): a script
    // gets told what's in the way, and a click on the panel fixes it.
    function connect(): string { if (warp.problem !== "") return warp.problem; warp.setConnected(true); return "ok" }
    function disconnect(): string { if (warp.problem !== "") return warp.problem; warp.setConnected(false); return "ok" }
    function toggleWarp(): string { if (warp.problem !== "") return warp.problem; warp.toggle(); return "ok" }
    // Connected, Connecting, Disconnected, Unable, or the problem in the way.
    function status(): string {
      if (!warp.installed) return "missing"
      if (warp.problem !== "") return warp.problem
      return warp.status.state
    }
    function mode(name: string): string {
      if (Model.MODES.indexOf(name) === -1) return "mode must be one of " + Model.MODES.join(", ")
      return warp.setMode(name) ? "ok" : "unchanged"
    }
    function protocol(name: string): string {
      if (Model.PROTOCOLS.indexOf(name) === -1) return "protocol must be MASQUE or WireGuard"
      return warp.setProtocol(name) ? "ok" : "unchanged"
    }
    function families(name: string): string {
      if (Model.FAMILIES.indexOf(name) === -1) return "filter must be off, malware or full"
      return warp.setFamilies(name) ? "ok" : "unchanged"
    }
    // Ask Cloudflare whether this machine's traffic arrives through WARP.
    function verify(): string { warp.verify(); return "ok" }
    function trace(): string { return warp.traceCurrent ? "warp=" + warp.trace.warp + " colo=" + warp.trace.colo : "unknown" }
    // demo connected|off|connecting|teams|proxy|tos|unregistered; demo "" goes back.
    function demo(kind: string): string {
      omawarp.demoState = ["connected", "off", "connecting", "teams", "proxy", "tos", "unregistered"].indexOf(kind) !== -1 ? kind : ""
      return omawarp.demoState || "real"
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: omawarp.bar
    text: omawarp.stateGlyph
    dimmed: !warp.connected && !omawarp.warning
    active: omawarp.warning
    labelText: omawarp.barLabel
    tooltipText: omawarp.stateText
    onPressed: function(b) {
      if (b === Qt.RightButton) warp.toggle()
      else if (b === Qt.MiddleButton) { warp.refresh(); warp.readDetails() }
      else omawarp.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: omawarp
    bar: omawarp.bar
    open: omawarp.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(620))

    content: PanelKeyCatcher {
      id: keys
      property alias flick: flick
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onMoveRequested: function(dx, dy) { omawarp.moveCursor(dx, dy) }
      onActivateRequested: { if (!omawarp.cursorActive) omawarp.cursorActive = true; else omawarp.activate() }
      onCloseRequested: omawarp.close()
      onTabRequested: function(direction) { omawarp.switchPanel(direction) }
      onTextKey: function(t) {
        if (/^[1-4]$/.test(t)) { warp.setMode(omawarp.modes[parseInt(t, 10) - 1].name); return }
        var k = t.toLowerCase()
        if (k === "t") warp.toggle()
        else if (k === "v") warp.verify()
        else if (k === "r") { warp.refresh(); warp.readDetails() }
        else if (k === "d") warp.openDashboard()
      }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: flick.width
          spacing: Style.space(14)

          PanelHero {
            width: parent.width
            foreground: omawarp.foreground
            fontFamily: omawarp.fontFamily
            iconOpacity: warp.connected ? 1.0 : 0.5
            title: "Omawarp"
            meta: omawarp.stateText
            iconComponent: Component {
              Text {
                textFormat: Text.PlainText
                text: omawarp.stateGlyph
                color: omawarp.warning ? omawarp.urgent : omawarp.foreground
                font.family: omawarp.fontFamily
                font.pixelSize: Style.font.display
              }
            }
            trailingControl: Component {
              Row {
                spacing: Style.space(6)

                HeroButton {
                  fontFamily: omawarp.fontFamily
                  glyph: "\u{F03CC}"
                  tooltip: strings.t("dashboard")
                  hasCursor: omawarp.cursorActive && omawarp.cursor === omawarp.dashIndex
                  onHovered: omawarp.hoverAt(omawarp.dashIndex)
                  onClicked: warp.openDashboard()
                }

                HeroButton {
                  visible: warp.usable
                  fontFamily: omawarp.fontFamily
                  glyph: "\u{F01E7}"
                  tooltip: strings.t("verify")
                  opacity: warp.tracing ? 0.5 : 1
                  hasCursor: omawarp.cursorActive && omawarp.cursor === omawarp.verifyIndex
                  onHovered: omawarp.hoverAt(omawarp.verifyIndex)
                  onClicked: warp.verify()
                }

                PowerButton {
                  visible: warp.installed
                  on: warp.connected
                  tooltip: omawarp.powerHint
                  opacity: warp.busy ? 0.5 : 1
                  hasCursor: omawarp.cursorActive && omawarp.cursor === omawarp.powerIndex
                  onHovered: omawarp.hoverAt(omawarp.powerIndex)
                  onClicked: warp.toggle()
                }
              }
            }
          }

          Text {
            width: parent.width
            visible: text !== ""
            textFormat: Text.PlainText
            text: warp.lastError !== "" ? omawarp.errorText(warp.lastError)
              : warp.connecting && warp.status.reasonText !== "" ? warp.status.reasonText : ""
            color: warp.lastError !== "" ? omawarp.urgent : omawarp.dim
            font.family: omawarp.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          // Something only a person can clear: the terms, the service, or a
          // registration. One click opens a terminal that does it.
          ActionRow {
            visible: warp.installed && warp.problem !== ""
            text: strings.t("fix." + (warp.problem || "tos"))
            onClicked: warp.fix()
          }

          ActionRow {
            visible: warp.installed && warp.problem === "register" && warp.teamName !== ""
            text: strings.t("fix.enroll").arg(warp.teamName)
            onClicked: warp.enroll()
          }

          PanelSeparator { foreground: omawarp.foreground; visible: tunnelSection.visible }

          Column {
            id: tunnelSection
            visible: warp.usable && warp.connected && warp.stats.ok
            width: parent.width
            spacing: Style.space(8)

            PanelSectionHeader {
              text: strings.t("section.tunnel")
              foreground: omawarp.foreground
              fontFamily: omawarp.fontFamily
              bottomPadding: Style.space(4)
            }

            ValueRow {
              visible: warp.stats.colo !== ""
              label: strings.t("row.colo")
              value: warp.stats.colo
            }

            ValueRow {
              visible: warp.stats.latencyMs >= 0
              label: strings.t("row.latency")
              value: strings.t("ms").arg(Commons.I18n.formatNumber(warp.stats.latencyMs))
              fraction: warp.stats.latencyMs >= 0 ? Math.max(0.03, Math.min(1, warp.stats.latencyMs / 200)) : 0
            }

            ValueRow {
              visible: warp.stats.loss >= 0
              label: strings.t("row.loss")
              value: strings.t("percent").arg(Commons.I18n.formatNumber(warp.stats.loss * 100, 2))
              alarming: warp.stats.loss > 0.02
            }

            ValueRow {
              visible: warp.stats.protocol !== ""
              label: strings.t("row.protocol")
              value: warp.stats.protocol
            }

            ValueRow {
              visible: warp.stats.sent > 0 || warp.stats.received > 0
              label: strings.t("row.traffic")
              value: strings.t("traffic").arg(omawarp.bytesText(warp.stats.received)).arg(omawarp.bytesText(warp.stats.sent))
            }

            ValueRow {
              visible: warp.stats.endpoint !== ""
              label: strings.t("row.endpoint")
              value: warp.stats.endpoint
            }
          }

          Column {
            visible: warp.usable && warp.registration.registered
            width: parent.width
            spacing: Style.space(8)

            ValueRow {
              label: strings.t("row.account")
              value: warp.registration.account === "" ? ""
                : warp.registration.organization !== ""
                  ? strings.t("accountOrg").arg(strings.t("account." + warp.registration.account)).arg(warp.registration.organization)
                  : strings.t("account." + warp.registration.account)
            }

            ValueRow {
              visible: warp.mode !== ""
              label: strings.t("row.mode")
              value: omawarp.modeTitle(warp.mode)
            }
          }

          // What Cloudflare itself sees, from the trace check.
          Column {
            visible: warp.traceCurrent
            width: parent.width
            spacing: Style.space(8)

            PanelSectionHeader {
              text: strings.t("section.check")
              foreground: omawarp.foreground
              fontFamily: omawarp.fontFamily
              bottomPadding: Style.space(4)
            }

            ValueRow {
              label: strings.t("row.through")
              value: strings.t("trace." + warp.trace.warp)
              alarming: warp.trace.warp === "off" && warp.connected
            }

            ValueRow {
              visible: warp.trace.ip !== ""
              label: strings.t("row.ip")
              value: warp.trace.loc !== "" ? strings.t("ipLoc").arg(warp.trace.ip).arg(warp.trace.loc) : warp.trace.ip
            }

            ValueRow {
              visible: warp.trace.gateway !== ""
              label: strings.t("row.gateway")
              value: warp.trace.gateway === "on" ? strings.t("yes") : strings.t("no")
            }
          }

          PanelSeparator { foreground: omawarp.foreground; visible: warp.usable }

          TileSection {
            visible: warp.usable
            title: strings.t("section.mode")
            model: omawarp.modes
            first: omawarp.firstMode
            current: warp.mode
            locked: warp.warpSettings.switchLocked
            titleOf: function(name) { return omawarp.modeTitle(name) }
            descriptionOf: function(name) { return strings.t("mode." + name + ".description") }
            onPicked: function(name) { warp.setMode(name) }
          }

          TileSection {
            visible: warp.usable
            title: strings.t("section.protocol")
            model: omawarp.protocols
            first: omawarp.firstProtocol
            current: warp.protocol
            locked: warp.warpSettings.switchLocked
            titleOf: function(name) { return name }
            descriptionOf: function(name) { return strings.t("protocol." + name + ".description") }
            onPicked: function(name) { warp.setProtocol(name) }
          }

          TileSection {
            visible: warp.usable && warp.registration.account !== "team"
            title: strings.t("section.families")
            model: omawarp.families
            first: omawarp.firstFamily
            current: warp.families
            locked: false
            titleOf: function(name) { return strings.t("families." + name) }
            descriptionOf: function(name) { return strings.t("families." + name + ".description") }
            note: !warp.familiesUnverified ? ""
              : warp.rememberedFamilies !== "" ? strings.t("families.lastSet") : strings.t("families.unknown")
            onPicked: function(name) { warp.setFamilies(name) }
          }

          Text {
            visible: warp.usable
            width: parent.width
            topPadding: Style.space(2)
            textFormat: Text.PlainText
            text: strings.t("hint")
            color: omawarp.dim
            font.family: omawarp.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
          }
        }
      }
    }
  }

  // A clickable warning line that runs a fix.
  component ActionRow: Rectangle {
    id: actionRow
    signal clicked()
    property string text: ""
    width: parent ? parent.width : 0
    implicitHeight: actionText.implicitHeight + Style.space(20)
    radius: Style.cornerRadius
    color: Util.alpha(omawarp.urgent, actionMouse.containsMouse ? 0.22 : 0.12)

    Text {
      id: actionText
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.margins: Style.space(12)
      textFormat: Text.PlainText
      text: actionRow.text
      color: omawarp.foreground
      font.family: omawarp.fontFamily
      font.pixelSize: Style.font.bodySmall
      wrapMode: Text.WordWrap
    }

    MouseArea {
      id: actionMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: actionRow.clicked()
    }
  }

  // A titled grid of tiles where one is the current choice.
  component TileSection: Column {
    id: section
    signal picked(string name)
    property string title: ""
    property var model: []
    property int first: 0
    property string current: ""
    property bool locked: false
    property var titleOf: function(name) { return name }
    property var descriptionOf: function(name) { return "" }
    // A line under the tiles, for what the tiles can't show on their own.
    property string note: ""
    width: parent ? parent.width : 0
    spacing: Style.space(10)

    PanelSectionHeader {
      text: section.title
      foreground: omawarp.foreground
      fontFamily: omawarp.fontFamily
    }

    Grid {
      id: grid
      width: parent.width
      columns: Math.min(section.model.length, 4)
      spacing: Style.space(8)

      Repeater {
        model: section.model

        Tile {
          required property var modelData
          required property int index
          width: (grid.width - grid.spacing * (grid.columns - 1)) / grid.columns
          glyph: modelData.glyph
          title: section.titleOf(modelData.name)
          description: section.descriptionOf(modelData.name)
          on: section.current === modelData.name
          opacity: section.locked ? 0.5 : 1
          hasCursor: omawarp.cursorActive && omawarp.cursor === section.first + index
          onHovered: omawarp.hoverAt(section.first + index)
          onClicked: if (!section.locked) section.picked(modelData.name)
        }
      }
    }

    Text {
      visible: section.note !== ""
      width: parent.width
      textFormat: Text.PlainText
      horizontalAlignment: Text.AlignLeft
      text: section.note
      color: omawarp.dim
      font.family: omawarp.fontFamily
      font.pixelSize: Style.font.caption
      wrapMode: Text.WordWrap
    }
  }

  component PowerButton: Rectangle {
    id: power
    signal clicked()
    signal hovered()
    property bool on: false
    property bool hasCursor: false
    property string tooltip: ""
    readonly property bool hot: powerMouse.containsMouse || hasCursor
    implicitWidth: Style.space(34)
    implicitHeight: implicitWidth
    radius: Style.cornerRadius
    color: Util.alpha(on ? omawarp.accent : omawarp.dim, on ? 0.16 : 0.12)
    border.width: hot ? Math.max(1, Style.hoverBorderWidth) : 0
    border.color: omawarp.accent

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: "\u{F0425}"
      color: power.on || power.hot ? omawarp.accent : omawarp.dim
      font.family: omawarp.fontFamily
      font.pixelSize: Style.font.heading
    }

    MouseArea {
      id: powerMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: power.hovered()
      onClicked: power.clicked()
    }

    PanelToolTip {
      visible: powerMouse.containsMouse
      fontFamily: omawarp.fontFamily
      text: power.tooltip
    }
  }

  component ValueRow: Item {
    id: valueRow
    property string label: ""
    property string value: ""
    property real fraction: 0
    property bool alarming: false
    width: parent ? parent.width : 0
    implicitHeight: Math.max(rowLabel.implicitHeight, rowValue.implicitHeight)

    Text {
      id: rowLabel
      width: parent.width * omawarp.labelColumnRatio
      // Anchored, not placed by x, so right-to-left layouts mirror it.
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: valueRow.label
      color: omawarp.foreground
      font.family: omawarp.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }

    Item {
      visible: valueRow.fraction > 0
      anchors.left: rowLabel.right
      anchors.right: rowValue.left
      anchors.rightMargin: Style.space(20)
      anchors.verticalCenter: parent.verticalCenter
      height: Math.max(Style.space(4), Math.round(Style.spacing.controlHeight * 0.14))

      Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: omawarp.track
      }

      Rectangle {
        height: parent.height
        radius: height / 2
        width: parent.width * valueRow.fraction
        color: omawarp.foreground
        Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
      }
    }

    Text {
      id: rowValue
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(implicitWidth, parent.width * (1 - omawarp.labelColumnRatio) - (valueRow.fraction > 0 ? Style.space(120) : 0))
      horizontalAlignment: Text.AlignRight
      textFormat: Text.PlainText
      text: valueRow.value
      color: valueRow.alarming ? omawarp.urgent : omawarp.dim
      font.family: omawarp.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }
  }

  component Tile: Rectangle {
    id: tile
    signal clicked()
    signal hovered()
    property string glyph: ""
    property string title: ""
    property string description: ""
    property bool on: false
    property bool hasCursor: false
    readonly property bool hot: hasCursor || tileMouse.containsMouse
    implicitHeight: tileBody.implicitHeight + Style.space(18)
    radius: Style.cornerRadius
    color: hot || on ? Util.alpha(omawarp.accent, hot ? 0.2 : 0.12) : Util.alpha(omawarp.foreground, 0.05)
    onHasCursorChanged: if (hasCursor) omawarp.ensureVisible(tile)

    Column {
      id: tileBody
      anchors.centerIn: parent
      width: parent.width - Style.space(8)
      spacing: Style.space(4)

      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        textFormat: Text.PlainText
        text: tile.glyph
        color: tile.on ? omawarp.accent : omawarp.dim
        font.family: omawarp.fontFamily
        font.pixelSize: Style.font.heading
      }

      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: tile.title
        color: tile.hot ? omawarp.accent : omawarp.foreground
        opacity: tile.on || tile.hot ? 1 : 0.7
        font.family: omawarp.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
        elide: Text.ElideRight
      }
    }

    MouseArea {
      id: tileMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: tile.hovered()
      onClicked: tile.clicked()
    }

    PanelToolTip {
      visible: tileMouse.containsMouse && tile.description !== ""
      fontFamily: omawarp.fontFamily
      text: tile.description
    }
  }
}
