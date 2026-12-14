import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCMUtils

KCMUtils.SimpleKCM {
    property alias cfg_refreshSeconds: refresh.value
    property alias cfg_showEmail: showEmail.checked

    Kirigami.FormLayout {
        QQC2.SpinBox {
            id: refresh
            Kirigami.FormData.label: i18n("Refresh every (seconds):")
            from: 30; to: 3600; stepSize: 30
        }
        QQC2.CheckBox {
            id: showEmail
            Kirigami.FormData.label: i18n("Privacy:")
            text: i18n("Show account email")
        }
    }
}
