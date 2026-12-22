import QtQuick
import qs.Commons
import qs.Commons as Commons

Item {
  id: body
  property var s: ({})
  property int maxRpm: 0

  width: implicitWidth
  implicitWidth: col.implicitWidth
  implicitHeight: col.implicitHeight

  function has(k) {
    var v = s[k]
    return v !== undefined && v !== "" && v !== "-"
  }
  function cell(k, unit) { return has(k) ? s[k] + unit : "–" }
  function fans() {
    var a = s.fan1, b = s.fan2
    if (a === undefined || a === "-") return "n/a"
    if (b === undefined || b === "-" || b === a) return a
    return a + "/" + b
  }
  function dot(k) { return s[k] === "on" ? "●" : "○" }
  function maxLabel() {
    if (maxRpm > 0) return " · máx " + maxRpm
    return " · máx " + (has("fan_max") ? s.fan_max : "Unknown")
  }

  component StatText: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }
  component HeadText: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.subtitle
    font.bold: true
  }

  Column {
    id: col
    width: body.width
    spacing: Style.space(8)

    Grid {
      columns: 4
      columnSpacing: Style.space(18)
      rowSpacing: Style.space(2)

      StatText { text: "\u00A0" }
      HeadText { text: "CPU" }
      HeadText { text: "iGPU " + body.dot("igpu_state") }
      HeadText { text: "dGPU " + body.dot("dgpu_state") }

      StatText { text: "Temp"; opacity: 0.6 }
      StatText { text: body.cell("cpu_temp", "°") }
      StatText { text: body.cell("igpu_temp", "°") }
      StatText { text: body.cell("dgpu_temp", "°") }

      StatText { text: "Watt"; opacity: 0.6 }
      StatText { text: body.cell("cpu_w", " W") }
      StatText { text: body.cell("igpu_w", " W") }
      StatText { text: body.cell("dgpu_w", " W") }

      StatText { text: "Freq"; opacity: 0.6 }
      StatText { text: body.cell("cpu_ghz", " GHz") }
      StatText { text: body.cell("igpu_mhz", " MHz") }
      StatText { text: body.cell("dgpu_mhz", " MHz") }
    }

    StatText { text: "󰘐 Fans  " + body.fans() + " RPM" + body.maxLabel() }
  }
}
