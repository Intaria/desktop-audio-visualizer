/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Dialogs
import QtQuick.Layouts

import org.kde.kcmutils as KCMUtils
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.plasmoid

KCMUtils.SimpleKCM {
    id: configPage

    signal configurationChanged

    property alias cfg_barWidth: barWidthSpin.value
    property alias cfg_barGap: barGapSpin.value
    property alias cfg_barCornerRadius: cornerRadiusSpin.value
    property alias cfg_barOpacity: opacitySlider.value
    property alias cfg_fadeDuration: fadeDurationSpin.value
    property alias cfg_useGradient: gradientBox.checked
    property string cfg_visualizerStyle: "line"
    property alias cfg_testMode: testModeBox.checked
    property alias cfg_segmentLength: segmentLengthSpin.value
    property string cfg_barColor: "#7aa2f7"
    property string cfg_barColor2: "#bb9af7"
    property alias cfg_mprisOnly: mprisBox.checked
    property alias cfg_hideOnFullscreen: fullscreenBox.checked
    property alias cfg_excludedWindowClasses: excludedField.text

    onCfg_visualizerStyleChanged: {
        styleCombo.currentIndex = ["line", "mirror", "blocks"]
            .indexOf(cfg_visualizerStyle);
    }

    Kirigami.FormLayout {
        anchors.fill: parent

        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Визуализация")
        }

        PlasmaComponents3.ComboBox {
            id: styleCombo
            Kirigami.FormData.label: i18n("Стиль:")
            model: [
                { label: i18n("Линия (бары)"), value: "line" },
                { label: i18n("Зеркало (из центра)"), value: "mirror" },
                { label: i18n("Блоки (сегменты)"), value: "blocks" },
            ]
            textRole: "label"
            currentIndex: ["line", "mirror", "blocks"].indexOf(configPage.cfg_visualizerStyle)
            onActivated: index => {
                configPage.cfg_visualizerStyle = model[index].value;
                configPage.configurationChanged();
            }
        }

        PlasmaComponents3.SpinBox {
            id: barWidthSpin
            Kirigami.FormData.label: i18n("Толщина линии (px):")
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
            id: cornerRadiusSpin
            Kirigami.FormData.label: i18n("Скругление (px):")
            from: 0
            to: 16
            onValueModified: configPage.configurationChanged()
        }

        PlasmaComponents3.SpinBox {
            id: segmentLengthSpin
            Kirigami.FormData.label: i18n("Длина сегмента (px):")
            from: 4
            to: 40
            visible: configPage.cfg_visualizerStyle === "blocks"
            onValueModified: configPage.configurationChanged()
        }

        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Цвета")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Цвет:")
            spacing: Kirigami.Units.smallSpacing

            Rectangle {
                width: 48; height: 24; radius: 4
                color: configPage.cfg_barColor
                border.width: 1; border.color: Kirigami.Theme.textColor
                MouseArea { anchors.fill: parent; onClicked: colorDialog1.open() }
                ColorDialog {
                    id: colorDialog1
                    onAccepted: {
                        configPage.cfg_barColor = colorDialog1.color.toString();
                        configPage.configurationChanged();
                    }
                }
            }

            PlasmaComponents3.Label {
                text: "→"
                opacity: 0.5
            }

            Rectangle {
                width: 48; height: 24; radius: 4
                color: configPage.cfg_barColor2
                border.width: 1; border.color: Kirigami.Theme.textColor
                MouseArea { anchors.fill: parent; onClicked: colorDialog2.open() }
                ColorDialog {
                    id: colorDialog2
                    onAccepted: {
                        configPage.cfg_barColor2 = colorDialog2.color.toString();
                        configPage.configurationChanged();
                    }
                }
            }
        }

        PlasmaComponents3.CheckBox {
            id: gradientBox
            Kirigami.FormData.label: i18n("Градиент:")
            onToggled: configPage.configurationChanged()
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Прозрачность:")
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents3.Slider {
                id: opacitySlider
                from: 0.1
                to: 1.0
                stepSize: 0.05
                onValueChanged: configPage.configurationChanged()
            }

            PlasmaComponents3.Label {
                text: Math.round(opacitySlider.value * 100) + "%"
                opacity: 0.7
            }
        }

        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Поведение")
        }

        PlasmaComponents3.SpinBox {
            id: fadeDurationSpin
            Kirigami.FormData.label: i18n("Затухание (мс):")
            from: 100
            to: 2000
            stepSize: 50
            onValueModified: configPage.configurationChanged()
        }

        PlasmaComponents3.CheckBox {
            id: mprisBox
            Kirigami.FormData.label: i18n("Только при игре плеера (MPRIS):")
            onToggled: configPage.configurationChanged()
        }

        PlasmaComponents3.CheckBox {
            id: fullscreenBox
            Kirigami.FormData.label: i18n("Скрывать в fullscreen:")
            onToggled: configPage.configurationChanged()
        }

        PlasmaComponents3.TextField {
            id: excludedField
            Kirigami.FormData.label: i18n("Исключения fullscreen:")
            placeholderText: "mpv, vlc"
            visible: configPage.cfg_hideOnFullscreen
            onTextChanged: configPage.configurationChanged()
        }

        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Разработка")
        }

        PlasmaComponents3.CheckBox {
            id: testModeBox
            Kirigami.FormData.label: i18n("Тестовый режим (синусоида):")
            onToggled: configPage.configurationChanged()
        }
    }
}
