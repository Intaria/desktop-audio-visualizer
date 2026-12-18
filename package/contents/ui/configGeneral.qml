/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

import org.kde.kcmutils as KCMUtils
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.plasmoid

KCMUtils.SimpleKCM {
    id: configPage

    signal configurationChanged

    property alias cfg_barCount: barCountSpin.value
    property alias cfg_mprisOnly: mprisOnlyBox.checked
    property alias cfg_hideOnFullscreen: fullscreenBox.checked
    property alias cfg_fadeDuration: fadeDurationSpin.value
    property alias cfg_barWidth: barWidthSpin.value
    property alias cfg_barGap: barGapSpin.value
    property alias cfg_useGradient: gradientBox.checked
    property alias cfg_alignBottom: alignBottomBox.checked

    Kirigami.FormLayout {
        anchors.fill: parent

        PlasmaComponents3.SpinBox {
            id: barCountSpin
            Kirigami.FormData.label: i18n("Количество баров:")
            from: 8
            to: 128
            onValueModified: configPage.configurationChanged()
        }

        PlasmaComponents3.SpinBox {
            id: barWidthSpin
            Kirigami.FormData.label: i18n("Ширина бара (px):")
            from: 2
            to: 32
            onValueModified: configPage.configurationChanged()
        }

        PlasmaComponents3.SpinBox {
            id: barGapSpin
            Kirigami.FormData.label: i18n("Промежуток (px):")
            from: 0
            to: 16
            onValueModified: configPage.configurationChanged()
        }

        PlasmaComponents3.SpinBox {
            id: fadeDurationSpin
            Kirigami.FormData.label: i18n("Длительность затухания (мс):")
            from: 100
            to: 2000
            stepSize: 50
            onValueModified: configPage.configurationChanged()
        }

        PlasmaComponents3.CheckBox {
            id: mprisOnlyBox
            Kirigami.FormData.label: i18n("Только при активном плеере:")
            onToggled: configPage.configurationChanged()
        }

        PlasmaComponents3.CheckBox {
            id: fullscreenBox
            Kirigami.FormData.label: i18n("Скрывать в fullscreen:")
            onToggled: configPage.configurationChanged()
        }

        PlasmaComponents3.CheckBox {
            id: gradientBox
            Kirigami.FormData.label: i18n("Градиент:")
            onToggled: configPage.configurationChanged()
        }

        PlasmaComponents3.CheckBox {
            id: alignBottomBox
            Kirigami.FormData.label: i18n("Выравнивание вниз:")
            onToggled: configPage.configurationChanged()
        }
    }
}
