/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    property var barValues: []
    property real fadeFactor: 1.0

    Behavior on fadeFactor {
        NumberAnimation {
            duration: Plasmoid.configuration.fadeDuration || 300
            easing.type: Easing.OutCubic
        }
    }

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    implicitWidth: Kirigami.Units.gridUnit * 8
    implicitHeight: Kirigami.Units.gridUnit * 3

    // === Мониторы активности ===
    PlayerMonitor {
        id: playerMonitor
    }

    FullscreenMonitor {
        id: fullscreenMonitor
        excludedClasses: root.excludedClasses
    }

    readonly property var excludedClasses: {
        const raw = Plasmoid.configuration.excludedWindowClasses || "";
        return raw.split(",").map(s => s.trim().toLowerCase()).filter(s => s.length > 0);
    }

    // Гейт запуска: плеер играет (или MPRIS-фильтр выключен)
    // И нет fullscreen-окна (или скрытие выключено)
    readonly property bool shouldRun: (!Plasmoid.configuration.mprisOnly || playerMonitor.playing)
        && (!Plasmoid.configuration.hideOnFullscreen || !fullscreenMonitor.fullscreenActive)

    onShouldRunChanged: {
        if (shouldRun) {
            suppressTimer.stop();
            visualizer.visible = true;
            visualizer.opacity = 1;
            fadeFactor = 1;
            if (!Plasmoid.configuration.testMode) {
                cavaProcess.start();
            }
        } else if (cavaProcess.running) {
            fadeFactor = 0;
            suppressTimer.restart();
        }
    }

    // CAVA стартовал вне гейта (debounce-гонка) — гасим
    Connections {
        target: cavaProcess
        function onRunningChanged() {
            if (cavaProcess.running && !root.shouldRun) {
                root.fadeFactor = 0;
                suppressTimer.restart();
            }
        }
    }

    // Затухание завершено: прячем и останавливаем CAVA
    Timer {
        id: suppressTimer
        interval: (Plasmoid.configuration.fadeDuration || 300) + 400
        onTriggered: {
            visualizer.opacity = 0;
            visualizer.visible = false;
            cavaProcess.stop();
        }
    }

    Loader {
        id: visualizer
        anchors.fill: parent

        sourceComponent: {
            switch (Plasmoid.configuration.visualizerStyle || "line") {
            case "mirror": return mirrorComponent;
            case "blocks": return blocksComponent;
            default: return lineComponent;
            }
        }
    }

    // === Общие вычисления ===
    readonly property int barWidth: Math.max(2, Plasmoid.configuration.barWidth || 8)
    readonly property int barGap: Math.max(0, Plasmoid.configuration.barGap ?? 2)
    readonly property int barCount: Math.max(4,
        Math.floor(width / (barWidth + barGap)))

    // Сдвиг спектра: суб-бас (20-60Гц) не имеет контента в музыке —
    // CAVA считает barCount + offset баров, QML пропускает мёртвую зону
    readonly property int spectrumOffset: Math.floor(barCount / 20)


    readonly property real barOpacity: Math.max(0.1,
        Math.min(1.0, (Plasmoid.configuration.barOpacity ?? 0.8)))

    // === Kwybars smoothing ===
    property var smoothed: []
    function updateSmoothed() {
        
        const raw = barValues;
        const prev = smoothed;
        const alpha = 0.35;
        const result = [];
        for (let i = 0; i < raw.length; i++) {
            result.push((prev[i] || 0) + ((raw[i] || 0) - (prev[i] || 0)) * alpha);
        }
        smoothed = result;
    }
    onBarValuesChanged: updateSmoothed()
    onWidthChanged: {
        updateSmoothed();
        if (!Plasmoid.configuration.testMode) {
            cavaResizeDelay.restart();
        }
    }

    // === Стиль: Line — бары снизу вверх ===
    Component {
        id: lineComponent

        Row {
            id: bars
            anchors.fill: parent
            anchors.leftMargin: root.barGap
            anchors.rightMargin: root.barGap
            spacing: root.barGap

            Repeater {
                model: root.barCount

                Item {
                    id: slot
                    required property int index
                    width: root.barWidth
                    height: parent.height

                    Rectangle {
                        id: bar
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width
                        radius: Math.min(width / 2, Plasmoid.configuration.barCornerRadius || 4)
                        opacity: root.barOpacity
                        height: {
                            const v = root.smoothed[slot.index] || 0;
                            return Math.max(0, (v / 100) * parent.height * 0.85 * root.fadeFactor);
                        }

                        Behavior on height {
                            NumberAnimation {
                                duration: {
                                    const target = (root.smoothed[slot.index] || 0) / 100
                                        * slot.height * 0.85 * root.fadeFactor;
                                    return bar.height < target ? 50 : 150;
                                }
                                easing.type: Easing.OutQuad
                            }
                        }

                        gradient: Gradient {
                            GradientStop {
                                position: 0
                                color: Plasmoid.configuration.barColor || "#7aa2f7"
                            }
                            GradientStop {
                                position: 1
                                color: (Plasmoid.configuration.useGradient ?? true)
                                    ? (Plasmoid.configuration.barColor2 || "#bb9af7")
                                    : (Plasmoid.configuration.barColor || "#7aa2f7")
                            }
                        }
                    }
                }
            }
        }
    }

    // === Стиль: Mirror — бары из центра ===
    Component {
        id: mirrorComponent

        Row {
            id: bars
            anchors.fill: parent
            spacing: root.barGap

            Repeater {
                // BassCenter: бас в центре
                model: {
                    const count = root.barCount;
                    const indices = [];
                    const half = Math.floor(count / 2);
                    for (let i = 0; i < count; i++) {
                        const offset = Math.floor((i + 1) / 2);
                        indices.push(i % 2 === 0 ? half - offset : half + offset);
                    }
                    return indices;
                }

                Item {
                    id: slot
                    required property var modelData
                    width: root.barWidth
                    height: parent.height

                    Rectangle {
                        id: bar
                        anchors.centerIn: parent
                        width: parent.width
                        radius: Math.min(width / 2, Plasmoid.configuration.barCornerRadius || 4)
                        opacity: root.barOpacity
                        height: {
                            const v = root.smoothed[slot.modelData] || 0;
                            return Math.max(0, (v / 100) * parent.height * 0.6 * root.fadeFactor);
                        }

                        Behavior on height {
                            NumberAnimation {
                                duration: {
                                    const target = (root.smoothed[slot.modelData] || 0) / 100
                                        * slot.height * 0.6 * root.fadeFactor;
                                    return bar.height < target ? 50 : 150;
                                }
                                easing.type: Easing.OutQuad
                            }
                        }

                        gradient: Gradient {
                            GradientStop {
                                position: 0
                                color: Plasmoid.configuration.barColor || "#7aa2f7"
                            }
                            GradientStop {
                                position: 1
                                color: Plasmoid.configuration.barColor2 || "#bb9af7"
                            }
                        }
                    }
                }
            }
        }
    }

    // === Стиль: Blocks — сегменты снизу вверх ===
    Component {
        id: blocksComponent

        Row {
            id: bars
            anchors.fill: parent
            spacing: root.barGap

            Repeater {
                model: root.barCount

                Item {
                    id: slot
                    required property int index
                    width: root.barWidth
                    height: parent.height

                    // Сегменты прижаты к низу
                    Column {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 3

                        Repeater {
                            // Количество сегментов = высота / (длина + gap)
                            model: Math.max(1, Math.floor(slot.height / ((Plasmoid.configuration.segmentLength || 14) + 3)))

                            Rectangle {
                                id: block
                                required property int index
                                width: slot.width
                                height: Plasmoid.configuration.segmentLength || 14
                                radius: 2
                                opacity: root.barOpacity

                                visible: {
                                    const v = root.smoothed[slot.index] || 0;
                                    const barHeight = (v / 100) * slot.height * 0.85 * root.fadeFactor;
                                    const threshold = (parent ? parent.children.length - 1 - block.index : 0)
                                        * ((Plasmoid.configuration.segmentLength || 14) + 3);
                                    return threshold < barHeight;
                                }

                                color: Plasmoid.configuration.barColor || "#7aa2f7"
                            }
                        }
                    }
                }
            }
        }
    }

    // === Источник данных: CAVA или тестовая синусоида ===
    CavaProcess {
        id: cavaProcess
        barCount: root.barCount + root.spectrumOffset

        onValuesChanged: {
            if (!(Plasmoid.configuration.testMode ?? true)) {
                root.barValues = values.slice(root.spectrumOffset);
            }
        }
    }

    // Управление CAVA: старт при выключении testMode
    Connections {
        target: Plasmoid.configuration
        function onTestModeChanged() {
            if (Plasmoid.configuration.testMode) {
                cavaProcess.stop();
            } else if (root.shouldRun) {
                cavaProcess.start();
            }
        }
    }

    Component.onCompleted: {
        if (!(Plasmoid.configuration.testMode ?? true)) {
            cavaInitialDelay.restart();
        }
    }

    Timer {
        id: cavaInitialDelay
        interval: 500
        onTriggered: {
            if (!(Plasmoid.configuration.testMode ?? true) && root.shouldRun) {
                cavaProcess.start();
            }
        }
    }

    Timer {
        id: cavaResizeDelay
        interval: 300
        onTriggered: {
            if (!Plasmoid.configuration.testMode && root.shouldRun) {
                cavaProcess.start();
            }
        }
    }

    // Тестовая синусоида (для разработки без CAVA)
    Timer {
        id: testTimer
        interval: 16
        running: Plasmoid.configuration.testMode ?? true
        repeat: true
        onTriggered: {
            const count = root.barCount;
            const t = Date.now() / 1000;
            const values = [];
            for (let i = 0; i < count; i++) {
                const center = Math.abs(i - count / 2) / (count / 2);
                const freq = 2 + (1 - center) * 3;
                const amp = 40 + 30 * (1 - center);
                values.push(Math.abs(Math.sin(t * freq + i) * amp));
            }
            root.barValues = values;
        }
    }
}
