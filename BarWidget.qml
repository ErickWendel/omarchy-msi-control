import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "erickwendel.msi-control"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string helper: "/usr/local/bin/msi-ec-control"
  readonly property string statsScript: Qt.resolvedUrl("stats.sh").toString().replace(/^file:\/\//, "")

  property bool popupOpen: false
  property bool loaded: false
  property string errorKey: ""
  // Latest readings from stats.sh, validated in parse().
  property var s: ({})
  property var procs: []

  readonly property bool ecMissing: s.missing === "1"
  readonly property bool coolerBoost: s.boost === "on"

  readonly property var profiles: ["performance", "balanced", "silent", "battery"]
  readonly property var icons: ({
    performance: "\u{F14DE}", balanced: "\u{F05D1}", silent: "\u{F1472}",
    battery: "\u{F032A}", custom: "\u{F0210}", unknown: "\u{F0210}"
  })

  readonly property string profile: {
    if (!loaded || ecMissing) return "unknown"
    if (s.shift === "turbo" && s.fan === "auto") return "performance"
    if (s.shift === "comfort" && s.fan === "auto") return "balanced"
    if (s.shift === "comfort" && s.fan === "silent") return "silent"
    if (s.shift === "eco" && s.fan === "auto") return "battery"
    return "custom"
  }

  readonly property color fg: Commons.Color.popups.text
  readonly property string fontFamily: root.bar ? root.bar.fontFamily : Style.font.family

  function close() { popupOpen = false }
  function refresh() { if (!readProc.running) readProc.running = true }
  function refreshPower() { if (!readProc.running && !powerProc.running) powerProc.running = true }

  // Total CPU package + GPU power, shown on the bar.
  readonly property real totalWatts: (n("cpu_uw") < 0 && n("gpu_w") < 0) ? -1
    : Math.max(0, n("cpu_uw")) / 1e6 + Math.max(0, n("gpu_w"))

  function n(key) { var v = Number(s[key]); return isFinite(v) ? v : -1 }
  function fmt(v, d) { v = Number(v); return !isFinite(v) || v < 0 ? "–" : Commons.I18n.formatNumber(Number(v.toFixed(d || 0)), d || 0) }
  // Size in GB, switching to TB from 1000 GB.
  function size(gbValue) {
    if (gbValue < 0) return "–"
    if (gbValue >= 1000) return strings.t("sizeTB").arg(fmt(gbValue / 1000, 1))
    return strings.t("sizeGB").arg(fmt(gbValue, gbValue < 100 ? 1 : 0))
  }
  function gb(kb) { return size(kb < 0 ? -1 : kb / 1048576) }

  // stats.sh output: key=value lines. Keys are fixed; values are trimmed and
  // checked against a narrow pattern before they reach the UI.
  function parse(text, merge) {
    var out = {}, list = []
    var lines = String(text || "").split("\n")
    var safe = /^[A-Za-z0-9 ._:+\-]*$/
    for (var i = 0; i < lines.length && i < 64; i++) {
      var eq = lines[i].indexOf("=")
      if (eq <= 0) continue
      var k = lines[i].slice(0, eq), v = lines[i].slice(eq + 1).trim().slice(0, 40)
      if (k === "proc") {
        var p = v.split("|")
        if (p.length === 3 && list.length < 3 && /^[A-Za-z0-9 ._:+\-]{1,40}$/.test(p[0]))
          list.push({ name: p[0], cpu: Number(p[1]) || 0, mem: Number(p[2]) || 0 })
      } else if (/^[a-z_]{1,16}$/.test(k) && safe.test(v)) {
        out[k] = v
      }
    }
    if (merge) {
      var m = Object.assign({}, s)
      for (var key in out) m[key] = out[key]
      s = m
    } else {
      s = out
      procs = list
    }
    loaded = true
  }

  function apply(args) {
    if (writeProc.running) return
    errorKey = ""
    writeProc.command = ["sudo", "-n", root.helper].concat(args)
    writeProc.running = true
  }

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: readProc
    command: ["sh", root.statsScript]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.parse(text) }
  }

  Process {
    id: powerProc
    command: ["sh", root.statsScript, "power"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.parse(text, true) }
  }

  Process {
    id: writeProc
    onExited: function(exitCode) {
      // sudo -n exits 1 when the rule or helper is missing; the helper uses 2/3.
      root.errorKey = exitCode === 0 ? "" : (exitCode === 1 ? "error.helper" : "error.failed")
      root.refresh()
    }
  }

  // Poll only while the card is open; otherwise read on start and after changes.
  Timer { interval: 2000; repeat: true; running: root.popupOpen; onTriggered: root.refresh() }
  // Bar label: cheap power-only read while the card is closed.
  Timer { interval: 5000; repeat: true; running: !root.popupOpen; onTriggered: root.refreshPower() }
  Component.onCompleted: refresh()
  onPopupOpenChanged: if (popupOpen) refresh()

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: (root.totalWatts >= 0 ? strings.t("watts").arg(root.fmt(root.totalWatts)) + " " : "")
      + (root.icons[root.profile] || root.icons.unknown)
    active: root.coolerBoost
    tooltipText: strings.t("tooltip").arg(strings.t("profile." + root.profile))
      + (root.totalWatts >= 0 ? "\n" + strings.t("tooltipPower").arg(root.fmt(root.totalWatts)) : "")
    onPressed: function(mouseButton) { root.popupOpen = !root.popupOpen }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(360))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(10)

      // Header
      Row {
        width: parent.width
        spacing: Style.space(12)

        Text {
          id: heroIcon
          textFormat: Text.PlainText
          text: root.icons[root.profile] || root.icons.unknown
          color: root.coolerBoost ? Commons.Color.urgent : Commons.Color.accent
          font.family: root.fontFamily
          font.pixelSize: Style.font.display
          anchors.verticalCenter: parent.verticalCenter
        }

        Column {
          width: Math.max(0, parent.width - heroIcon.implicitWidth - parent.spacing)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          Text {
            textFormat: Text.PlainText
            text: strings.t("title")
            color: root.fg
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
          }
          Text {
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.ecMissing ? strings.t("error.missing")
              : strings.t("subtitle").arg(strings.t("profile." + root.profile))
                  .arg(root.fmt(root.n("cores"))).arg(root.fmt(root.n("threads")))
                  .arg(root.fmt(root.n("load"), 2))
            color: root.fg
            opacity: 0.65
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }
      }

      // Profiles (2x2 so every label fits)
      Grid {
        id: profileGrid
        visible: !root.ecMissing
        width: parent.width
        columns: 2
        spacing: Style.space(4)

        Repeater {
          model: root.profiles
          delegate: Button {
            required property string modelData
            width: Math.floor((profileGrid.width - profileGrid.spacing) / 2)
            text: strings.t("profile." + modelData)
            iconText: root.icons[modelData]
            tooltipText: strings.t("hint." + modelData)
            selected: root.profile === modelData
            bordered: true
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            horizontalPadding: Style.space(4)
            verticalPadding: Style.space(4)
            foreground: root.fg
            onClicked: if (root.profile !== modelData) root.apply(["profile", modelData])
          }
        }
      }

      Text {
        visible: !root.ecMissing
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: strings.t("hint." + (root.profile === "unknown" ? "custom" : root.profile))
        color: root.fg
        opacity: 0.65
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }

      PanelSeparator { foreground: root.fg }

      // Power draw
      Row {
        width: parent.width
        spacing: Style.space(4)
        Repeater {
          model: [
            { label: "power.cpu", value: root.n("cpu_uw") < 0 ? -1 : root.n("cpu_uw") / 1e6, limit: -1 },
            { label: "power.gpu", value: root.n("gpu_w"), limit: root.n("gpu_limit") },
            { label: "power.total", value: (root.n("cpu_uw") < 0 && root.n("gpu_w") < 0) ? -1
                : Math.max(0, root.n("cpu_uw")) / 1e6 + Math.max(0, root.n("gpu_w")), limit: -1 }
          ]
          delegate: Column {
            required property var modelData
            width: Math.floor((parent.width - Style.space(8)) / 3)
            spacing: Style.space(2)
            Text {
              textFormat: Text.PlainText
              text: strings.t(modelData.label)
              color: root.fg
              opacity: 0.7
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
            Text {
              textFormat: Text.PlainText
              text: strings.t("watts").arg(root.fmt(modelData.value, modelData.value >= 0 && modelData.value < 10 ? 1 : 0))
              color: root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              visible: modelData.limit > 0
              textFormat: Text.PlainText
              text: strings.t("limit").arg(root.fmt(modelData.limit))
              color: root.fg
              opacity: 0.65
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }
      }

      PanelSeparator { foreground: root.fg }

      // Gauges
      MetricBar {
        label: strings.t("gauge.cpu").arg(root.fmt(root.n("cpu_t")))
        valueText: strings.t("percent").arg(root.fmt(root.n("cpu_pct")))
        fraction: Math.max(0, root.n("cpu_pct")) / 100
      }
      MetricBar {
        label: strings.t("gauge.dgpu").arg(root.s.gpu_name || "NVIDIA").arg(root.fmt(root.n("gpu_t")))
        valueText: strings.t("gpuValueMem").arg(root.fmt(root.n("gpu_clk"))).arg(root.fmt(root.n("gpu_load")))
          .arg(root.fmt(root.n("vram_used") / 1024, 1)).arg(root.fmt(root.n("vram_total") / 1024, 1))
        fraction: Math.max(0, root.n("gpu_load")) / 100
      }
      MetricBar {
        visible: root.n("igpu_pct") >= 0
        label: strings.t("gauge.igpu").arg(root.fmt(root.n("igpu_t")))
        valueText: strings.t("gpuValueMem").arg(root.fmt(root.n("igpu_clk"))).arg(root.fmt(root.n("igpu_pct")))
          .arg(root.fmt(root.n("igpu_vram_used") / 1073741824, 1)).arg(root.fmt(root.n("igpu_vram_total") / 1073741824, 1))
        fraction: Math.max(0, root.n("igpu_pct")) / 100
      }
      MetricBar {
        label: strings.t("gauge.memory")
        valueText: strings.t("usedOf").arg(root.gb(root.n("mem_used"))).arg(root.gb(root.n("mem_total")))
          .arg(root.fmt(100 * root.n("mem_used") / Math.max(1, root.n("mem_total"))))
        fraction: root.n("mem_used") / Math.max(1, root.n("mem_total"))
      }
      MetricBar {
        visible: root.n("swap_total") > 0
        label: strings.t("gauge.swap")
        valueText: strings.t("usedOf").arg(root.gb(root.n("swap_used"))).arg(root.gb(root.n("swap_total")))
          .arg(root.fmt(100 * root.n("swap_used") / Math.max(1, root.n("swap_total"))))
        fraction: root.n("swap_used") / Math.max(1, root.n("swap_total"))
      }
      MetricBar {
        label: strings.t("gauge.disk")
        valueText: strings.t("usedOf").arg(root.size(root.n("disk_used") / 1e9)).arg(root.size(root.n("disk_total") / 1e9))
          .arg(root.fmt(100 * root.n("disk_used") / Math.max(1, root.n("disk_total"))))
        fraction: root.n("disk_used") / Math.max(1, root.n("disk_total"))
        urgentAt: 0.9
      }
      MetricBar {
        visible: root.n("bat_pct") >= 0
        label: strings.t("gauge.battery").arg(root.s.bat_status || "")
        valueText: (root.n("bat_mw") > 0 ? strings.t("watts").arg(root.fmt(root.n("bat_mw") / 1000, 1)) + " · " : "")
          + strings.t("percent").arg(root.fmt(root.n("bat_pct")))
        fraction: Math.max(0, root.n("bat_pct")) / 100
        urgentAt: 0.2
        urgentBelow: true
      }

      PanelSeparator { foreground: root.fg; visible: root.procs.length > 0 }

      // Top processes
      Column {
        visible: root.procs.length > 0
        width: parent.width
        spacing: Style.space(6)

        PanelSectionHeader {
          text: strings.t("topProcs")
          foreground: root.fg
          fontFamily: root.fontFamily
        }

        Repeater {
          model: root.procs
          delegate: Item {
            required property var modelData
            width: column.width
            implicitHeight: procName.implicitHeight
            Text {
              id: procName
              anchors.left: parent.left
              anchors.right: procCpu.left
              anchors.rightMargin: Style.space(8)
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: modelData.name
              color: root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            Text {
              id: procCpu
              anchors.right: procMem.left
              anchors.rightMargin: Style.space(12)
              textFormat: Text.PlainText
              text: strings.t("procCpu").arg(root.fmt(modelData.cpu, 1))
              color: modelData.cpu >= 50 ? Commons.Color.urgent : root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            Text {
              id: procMem
              anchors.right: parent.right
              textFormat: Text.PlainText
              text: strings.t("procMem").arg(root.fmt(modelData.mem, 1))
              color: root.fg
              opacity: 0.65
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }
        }
      }

      PanelSeparator { foreground: root.fg; visible: !root.ecMissing }

      // Fans
      Row {
        visible: !root.ecMissing
        width: parent.width
        spacing: Style.space(4)
        Repeater {
          model: [
            { label: "fans.cpu", rpm: root.n("cpu_rpm"), pct: root.n("cpu_f") },
            { label: "fans.gpu", rpm: root.n("gpu_rpm"), pct: root.n("gpu_f") },
            { label: "fans.mode", mode: root.s.fan || "" }
          ]
          delegate: Column {
            required property var modelData
            width: Math.floor((parent.width - Style.space(8)) / 3)
            spacing: Style.space(2)
            Text {
              textFormat: Text.PlainText
              text: strings.t(modelData.label)
              color: root.fg
              opacity: 0.7
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
            Text {
              textFormat: Text.PlainText
              text: modelData.mode !== undefined
                ? (modelData.mode ? strings.t("fanMode." + modelData.mode) : "–")
                : strings.t("rpm").arg(root.fmt(modelData.rpm))
              color: root.coolerBoost && modelData.mode === undefined ? Commons.Color.urgent : root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              visible: modelData.mode === undefined && modelData.pct >= 0
              textFormat: Text.PlainText
              text: strings.t("fanPct").arg(root.fmt(modelData.pct))
              color: root.fg
              opacity: 0.65
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }
      }

      // Cooler Boost
      Item {
        visible: !root.ecMissing
        width: parent.width
        implicitHeight: Math.max(boostText.implicitHeight, boostSwitch.implicitHeight)

        Column {
          id: boostText
          anchors.left: parent.left
          anchors.right: boostSwitch.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)
          Text {
            textFormat: Text.PlainText
            text: strings.t("coolerBoost")
            color: root.fg
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }
          Text {
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: strings.t("coolerBoostHint")
            color: root.fg
            opacity: 0.65
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }

        ToggleSwitch {
          id: boostSwitch
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          trackHeight: Math.round(Style.font.body * 1.2)
          cursorPad: Style.space(3)
          checked: root.coolerBoost
          busy: writeProc.running
          foreground: root.fg
          onToggled: root.apply(["cooler-boost", root.coolerBoost ? "off" : "on"])
        }
      }

      Text {
        visible: root.errorKey !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: root.errorKey ? strings.t(root.errorKey) : ""
        color: Commons.Color.urgent
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }
  }

  // Label + value over a thin gauge.
  component MetricBar: Column {
    property string label: ""
    property string valueText: ""
    property real fraction: 0
    property real urgentAt: 0.85
    property bool urgentBelow: false
    readonly property bool hot: urgentBelow ? fraction <= urgentAt : fraction >= urgentAt

    width: parent ? parent.width : 0
    spacing: Style.space(4)

    Item {
      width: parent.width
      implicitHeight: Math.max(labelText.implicitHeight, valueLabel.implicitHeight)
      Text {
        id: labelText
        anchors.left: parent.left
        anchors.right: valueLabel.left
        anchors.rightMargin: Style.space(8)
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: label
        color: root.fg
        opacity: 0.7
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
      Text {
        id: valueLabel
        anchors.right: parent.right
        textFormat: Text.PlainText
        text: valueText
        color: hot ? Commons.Color.urgent : root.fg
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: hot
      }
    }

    Rectangle {
      id: track
      width: parent.width
      height: Style.space(6)
      radius: height / 2
      color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.12)

      Rectangle {
        anchors.left: parent.left
        height: parent.height
        radius: parent.radius
        color: hot ? Commons.Color.urgent : Commons.Color.accent
        width: Math.max(track.height, track.width * Math.max(0, Math.min(1, fraction)))
        Behavior on width { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }
      }
    }
  }
}
