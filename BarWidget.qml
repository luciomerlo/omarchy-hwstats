import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "local.hwstats"

  property var s: ({})
  property bool popupOpen: false
  readonly property alias opened: root.popupOpen

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function open() { popupOpen = true }
  function close() { popupOpen = false }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function parse(data) {
    var out = {}
    String(data).trim().split(/\s+/).forEach(function(tok) {
      var eq = tok.indexOf("=")
      if (eq > 0) out[tok.substring(0, eq)] = tok.substring(eq + 1)
    })
    root.s = out
  }

  function has(k) {
    var v = root.s[k]
    return v !== undefined && v !== "" && v !== "-"
  }
  function val(k) { return root.has(k) ? root.s[k] : "–" }
  function tempText(k) { return root.has(k) ? root.s[k] + "°" : "–" }
  function gpuTempKey() {
    if (root.s.dgpu_state === "on" && root.has("dgpu_temp")) return "dgpu_temp"
    return "igpu_temp"
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.tempText("cpu_temp") + " " + root.tempText(root.gpuTempKey())
    tooltipText: strings.t("tooltip").arg(root.val("cpu_temp")).arg(root.val(root.gpuTempKey()))
    onPressed: function(b) {
      if (b === Qt.RightButton) root.bar.run("omarchy-launch-or-focus-tui btop")
      else root.popupOpen = !root.popupOpen
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(320))
    contentHeight: popup.fittedContentHeight(body.implicitHeight)

    HwStatsBody {
      id: body
      width: parent.width
      s: root.s
      maxRpm: Number(root.setting("maxRpm", 0))
    }
  }

  Process {
    id: proc
    running: true
    command: [Qt.resolvedUrl("stats.sh").toString().replace("file://", ""), String(root.setting("interval", 2)), String(root.setting("maxRpm", ""))]
    stdout: SplitParser { onRead: data => root.parse(data) }
    onExited: restart.start()
  }

  Timer { id: restart; interval: 5000; onTriggered: proc.running = true }
}
