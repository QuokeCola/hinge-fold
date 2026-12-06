import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Omarchy shell service plugin: folds the screen picture as the laptop lid closes.
Item {
    id: root
    width: 0
    height: 0
    visible: false

    property var shell: null

    // ---- tuning ----
    readonly property real threshold: 20    // deg the lid must close from rest before the fold engages
    readonly property real kbdTol: 5        // keyboard half may move this much (deg) within kbdWinMs and still count as stationary
    readonly property int  kbdWinMs: 500
    readonly property int  idlePollMs: 100  // sensor poll while nothing is moving
    readonly property int  activePollMs: 16 // sensor poll once the lid is halfway to the threshold, or the fold is showing
    readonly property real stillDeg: 2      // movement smaller than this counts as "still"
    readonly property int  stillMs: 2000    // still this long -> current angle becomes the new rest
    readonly property real eyeDist: 2.6     // eye distance in screen heights (~0.5 m on a 14")
    readonly property real blurK: 0.11
    readonly property real shadeK: 2.2
    readonly property real stiffness: 260   // spring, critically damped
    // easter egg: wiggle the lid to "break" the panel
    readonly property int  wiggles: 5       // back-and-forth cycles in a row
    readonly property real swingDeg: 4      // min size of each swing
    readonly property int  swingMs: 1500    // max time between direction changes
    readonly property int  crackMs: 10000   // how long the damage stays
    readonly property string builtin: "eDP-1"

    // Scripted demo without touching the lid:  omarchy-shell quokecola.hinge-fold demo fold|crack|off
    readonly property bool sim: simMode === "1" || simMode === "2"
    property string simMode: ""
    IpcHandler {
        target: "quokecola.hinge-fold"
        function demo(mode: string): void {
            root.simMode = ""; root.simAngle = 109
            root.primed = false; root.engaged = false; root.target = 0; root.kbdHist = []
            root.simMode = mode === "fold" ? "1" : mode === "crack" ? "2" : ""
        }
    }
    property string sensorPath: ""
    property real angle: 110       // deg, raw from sensor (or sim)
    property real rest: 110        // deg, where the lid last settled
    property real lastMoveAngle: 110
    property real lastMoveTime: 0
    property bool primed: false
    property bool engaged: false
    property real restScreen: 290  // screen-half angle at rest
    property var kbdHist: []       // [ms, keyboard angle] over the last kbdWinMs
    property bool wasStable: false
    property real lastScreen: 290
    property bool active: false
    property int wigDir: 0
    property real wigExt: 110
    property real wigLast: 0
    property int wigCount: 0
    property bool cracked: false
    property real crackSeed: 0

    function wiggle(a, now) {
        if (wigDir === 0) { wigDir = -1; wigExt = a; return }
        if ((a - wigExt) * wigDir > 0) { wigExt = a; return }
        if (Math.abs(a - wigExt) < swingDeg) return
        wigCount = (now - wigLast < swingMs) ? wigCount + 1 : 1   // a direction change
        wigLast = now; wigDir = -wigDir; wigExt = a
        if (wigCount >= 2 * wiggles && !cracked) { wigCount = 0; crackSeed = Math.random() * 100; cracked = true }
    }
    Timer { interval: root.crackMs; running: root.cracked; onTriggered: root.cracked = false }
    property real target: 0        // deg of fold wanted
    property real tilt: 0          // deg of fold shown (spring-smoothed)
    property real vel: 0
    readonly property bool armed: target > 0 || tilt > 0.05

    function feed(a, scr, kbd) {
        const now = Date.now()
        active = armed || (primed && rest - a > threshold / 2)   // poll fast only once the lid is well on its way
        // The angles are gravity-referenced, so shaking or carrying the laptop fakes hinge motion.
        // Only trust readings while the keyboard half has been stationary.
        kbdHist.push([now, kbd])
        while (kbdHist[0][0] < now - kbdWinMs) kbdHist.shift()
        const ks = kbdHist.map(e => e[1])
        const stable = Math.max(...ks) - Math.min(...ks) <= kbdTol && now - kbdHist[0][0] >= 0.6 * kbdWinMs
        if (!stable) { wasStable = false; wigCount = 0; wigDir = 0; engaged = false; target = 0; return }   // laptop is being moved: drop the fold
        if (!primed || (!wasStable && !engaged)) {     // first reading, or the laptop was just put down
            if (!primed) console.log("hinge-fold: first reading", a, "deg")
            primed = true; rest = a; restScreen = scr; lastMoveAngle = a; lastMoveTime = now
        }
        wasStable = true
        angle = a; lastScreen = scr
        wiggle(a, now)
        if (Math.abs(a - lastMoveAngle) >= stillDeg) { lastMoveAngle = a; lastMoveTime = now }
        if (a > rest || now - lastMoveTime > stillMs) { rest = a; restScreen = scr }
        const d = rest - a
        const dScr = Math.abs(((scr - restScreen + 540) % 360) - 180)
        if (d > threshold && dScr > threshold) engaged = true   // hinge AND screen moved past the threshold
        else if (d <= 0) engaged = false                        // back at rest (reopened, or rest relaxed to here)
        target = engaged ? Math.max(0, d) : 0
    }

    // Any keyboard, mouse or touchpad input ends the fold: the user is working, not closing the lid.
    function exitFold() {
        if (!engaged && target <= 0) return
        rest = angle; restScreen = lastScreen       // current angle becomes the new rest, so it does not re-engage
        engaged = false; target = 0
    }
    IdleMonitor {
        enabled: root.engaged
        timeout: 0.3                 // seconds without input before we start listening for the next one
        respectInhibitors: false     // a playing video must not hide input from us
        onIsIdleChanged: if (!isIdle) root.exitFold()
    }

    Process {
        running: !root.sim
        command: ["sh", "-c", "for d in /sys/bus/iio/devices/iio:device*; do [ \"$(cat $d/name)\" = hinge ] && echo $d; done"]
        stdout: StdioCollector { onStreamFinished: root.sensorPath = text.trim() }
    }
    FileView { id: fHinge; path: root.sensorPath ? root.sensorPath + "/in_angl0_raw" : ""; blockLoading: true }
    FileView { id: fScreen; path: root.sensorPath ? root.sensorPath + "/in_angl1_raw" : ""; blockLoading: true }
    FileView { id: fKbd; path: root.sensorPath ? root.sensorPath + "/in_angl2_raw" : ""; blockLoading: true }
    Timer {
        interval: root.active ? root.activePollMs : root.idlePollMs; repeat: true; running: !root.sim && root.sensorPath !== ""
        onTriggered: {
            fHinge.reload(); fScreen.reload(); fKbd.reload()
            const a = parseFloat(fHinge.text()), sc = parseFloat(fScreen.text()), k = parseFloat(fKbd.text())
            if (!isNaN(a) && !isNaN(sc) && !isNaN(k)) root.feed(a, sc, k)
        }
    }

    // scripted close/reopen for testing without touching the lid
    property real simAngle: 109
    onSimAngleChanged: if (sim) feed(simAngle, simAngle + 178, 178)
    Timer { interval: 16; repeat: true; running: root.sim; onTriggered: root.feed(root.simAngle, root.simAngle + 178, 178) }
    SequentialAnimation on simAngle {
        running: root.simMode === "1"; loops: 2
        onFinished: root.simMode = ""
        PauseAnimation { duration: 1000 }
        NumberAnimation { to: 45; duration: 1800; easing.type: Easing.InOutSine }
        PauseAnimation { duration: 700 }
        NumberAnimation { to: 109; duration: 1800; easing.type: Easing.InOutSine }
        PauseAnimation { duration: 2500 }
    }

    SequentialAnimation on simAngle {   // HINGE_SIM=2: scripted wiggle
        running: root.simMode === "2"; loops: 8
        onFinished: root.simMode = ""
        NumberAnimation { to: 101; duration: 220 }
        NumberAnimation { to: 109; duration: 220 }
    }

    FrameAnimation {
        running: root.armed || Math.abs(root.vel) > 0.01
        onTriggered: {
            const dt = Math.min(frameTime, 0.05)
            const k = root.stiffness, c = 2 * Math.sqrt(k)
            root.vel += (k * (root.target - root.tilt) - c * root.vel) * dt
            root.tilt = Math.max(0, root.tilt + root.vel * dt)
        }
    }

    Variants {
        model: Quickshell.screens.filter(s => s.name === root.builtin)
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "hinge-fold"
            color: "transparent"
            visible: root.armed || root.cracked   // map only while drawing: a fresh map lands above the dock and other overlay layers
            mask: Region {}          // click-through

            Loader {
                anchors.fill: parent
                active: root.armed   // fresh capture every time the fold starts
                sourceComponent: Item {
                    ScreencopyView {
                        id: shot
                        anchors.fill: parent
                        captureSource: win.screen
                        live: !hasContent   // stream until the first frame lands, then freeze
                        paintCursor: false
                    }
                    ShaderEffectSource {
                        id: tex
                        sourceItem: shot
                        hideSource: true
                        mipmap: true
                        smooth: true
                        textureSize: Qt.size(win.screen.width * win.screen.devicePixelRatio, win.screen.height * win.screen.devicePixelRatio)
                    }
                    ShaderEffect {
                        anchors.fill: parent
                        visible: shot.hasContent && root.tilt > 0.02
                        property var source: tex
                        property real tilt: root.tilt * Math.PI / 180
                        property real aspect: width / height
                        property real eye: root.eyeDist
                        property real blurK: root.blurK
                        property real shadeK: root.shadeK
                        property real heightPx: tex.textureSize.height
                        fragmentShader: Qt.resolvedUrl("fold.frag.qsb")
                    }
                }
            }

            Loader {
                anchors.fill: parent
                active: root.cracked      // appears and disappears instantly
                sourceComponent: ShaderEffect {
                    property real grow: 1
                    property real seed: root.crackSeed
                    property real time: 0
                    property real aspect: width / height
                    property real widthPx: width * win.screen.devicePixelRatio
                    property real heightPx: height * win.screen.devicePixelRatio
                    fragmentShader: Qt.resolvedUrl("crack.frag.qsb")
                }
            }
        }
    }
}
