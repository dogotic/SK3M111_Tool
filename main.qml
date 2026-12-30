import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15

ApplicationWindow {
    visible: true
    width: 580
    height: 620
    minimumWidth: 480
    minimumHeight: 520
    title: "SK3M111 Viewer"

    // Default gate thresholds from reference Windows tool (values × 100 for integer precision)
    readonly property var trigDefaults: [4778, 4477, 3477, 3301, 2699, 2602, 2602, 2477,
                                         2477, 2477, 2477, 2398, 2398, 2301, 2301, 2301]
    readonly property var holdDefaults: [4602, 4301, 2602, 2477, 2477, 2301, 2301, 2176,
                                         2176, 2000, 2000, 2000, 2000, 2000, 2000, 2000]

    Connections {
        target: serialHandler
        function onThresholdsRead(trigs, holds) {
            for (var i = 0; i < 16; i++) {
                var item = gateRepeater.itemAt(i)
                if (item) {
                    item.trigValue = trigs[i]
                    item.holdValue = holds[i]
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        // ── Port selection ───────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Label { text: "Port:" }

            ComboBox {
                id: portCombo
                Layout.fillWidth: true
                model: serialHandler.availablePorts
                enabled: !serialHandler.connected
            }

            Button {
                text: "Refresh"
                enabled: !serialHandler.connected
                onClicked: serialHandler.refreshPorts()
            }

            Button {
                text: serialHandler.connected ? "Disconnect" : "Connect"
                enabled: serialHandler.connected || portCombo.count > 0
                highlighted: !serialHandler.connected
                onClicked: {
                    if (serialHandler.connected)
                        serialHandler.disconnectFromPort()
                    else
                        serialHandler.connectToPort(portCombo.currentText)
                }
            }
        }

        // ── Tab bar ──────────────────────────────────────────────────────
        TabBar {
            id: tabBar
            Layout.fillWidth: true

            TabButton { text: "Monitor" }
            TabButton { text: "Engineering" }
        }

        // ── Tab pages ────────────────────────────────────────────────────
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: tabBar.currentIndex

            // ══════════════════════════════════════════════════════════════
            // Tab 0: Monitor
            // ══════════════════════════════════════════════════════════════
            ColumnLayout {
                spacing: 6

                // ── Sensor configuration ─────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    enabled: serialHandler.connected

                    Label { text: "Max gate:" }

                    SpinBox {
                        id: maxGateBox
                        from: 1; to: 15; value: 8
                    }

                    Label {
                        text: "(" + (maxGateBox.value * 70).toFixed(0) + " cm)"
                        color: "#666666"
                    }

                    Item { Layout.fillWidth: true }

                    Label { text: "Absence:" }

                    SpinBox {
                        id: absenceBox
                        from: 0; to: 65535; value: 10
                    }

                    Label { text: "s" }

                    Button {
                        text: "Configure"
                        onClicked: serialHandler.sendConfig(maxGateBox.value, absenceBox.value)
                    }
                }

                // ── Mode + firmware ──────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    enabled: serialHandler.connected

                    Label { text: "Mode:" }

                    ComboBox {
                        id: modeCombo
                        model: ["Normal", "Report", "Debug"]
                    }

                    Button {
                        text: "Set Mode"
                        onClicked: serialHandler.setMode(modeCombo.currentIndex)
                    }

                    Item { Layout.fillWidth: true }

                    Button {
                        text: "Read Firmware"
                        onClicked: serialHandler.readFirmwareVersion()
                    }
                }

                // ── Radar fan display ────────────────────────────────────
                Canvas {
                    id: radarCanvas
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    readonly property int    maxG:    maxGateBox.value
                    readonly property double distM:   serialHandler.distanceM
                    readonly property bool   active:  serialHandler.isActive
                    readonly property bool   online:  serialHandler.connected
                    readonly property string rawData: serialHandler.receivedData

                    onMaxGChanged:    requestPaint()
                    onDistMChanged:   requestPaint()
                    onActiveChanged:  requestPaint()
                    onOnlineChanged:  requestPaint()
                    onWidthChanged:   requestPaint()
                    onHeightChanged:  requestPaint()

                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        if (width < 10 || height < 10) return

                        var cx      = width / 2
                        var sy      = 32
                        var availH  = height - sy - 24
                        var scale   = availH / (maxG * 0.70)
                        var startA  = Math.PI / 6
                        var endA    = 5 * Math.PI / 6

                        ctx.fillStyle = "#12121f"
                        ctx.fillRect(0, 0, width, height)

                        for (var g = maxG; g >= 1; g--) {
                            var r       = g * 0.70 * scale
                            var gateNear = (g - 1) * 0.70
                            var gateFar  = g * 0.70
                            var hit = active && distM >= 0 &&
                                      distM > gateNear && distM <= gateFar

                            if (hit) {
                                ctx.fillStyle = "rgba(76,175,80,0.90)"
                            } else if (active && distM >= 0 && g * 0.70 <= distM) {
                                ctx.fillStyle = "rgba(46,125,50,0.30)"
                            } else if (!active && online) {
                                ctx.fillStyle = g === maxG
                                    ? "rgba(198,40,40,0.45)"
                                    : "rgba(120,20,20,0.18)"
                            } else {
                                ctx.fillStyle = "rgba(40,40,80,0.55)"
                            }

                            ctx.beginPath()
                            ctx.moveTo(cx, sy)
                            ctx.arc(cx, sy, r, startA, endA)
                            ctx.closePath()
                            ctx.fill()
                        }

                        for (var g2 = 1; g2 <= maxG; g2++) {
                            var r2 = g2 * 0.70 * scale
                            ctx.strokeStyle = "rgba(100,120,200,0.40)"
                            ctx.lineWidth   = 1
                            ctx.setLineDash([4, 4])
                            ctx.beginPath()
                            ctx.arc(cx, sy, r2, startA, endA)
                            ctx.stroke()
                            ctx.setLineDash([])

                            var lx = cx + r2 * Math.cos(startA) + 4
                            var ly = sy + r2 * Math.sin(startA) + 3
                            ctx.fillStyle  = "rgba(160,180,230,0.75)"
                            ctx.font       = "10px sans-serif"
                            ctx.textAlign  = "left"
                            ctx.fillText((g2 * 0.70 * 100).toFixed(0) + " cm", lx, ly)
                        }

                        var outerR  = maxG * 0.70 * scale
                        var edgeCol = active ? "#4caf50" : (online ? "#ef5350" : "#5c6bc0")
                        ctx.strokeStyle = edgeCol
                        ctx.lineWidth   = 2
                        ctx.setLineDash([])

                        ctx.beginPath()
                        ctx.moveTo(cx, sy)
                        ctx.lineTo(cx + outerR * Math.cos(startA), sy + outerR * Math.sin(startA))
                        ctx.stroke()

                        ctx.beginPath()
                        ctx.moveTo(cx, sy)
                        ctx.lineTo(cx + outerR * Math.cos(endA), sy + outerR * Math.sin(endA))
                        ctx.stroke()

                        ctx.beginPath()
                        ctx.arc(cx, sy, outerR, startA, endA)
                        ctx.stroke()

                        if (active && distM >= 0 && distM < maxG * 0.70) {
                            var detR = distM * scale
                            ctx.strokeStyle = "#ffffff"
                            ctx.lineWidth   = 2
                            ctx.beginPath()
                            ctx.arc(cx, sy, detR, startA, endA)
                            ctx.stroke()
                        }

                        if (active && distM >= 0 && distM <= maxG * 0.70) {
                            var dotX = cx
                            var dotY = sy + distM * scale
                            var grd = ctx.createRadialGradient(dotX, dotY, 0, dotX, dotY, 22)
                            grd.addColorStop(0.0, "rgba(229,57,53,0.70)")
                            grd.addColorStop(1.0, "rgba(229,57,53,0.00)")
                            ctx.fillStyle = grd
                            ctx.beginPath()
                            ctx.arc(dotX, dotY, 22, 0, Math.PI * 2)
                            ctx.fill()

                            ctx.fillStyle = "#e53935"
                            ctx.beginPath()
                            ctx.arc(dotX, dotY, 10, 0, Math.PI * 2)
                            ctx.fill()

                            ctx.strokeStyle = "rgba(255,255,255,0.85)"
                            ctx.lineWidth   = 1.5
                            ctx.stroke()
                        }

                        ctx.strokeStyle = "rgba(180,180,210,0.55)"
                        ctx.lineWidth   = 1
                        ctx.beginPath()
                        ctx.moveTo(0, sy - 8)
                        ctx.lineTo(width, sy - 8)
                        ctx.stroke()

                        ctx.strokeStyle = "rgba(140,140,170,0.45)"
                        for (var hx = 0; hx < width + 16; hx += 12) {
                            ctx.beginPath()
                            ctx.moveTo(hx, sy - 8)
                            ctx.lineTo(hx - 10, sy - 18)
                            ctx.stroke()
                        }

                        ctx.fillStyle = "#1565c0"
                        ctx.fillRect(cx - 7, sy - 8, 14, 14)
                        ctx.strokeStyle = "#90caf9"
                        ctx.lineWidth   = 1
                        ctx.strokeRect(cx - 7, sy - 8, 14, 14)

                        ctx.fillStyle  = "rgba(144,202,249,0.80)"
                        ctx.font       = "9px sans-serif"
                        ctx.textAlign  = "center"
                        ctx.fillText("mmWave", cx, sy - 12)

                        var textY = sy + outerR * 0.50
                        var label = ""
                        if (!online)             label = "Disconnected"
                        else if (rawData === "") label = "Waiting…"
                        else if (!active)        label = "OFF"
                        else if (distM >= 0)     label = (distM * 100).toFixed(0) + " cm"
                        else                     label = rawData

                        ctx.font      = "bold 32px sans-serif"
                        ctx.textAlign = "center"
                        ctx.fillStyle = "rgba(0,0,0,0.65)"
                        ctx.fillText(label, cx + 1, textY + 1)
                        ctx.fillStyle = active  ? "#ffffff"
                                      : online  ? "#ef9a9a"
                                      :           "#78909c"
                        ctx.fillText(label, cx, textY)
                    }
                }
            } // Monitor tab

            // ══════════════════════════════════════════════════════════════
            // Tab 1: Engineering — per-gate Trigger / Hold thresholds
            // ══════════════════════════════════════════════════════════════
            ColumnLayout {
                id: engPanel
                spacing: 4

                // ── Header row ───────────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Label {
                        text: "Gate"
                        font.bold: true
                        Layout.preferredWidth: 38
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Label {
                        text: "Range"
                        font.bold: true
                        Layout.preferredWidth: 100
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Label {
                        text: "Trigger (dB)"
                        font.bold: true
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Label {
                        text: "Hold (dB)"
                        font.bold: true
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Label {
                        text: "Live (dB)"
                        font.bold: true
                        Layout.preferredWidth: 60
                        horizontalAlignment: Text.AlignHCenter
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#cccccc" }

                // ── Gate rows ────────────────────────────────────────────
                ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: availableWidth

                    ColumnLayout {
                        width: parent.width
                        spacing: 2

                        Repeater {
                            id: gateRepeater
                            model: 16

                            delegate: RowLayout {
                                property int gate: index
                                property alias trigValue: trigSpin.value
                                property alias holdValue: holdSpin.value
                                readonly property real liveRaw: (serialHandler.gateEnergies.length > index)
                                                                ? serialHandler.gateEnergies[index] : 0
                                readonly property real liveDb:  liveRaw > 0
                                                                ? (10 * Math.log(liveRaw) / Math.LN10) : 0

                                Layout.fillWidth: true
                                spacing: 0

                                // Highlight active gates (within maxGateBox range)
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    color: index <= maxGateBox.value
                                           ? (index % 2 === 0 ? "#f0f4ff" : "#e8eeff")
                                           : (index % 2 === 0 ? "#f8f8f8" : "#f0f0f0")

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 4
                                        anchors.rightMargin: 4
                                        spacing: 0

                                        Label {
                                            text: index
                                            Layout.preferredWidth: 34
                                            horizontalAlignment: Text.AlignHCenter
                                            font.bold: index <= maxGateBox.value
                                            color: index <= maxGateBox.value ? "#1a237e" : "#888888"
                                        }
                                        Label {
                                            text: (index * 70) + "–" + ((index + 1) * 70) + " cm"
                                            Layout.preferredWidth: 96
                                            horizontalAlignment: Text.AlignHCenter
                                            font.pixelSize: 11
                                            color: index <= maxGateBox.value ? "#333333" : "#aaaaaa"
                                        }

                                        SpinBox {
                                            id: trigSpin
                                            Layout.fillWidth: true
                                            from: 0; to: 10000; stepSize: 10
                                            value: trigDefaults[index]
                                            editable: true

                                            textFromValue: function(v, locale) {
                                                return (v / 100).toFixed(2)
                                            }
                                            valueFromText: function(t, locale) {
                                                return Math.round(parseFloat(t) * 100)
                                            }
                                            validator: RegularExpressionValidator {
                                                regularExpression: /[0-9]+\.?[0-9]*/
                                            }
                                        }

                                        SpinBox {
                                            id: holdSpin
                                            Layout.fillWidth: true
                                            from: 0; to: 10000; stepSize: 10
                                            value: holdDefaults[index]
                                            editable: true

                                            textFromValue: function(v, locale) {
                                                return (v / 100).toFixed(2)
                                            }
                                            valueFromText: function(t, locale) {
                                                return Math.round(parseFloat(t) * 100)
                                            }
                                            validator: RegularExpressionValidator {
                                                regularExpression: /[0-9]+\.?[0-9]*/
                                            }
                                        }

                                        Label {
                                            Layout.preferredWidth: 56
                                            horizontalAlignment: Text.AlignHCenter
                                            font.pixelSize: 11
                                            font.bold: liveRaw > 0
                                            text: liveRaw > 0 ? liveDb.toFixed(1) : "—"
                                            color: liveRaw === 0  ? "#aaaaaa"
                                                 : liveDb >= trigSpin.value / 100 ? "#ef5350"
                                                 : liveDb >= holdSpin.value / 100 ? "#ffa726"
                                                 : "#4caf50"
                                        }
                                    }
                                }
                            }
                        } // Repeater
                    }
                } // ScrollView

                // ── Live energy chart ────────────────────────────────────
                Canvas {
                    id: energyChart
                    Layout.fillWidth: true
                    height: 110

                    readonly property var energies: serialHandler.gateEnergies

                    onEnergiesChanged: requestPaint()
                    onWidthChanged:    requestPaint()

                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)

                        // Background
                        ctx.fillStyle = "#1a1a2e"
                        ctx.fillRect(0, 0, width, height)

                        var maxDb  = 50          // uint16 max → ~48.2 dB
                        var padL   = 28          // left margin for Y axis labels
                        var padB   = 16          // bottom for gate numbers
                        var chartW = width - padL - 4
                        var chartH = height - padB - 4

                        // Y grid + labels (every 10 dB)
                        ctx.font = "9px sans-serif"
                        ctx.textAlign = "right"
                        for (var db = 0; db <= maxDb; db += 10) {
                            var gy = chartH - (db / maxDb) * chartH + 4
                            ctx.strokeStyle = "rgba(255,255,255,0.12)"
                            ctx.lineWidth = 1
                            ctx.setLineDash([2, 3])
                            ctx.beginPath()
                            ctx.moveTo(padL, gy)
                            ctx.lineTo(width - 4, gy)
                            ctx.stroke()
                            ctx.setLineDash([])
                            ctx.fillStyle = "rgba(200,200,220,0.7)"
                            ctx.fillText(db, padL - 2, gy + 3)
                        }

                        if (!energies || energies.length === 0) {
                            ctx.fillStyle = "rgba(150,150,170,0.5)"
                            ctx.font = "11px sans-serif"
                            ctx.textAlign = "center"
                            ctx.fillText("Switch to Report Mode to see live energies", width/2, height/2)
                            return
                        }

                        var slotW = chartW / 16
                        var barW  = Math.max(2, slotW - 3)

                        for (var g = 0; g < 16; g++) {
                            var raw   = energies[g]
                            var eDb   = raw > 0 ? (10 * Math.log(raw) / Math.LN10) : 0
                            eDb = Math.min(eDb, maxDb)

                            var x     = padL + g * slotW + (slotW - barW) / 2
                            var barH  = (eDb / maxDb) * chartH
                            var by    = chartH - barH + 4

                            // Energy bar
                            var item  = gateRepeater.itemAt(g)
                            var tDb   = item ? (item.trigValue / 100.0) : 999
                            var hDb   = item ? (item.holdValue / 100.0) : 999
                            ctx.fillStyle = eDb >= tDb ? "#ef5350"
                                          : eDb >= hDb ? "#ffa726"
                                          :              "#42a5f5"
                            ctx.fillRect(x, by, barW, barH)

                            // Trigger threshold tick (yellow)
                            if (item && tDb <= maxDb) {
                                var ty = chartH - (tDb / maxDb) * chartH + 4
                                ctx.strokeStyle = "#ffeb3b"
                                ctx.lineWidth = 1.5
                                ctx.setLineDash([])
                                ctx.beginPath()
                                ctx.moveTo(x - 1, ty)
                                ctx.lineTo(x + barW + 1, ty)
                                ctx.stroke()
                            }

                            // Hold threshold tick (green)
                            if (item && hDb <= maxDb) {
                                var hy = chartH - (hDb / maxDb) * chartH + 4
                                ctx.strokeStyle = "#66bb6a"
                                ctx.lineWidth = 1.5
                                ctx.beginPath()
                                ctx.moveTo(x - 1, hy)
                                ctx.lineTo(x + barW + 1, hy)
                                ctx.stroke()
                            }

                            // Gate number
                            ctx.fillStyle = "rgba(180,180,220,0.8)"
                            ctx.font = "9px sans-serif"
                            ctx.textAlign = "center"
                            ctx.fillText(g, x + barW / 2, height - 3)
                        }

                        // Legend
                        ctx.font = "9px sans-serif"
                        ctx.textAlign = "left"
                        var lx = padL + 4, ly = 13
                        ctx.fillStyle = "#42a5f5"; ctx.fillRect(lx, ly - 7, 10, 7)
                        ctx.fillStyle = "#ddd"; ctx.fillText("Energy", lx + 13, ly)
                        lx += 60
                        ctx.strokeStyle = "#ffeb3b"; ctx.lineWidth = 1.5
                        ctx.beginPath(); ctx.moveTo(lx, ly - 3); ctx.lineTo(lx + 10, ly - 3); ctx.stroke()
                        ctx.fillStyle = "#ddd"; ctx.fillText("Trigger", lx + 13, ly)
                        lx += 60
                        ctx.strokeStyle = "#66bb6a"
                        ctx.beginPath(); ctx.moveTo(lx, ly - 3); ctx.lineTo(lx + 10, ly - 3); ctx.stroke()
                        ctx.fillStyle = "#ddd"; ctx.fillText("Hold", lx + 13, ly)
                    }
                }

                // ── Send button ──────────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Label {
                        text: "Active gates highlighted (0–" + maxGateBox.value + ")"
                        font.pixelSize: 11
                        color: "#666666"
                        Layout.fillWidth: true
                    }

                    Button {
                        text: "Read from Device"
                        enabled: serialHandler.connected
                        onClicked: serialHandler.readThresholds()
                    }

                    Button {
                        text: "Send All Thresholds"
                        enabled: serialHandler.connected
                        highlighted: true
                        onClicked: {
                            var trigs = []
                            var holds = []
                            for (var i = 0; i < 16; i++) {
                                var item = gateRepeater.itemAt(i)
                                trigs.push(item.trigValue)
                                holds.push(item.holdValue)
                            }
                            serialHandler.sendThresholds(trigs, holds)
                        }
                    }
                }
            } // Engineering tab
        } // StackLayout

        // ── Status bar ───────────────────────────────────────────────────
        Label {
            Layout.fillWidth: true
            text: serialHandler.statusMessage
            font.pixelSize: 11
            color: serialHandler.connected ? "#2e7d32" : "#888888"
            elide: Text.ElideRight
        }
    }
}
