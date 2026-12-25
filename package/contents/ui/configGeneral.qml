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

KCMUtils.SimpleKCM {
    id: configPage

    signal configurationChanged

    property alias cfg_barWidth: barWidthSpin.value
    property alias cfg_barGap: barGapSpin.value
    property alias cfg_barCornerRadius: cornerRadiusSpin.value
    property alias cfg_barOpacity: opacitySlider.value
    property alias cfg_fadeDuration: fadeDurationSpin.value
    property alias cfg_attack: attackSlider.value
    property alias cfg_release: releaseSlider.value
    property alias cfg_peakTarget: peakTargetSlider.value
    property alias cfg_noiseReduction: noiseReductionSlider.value
    property alias cfg_offsetX: offsetXSpin.value
    property alias cfg_offsetY: offsetYSpin.value
    property string cfg_visualizerStyle: "bars"
    property bool cfg_mirror: false
    property string cfg_mirrorDirection: "fromCenter"
    property string cfg_colorMode: "gradient"
    property alias cfg_testMode: testModeBox.checked
    property alias cfg_segmentLength: segmentLengthSpin.value
    property string cfg_barColor: "#7aa2f7"
    property string cfg_barColor2: "#bb9af7"
    property alias cfg_suppressMaximizedClasses: suppressedField.text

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
                { label: i18n("Бары"), value: "bars" },
                { label: i18n("Блоки (сегменты)"), value: "blocks" },
            ]
            textRole: "label"
            currentIndex: ["bars", "blocks"]
                .indexOf(configPage.cfg_visualizerStyle)
            onActivated: index => {
                configPage.cfg_visualizerStyle = model[index].value;
                configPage.configurationChanged();
            }
        }

        PlasmaComponents3.CheckBox {
            id: mirrorBox
            Kirigami.FormData.label: i18n("Зеркалирование:")
            checked: configPage.cfg_mirror
            onToggled: {
                configPage.cfg_mirror = checked;
                configPage.configurationChanged();
            }
        }

        PlasmaComponents3.ComboBox {
            id: directionCombo
            Kirigami.FormData.label: i18n("Направление:")
            model: [
                { label: i18n("Из центра"), value: "fromCenter" },
                { label: i18n("К центру"), value: "toCenter" },
            ]
            textRole: "label"
            enabled: configPage.cfg_mirror
            currentIndex: ["fromCenter", "toCenter"].indexOf(configPage.cfg_mirrorDirection)
            onActivated: index => {
                configPage.cfg_mirrorDirection = model[index].value;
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
            visible: configPage.cfg_visualizerStyle === "bars"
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

        PlasmaComponents3.ComboBox {
            id: colorModeCombo
            Kirigami.FormData.label: i18n("Режим:")
            model: [
                { label: i18n("Сплошной"), value: "solid" },
                { label: i18n("Градиент"), value: "gradient" },
                { label: i18n("Радуга"), value: "rainbow" },
                { label: i18n("Случайный"), value: "random" },
            ]
            textRole: "label"
            currentIndex: ["solid", "gradient", "rainbow", "random"]
                .indexOf(configPage.cfg_colorMode)
            onActivated: index => {
                configPage.cfg_colorMode = model[index].value;
                configPage.configurationChanged();
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Цвет:")
            visible: configPage.cfg_colorMode === "solid"
                || configPage.cfg_colorMode === "gradient"
            spacing: Kirigami.Units.smallSpacing

            Rectangle {
                Layout.preferredWidth: 48
                Layout.preferredHeight: 24
                radius: 4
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
                visible: configPage.cfg_colorMode === "gradient"
                opacity: 0.5
            }

            Rectangle {
                visible: configPage.cfg_colorMode === "gradient"
                Layout.preferredWidth: 48
                Layout.preferredHeight: 24
                radius: 4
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
            Kirigami.FormData.label: i18n("Динамика")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Атака (подъём):")
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents3.Slider {
                id: attackSlider
                from: 0.1
                to: 0.95
                stepSize: 0.05
                onValueChanged: configPage.configurationChanged()
            }

            PlasmaComponents3.Label {
                text: Math.round(attackSlider.value * 100) + "%"
                opacity: 0.7
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Спад:")
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents3.Slider {
                id: releaseSlider
                from: 0.05
                to: 0.9
                stepSize: 0.05
                onValueChanged: configPage.configurationChanged()
            }

            PlasmaComponents3.Label {
                text: Math.round(releaseSlider.value * 100) + "%"
                opacity: 0.7
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Высота пиков:")
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents3.Slider {
                id: peakTargetSlider
                from: 30
                to: 95
                stepSize: 5
                onValueChanged: configPage.configurationChanged()
            }

            PlasmaComponents3.Label {
                text: Math.round(peakTargetSlider.value) + "%"
                opacity: 0.7
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Сглаживание CAVA:")
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents3.Slider {
                id: noiseReductionSlider
                from: 0
                to: 100
                stepSize: 10
                onValueChanged: configPage.configurationChanged()
            }

            PlasmaComponents3.Label {
                text: Math.round(noiseReductionSlider.value)
                opacity: 0.7
            }
        }

        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Положение")
        }

        PlasmaComponents3.SpinBox {
            id: offsetXSpin
            Kirigami.FormData.label: i18n("Сдвиг по X (px):")
            from: -100
            to: 100
            onValueModified: configPage.configurationChanged()
        }

        PlasmaComponents3.SpinBox {
            id: offsetYSpin
            Kirigami.FormData.label: i18n("Сдвиг по Y от нижнего края (px):")
            from: -100
            to: 100
            onValueModified: configPage.configurationChanged()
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

        PlasmaComponents3.TextField {
            id: suppressedField
            Kirigami.FormData.label: i18n("Глушить под развёрнутыми:")
            placeholderText: "firefox, vscodium"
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
