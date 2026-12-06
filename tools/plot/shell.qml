import QtQuick
import Quickshell
import Quickshell.Io

// Live scrolling plot of the three hinge-sensor angles. Run: qs -p plot.qml
ShellRoot {
    id: root
    readonly property int periodMs: 20     // poll interval
    readonly property real spanS: 20       // seconds shown
    readonly property var colors: ["#ffb000", "#40c8ff", "#ff5fa8", "#7dff7a"]
    property string dir: ""
    property var labels: ["hinge", "screen", "keyboard", "scr−kbd"]
    property var cur: [0, 0, 0, 0]
    property var samples: []               // [t, hinge, screen, keyboard]

    Process {
        running: true
        command: ["sh", "-c", "for d in /sys/bus/iio/devices/iio:device*; do [ \"$(cat $d/name)\" = hinge ] && echo $d; done"]
        stdout: StdioCollector { onStreamFinished: root.dir = text.trim() }
    }
    FileView { id: f0; path: root.dir ? root.dir + "/in_angl0_raw" : ""; blockLoading: true }
    FileView { id: f1; path: root.dir ? root.dir + "/in_angl1_raw" : ""; blockLoading: true }
    FileView { id: f2; path: root.dir ? root.dir + "/in_angl2_raw" : ""; blockLoading: true }
    Timer {
        interval: root.periodMs; repeat: true; running: root.dir !== ""
        onTriggered: {
            f0.reload(); f1.reload(); f2.reload()
            const v = [parseFloat(f0.text()), parseFloat(f1.text()), parseFloat(f2.text())]
            if (v.some(isNaN)) return
            v.push(((v[1] - v[2]) % 360 + 360) % 360)   // screen - keyboard, wrapped to 0-360
            const t = Date.now() / 1000
            root.cur = v
            root.samples.push([t, v[0], v[1], v[2], v[3]])
            while (root.samples.length && root.samples[0][0] < t - root.spanS) root.samples.shift()
            canvas.requestPaint()
        }
    }

    FloatingWindow {
        title: "Hinge angles"
        onClosed: Qt.quit()      // otherwise the process keeps polling with no window
        implicitWidth: 900; implicitHeight: 480
        color: "#111418"
        Canvas {
            id: canvas
            anchors.fill: parent
            onPaint: {
                const ctx = getContext("2d"), W = width, H = height
                const L = 56, R = 16, T = 40, B = 30, pw = W - L - R, ph = H - T - B
                ctx.clearRect(0, 0, W, H)
                ctx.font = "12px monospace"
                const y = d => T + ph * (1 - d / 360)
                ctx.lineWidth = 1
                for (let d = 0; d <= 360; d += 45) {       // fixed 0-360 deg axis
                    ctx.strokeStyle = d % 90 ? "#1d2228" : "#2c333b"
                    ctx.beginPath(); ctx.moveTo(L, y(d)); ctx.lineTo(W - R, y(d)); ctx.stroke()
                    ctx.fillStyle = "#8a939e"; ctx.textAlign = "right"; ctx.fillText(d + "°", L - 8, y(d) + 4)
                }
                const now = Date.now() / 1000
                ctx.textAlign = "center"
                for (let s = 0; s <= root.spanS; s += 5)
                    ctx.fillText("-" + s + " s", W - R - pw * s / root.spanS, H - 10)
                ctx.lineWidth = 2
                for (let c = 0; c < 4; c++) {
                    ctx.strokeStyle = root.colors[c]; ctx.lineWidth = c === 3 ? 1.5 : 3; ctx.beginPath()
                    root.samples.forEach((s, i) => {
                        const x = W - R - pw * (now - s[0]) / root.spanS
                        if (i) ctx.lineTo(x, y(s[c + 1])); else ctx.moveTo(x, y(s[c + 1]))
                    })
                    ctx.stroke()
                    ctx.fillStyle = root.colors[c]; ctx.textAlign = "left"; ctx.font = "14px monospace"
                    ctx.fillText(root.labels[c] + " " + root.cur[c].toFixed(0) + "°", L + c * 170, 24)
                }
            }
        }
    }
}
