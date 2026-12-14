import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import "styleCodec.js" as StyleCodec

// Right-click menu entries shared by every widget. Use as:
//   WidgetActions { id: commonActions }
//   Plasmoid.contextualActions: commonActions.list   // or extras.concat(commonActions.list)
Item {
    id: actions

    readonly property bool hasStyle: plasmoid.configuration.styleMode !== undefined

    // Reads the clipboard through a hidden text field (no QML clipboard API).
    QQC2.TextField {
        id: clipboardBridge
        visible: false
    }

    readonly property PlasmaCore.Action separatorTop: PlasmaCore.Action { isSeparator: true }
    readonly property PlasmaCore.Action separatorBottom: PlasmaCore.Action { isSeparator: true }

    readonly property PlasmaCore.Action glassToggle: PlasmaCore.Action {
        text: i18n("Glass Style")
        icon.name: "preferences-desktop-theme-global"
        checkable: true
        checked: plasmoid.configuration.styleMode === 0
        // Hidden while the style follows the windows on screen.
        visible: actions.hasStyle && !plasmoid.configuration.autoStyle
        onTriggered: checked => plasmoid.configuration.styleMode = checked ? 0 : 1
    }

    readonly property PlasmaCore.Action pasteStyle: PlasmaCore.Action {
        text: i18n("Apply Copied Style")
        icon.name: "edit-paste"
        visible: actions.hasStyle
        onTriggered: {
            clipboardBridge.text = ""
            clipboardBridge.paste()
            StyleCodec.apply(plasmoid.configuration, clipboardBridge.text)
        }
    }

    readonly property var list: [separatorTop, glassToggle, pasteStyle, separatorBottom]
}
