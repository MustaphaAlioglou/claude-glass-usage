import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support
import "components"

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    property var info: ({ ok: false })
    property bool loading: false
    property string lastError: ""   // set when a refresh failed but older data is still shown
    readonly property string scriptPath: Qt.resolvedUrl("../code/usage.py").toString().replace("file://", "")
    readonly property color claudeOrange: "#D97757"
    // Like macOS: accents go monochrome (white) in glass, full colour in solid.
    readonly property color accent: colors.isGlass ? colors.foreground : claudeOrange

    function levelColor(p) {
        var m = info.meter || { warning: 75, critical: 90 }
        if (p >= m.critical) return colors.accentRed
        if (p >= m.warning) return colors.actionOrange
        return accent
    }
    function kTokens(n) { return n >= 1000000 ? (n / 1000000).toFixed(1) + "M" : Math.round(n / 1000) + "k" }
    function refresh() {
        if (loading) return
        loading = true
        runner.connectSource("python3 '" + scriptPath + "'")
    }

    P5Support.DataSource {
        id: runner
        engine: "executable"
        onNewData: function(source, data) {
            disconnectSource(source)
            var next
            try { next = JSON.parse(data.stdout) }
            catch (e) { next = { ok: false, error: i18n("Could not read usage") } }
            // Keep the last good numbers through a failed refresh (e.g. Wi-Fi not up yet after wake).
            if (!next.ok && root.info.ok) {
                root.lastError = next.error || i18n("Could not read usage")
            } else {
                root.info = next
                root.lastError = ""
            }
            root.loading = false
        }
    }

    Timer {
        interval: Math.max(30, plasmoid.configuration.refreshSeconds) * 1000
        running: true; repeat: true; triggeredOnStart: true
        onTriggered: root.refresh()
    }

    WidgetActions { id: commonActions }
    PlasmaCore.Action {
        id: refreshAction
        text: i18n("Refresh")
        icon.name: "view-refresh"
        onTriggered: root.refresh()
    }
    PlasmaCore.Action {
        id: openUsageAction
        text: i18n("Open usage page")
        icon.name: "internet-web-browser"
        onTriggered: Qt.openUrlExternally("https://claude.ai/settings/usage")
    }
    Plasmoid.contextualActions: [refreshAction, openUsageAction].concat(commonActions.list)

    MacOSColors {
        id: colors
        styleMode: plasmoid.configuration.styleMode
        autoStyle: plasmoid.configuration.autoStyle
        appearance: plasmoid.configuration.appearance
    }


    // ── Small pieces ─────────────────────────────────────────────────
    component Label: Text {
        color: colors.foreground
        font.family: Kirigami.Theme.defaultFont.family
        elide: Text.ElideRight
    }

    component Ring: Item {
        id: ring
        property real percent: 0
        property string title
        property string caption
        property real fs: 12
        property real size: fs * 6.2   // dial diameter; grows to use spare height
        implicitWidth: size + fs * 0.2
        implicitHeight: size + fs * 2.2

        Item {
            id: dial
            width: ring.size; height: width
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property real lw: width * 0.1

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Qt.rgba(colors.foreground.r, colors.foreground.g, colors.foreground.b, 0.14)
                    strokeWidth: dial.lw; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: dial.width / 2; centerY: dial.height / 2
                        radiusX: (dial.width - dial.lw) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    strokeColor: root.levelColor(ring.percent)
                    strokeWidth: dial.lw; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: dial.width / 2; centerY: dial.height / 2
                        radiusX: (dial.width - dial.lw) / 2; radiusY: radiusX; startAngle: -90
                        sweepAngle: 3.6 * Math.max(0.5, Math.min(100, ring.percent))
                        Behavior on sweepAngle { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } } }
                }
            }
            Column {
                anchors.centerIn: parent
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: i18nc("percentage", "%1%", Math.round(ring.percent))
                    color: colors.foreground
                    font.family: Kirigami.Theme.defaultFont.family; font.pixelSize: ring.size * 0.25; font.weight: Font.DemiBold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: ring.title
                    color: colors.foreground; opacity: 0.6
                    font.family: Kirigami.Theme.defaultFont.family; font.pixelSize: ring.size * 0.13
                }
            }
        }
        Text {
            anchors.top: dial.bottom; anchors.topMargin: ring.fs * 0.4
            anchors.horizontalCenter: parent.horizontalCenter
            text: ring.caption
            color: colors.foreground; opacity: 0.7
            font.family: Kirigami.Theme.defaultFont.family; font.pixelSize: ring.fs * 0.85
        }
    }

    component Bar: ColumnLayout {
        id: bar
        property string title
        property string detail
        property real percent: 0
        property real fs: 12
        spacing: fs * 0.25
        RowLayout {
            Layout.fillWidth: true
            Label { text: bar.title; font.pixelSize: bar.fs; font.weight: Font.Medium; Layout.fillWidth: true }
            Label { text: bar.detail; font.pixelSize: bar.fs * 0.85; opacity: 0.6 }
        }
        Rectangle {
            Layout.fillWidth: true
            height: bar.fs * 0.45; radius: height / 2
            color: Qt.rgba(colors.foreground.r, colors.foreground.g, colors.foreground.b, 0.14)
            Rectangle {
                width: Math.max(parent.height, parent.width * Math.min(bar.percent, 100) / 100)
                height: parent.height; radius: parent.radius
                color: root.levelColor(bar.percent)
                Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
            }
        }
    }

    // ── Widget ───────────────────────────────────────────────────────
    fullRepresentation: Item {
        id: full
        Layout.preferredWidth:  full.width  > 0 ? full.width  : 340
        Layout.preferredHeight: full.height > 0 ? full.height : 380
        Layout.minimumWidth: 170
        Layout.minimumHeight: 170

        readonly property real side: Math.min(width, height)
        // The full layout is ~25 text-lines tall and ~20 wide; the small one ~14 tall and ~13 wide.
        // Fit the text size to both sides so nothing spills at any aspect ratio.
        readonly property bool isSmall: height < 300 || width < 260
        readonly property real fs: Math.max(8, Math.min(20, Math.floor(isSmall
                                       ? Math.min(height * 0.056, width * 0.062)
                                       : Math.min(height * 0.033, width * 0.042))))
        readonly property var ctx: root.info.context

        StyleFade { styleColors: colors; duration: plasmoid.configuration.styleFadeMs }

        LiquidGlass {
            anchors.fill: parent
            radius: plasmoid.configuration.cornerRadius
            roundness: plasmoid.configuration.roundnessX10 / 10
            refractThickness: plasmoid.configuration.refractThickness
            refractIOR: plasmoid.configuration.refractIORx100 / 100
            refractScale: plasmoid.configuration.refractScale
            tint: colors.glassTint
            tintAlpha: plasmoid.configuration.tintAlphaPct / 100
            chromaStrength: plasmoid.configuration.chromaStrengthPct / 100
            specStrength: plasmoid.configuration.specStrengthPct / 100
            blurRadius: plasmoid.configuration.blurRadiusPx
            blurAlgorithm: plasmoid.configuration.blurAlgorithm
            realtimeRefraction: plasmoid.configuration.realtimeRefraction
            fallbackOpacity: colors.glassFallbackOpacity
            solidMode: colors.isSolid
            solidColor: colors.solidBackground
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Math.round(full.side * 0.07)
            spacing: full.fs * 0.7

            // Header: logo, name, plan, refresh
            RowLayout {
                Layout.fillWidth: true
                spacing: full.fs * 0.5
                Text {
                    text: "✳"
                    color: root.accent
                    font.pixelSize: full.fs * 2
                }
                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    RowLayout {
                        spacing: full.fs * 0.4
                        Label { text: "Claude"; font.pixelSize: full.fs * 1.3; font.weight: Font.DemiBold }
                        Rectangle {
                            visible: !!root.info.plan
                            radius: height / 2
                            color: root.accent
                            implicitWidth: planText.implicitWidth + full.fs * 0.9
                            implicitHeight: planText.implicitHeight + full.fs * 0.2
                            Text {
                                id: planText
                                anchors.centerIn: parent
                                text: root.info.plan || ""
                                color: colors.isGlass ? colors.solidBackground : "white"
                                font.family: Kirigami.Theme.defaultFont.family; font.pixelSize: full.fs * 0.75; font.weight: Font.Bold
                            }
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        visible: plasmoid.configuration.showEmail && !!root.info.email
                        text: root.info.email || ""
                        font.pixelSize: full.fs * 0.85
                        opacity: 0.6
                    }
                }
                Item { Layout.fillWidth: true }  // keeps the button right when the email is hidden
                // Refresh button
                Rectangle {
                    implicitWidth: full.fs * 2.4; implicitHeight: implicitWidth
                    radius: width / 2
                    color: Qt.rgba(colors.cardBackground.r, colors.cardBackground.g, colors.cardBackground.b,
                                   refreshMouse.pressed ? colors.cardPressOpacity
                                   : refreshMouse.containsMouse ? colors.cardHoverOpacity : colors.cardBackgroundOpacity)
                    Accessible.role: Accessible.Button
                    Accessible.name: i18n("Refresh")
                    Kirigami.Icon {
                        id: refreshIcon
                        anchors.centerIn: parent
                        width: parent.width * 0.55; height: width
                        source: "view-refresh"
                        color: colors.foreground
                        isMask: true
                        RotationAnimator on rotation {
                            from: 0; to: 360; duration: 800
                            loops: Animation.Infinite
                            running: root.loading
                            onRunningChanged: if (!running) refreshIcon.rotation = 0
                        }
                    }
                    MouseArea {
                        id: refreshMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.refresh()
                    }
                }
            }

            // Session + weekly rings
            RowLayout {
                id: ringsRow
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: full.fs * 8.4
                visible: root.info.ok === true
                readonly property real ringSize: Math.max(full.fs * 6.2,
                    Math.min(height - full.fs * 2.2, width / 2.4, full.fs * 11))
                Item { Layout.fillWidth: true }
                Ring {
                    fs: full.fs
                    size: ringsRow.ringSize
                    percent: root.info.session ? root.info.session.percent : 0
                    title: i18n("Session")
                    caption: root.info.session ? i18n("resets in %1", root.info.session.resets_in) : ""
                }
                Item { Layout.fillWidth: true }
                Ring {
                    fs: full.fs
                    size: ringsRow.ringSize
                    percent: root.info.weekly ? root.info.weekly.percent : 0
                    title: i18n("Weekly")
                    caption: root.info.weekly ? i18n("%1 h left", Math.round(root.info.weekly.hours_left)) : ""
                }
                Item { Layout.fillWidth: true }
            }

            // Weekly pace
            Label {
                Layout.fillWidth: true
                visible: !full.isSmall && root.info.ok === true && root.info.pace !== null && root.info.pace !== undefined
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: full.fs * 0.85
                opacity: 0.75
                text: !root.info.weekly ? "" : root.info.pace > 5
                      ? i18n("⚠ %1% ahead of pace · resets %2", root.info.pace, root.info.weekly.resets_at_local)
                      : root.info.pace < -5
                      ? i18n("✓ %1% under pace · resets %2", -root.info.pace, root.info.weekly.resets_at_local)
                      : i18n("✓ On pace · resets %1", root.info.weekly.resets_at_local)
            }

            // Context of the latest Claude Code session
            Bar {
                Layout.fillWidth: true
                visible: !full.isSmall && !!full.ctx
                fs: full.fs
                title: i18n("Context")
                detail: full.ctx ? i18n("%1 / %2 · %3", root.kTokens(full.ctx.used), root.kTokens(full.ctx.window),
                                        full.ctx.model.replace("claude-", "")) : ""
                percent: full.ctx ? full.ctx.percent : 0
            }

            // Fable (and any other model-scoped limit)
            Bar {
                Layout.fillWidth: true
                visible: !full.isSmall && root.info.ok === true
                fs: full.fs
                title: i18n("Fable")
                detail: root.info.fable ? i18n("%1% · resets in %2", root.info.fable.percent, root.info.fable.resets_in)
                                        : i18n("No separate limit")
                percent: root.info.fable ? root.info.fable.percent : 0
                opacity: root.info.fable ? 1 : 0.5
            }
            Repeater {
                model: !full.isSmall && root.info.ok ? root.info.models : []
                delegate: Bar {
                    Layout.fillWidth: true
                    fs: full.fs
                    title: modelData.label
                    detail: i18n("%1% · resets in %2", modelData.percent, modelData.resets_in)
                    percent: modelData.percent
                }
            }

            // Where the weekly usage went
            Label {
                Layout.fillWidth: true
                visible: !full.isSmall && root.info.ok === true && (root.info.breakdown || []).length > 0
                font.pixelSize: full.fs * 0.8
                opacity: 0.6
                text: (root.info.breakdown || []).map(function(r) { return r.name + " " + r.percent + "%" }).join("  ·  ")
            }

            // Error state
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.info.ok === false && !!root.info.error
                Label { text: root.info.error || ""; font.pixelSize: full.fs * 1.1; font.weight: Font.Medium; color: colors.accentRed }
                Label { text: root.info.hint || ""; font.pixelSize: full.fs * 0.85; opacity: 0.6; Layout.fillWidth: true; wrapMode: Text.Wrap }
            }


            // Footer: version + last update
            Label {
                Layout.fillWidth: true
                font.pixelSize: full.fs * 0.75
                opacity: root.lastError ? 0.8 : 0.5
                color: root.lastError ? colors.actionOrange : colors.foreground
                text: root.lastError
                      ? i18n("%1 · showing data from %2", root.lastError, root.info.updated)
                      : root.info.updated
                      ? i18n("Claude Code %1 · updated %2", root.info.version || "?", root.info.updated)
                      : i18n("Loading…")
            }
        }

        MacSpinner {
            anchors.centerIn: parent
            width: Math.round(full.side * 0.14); height: width
            running: root.loading && !root.info.updated
            visible: running
        }
    }
}
