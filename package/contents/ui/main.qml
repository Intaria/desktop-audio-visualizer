/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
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

    // === Line: бары растут снизу вверх, заполняют всю ширину ===
    Component {
        id: lineComponent

        Item {
            id: container

            readonly property int count: Plasmoid.configuration.barCount || 50
            readonly property int gap: Math.max(1, Plasmoid.configuration.barGap || 2)
            readonly property int barW: Math.max(2,
                Math.floor((width - (count - 1) * gap) / count))

            // Кwybars smoothing: экспоненциальное сглаживание
            property var smoothed: []
            function updateSmoothed() {
                const raw = root.barValues;
                const prev = smoothed;
                // 0.35 = скорость следования (Kwybars smoothing ~0.7 при 60Hz)
                const alpha = 0.35;
                const result = [];
                for (let i = 0; i < raw.length; i++) {
                    result.push((prev[i] || 0) + ((raw[i] || 0) - (prev[i] || 0)) * alpha);
                }
                smoothed = result;
            }
            onWidthChanged: updateSmoothed()
            Connections {
                target: root
                function onBarValuesChanged() { container.updateSmoothed() }
            }

            Row {
                anchors.fill: parent
                spacing: container.gap

                Repeater {
                    model: container.count

                    // Фиксированный слот — Rectangle прижат к низу
                    Item {
                        id: barSlot
                        required property int index
                        width: container.barW
                        height: parent.height

                        Rectangle {
                            id: bar
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: parent.width
                            radius: Math.min(width / 2, Plasmoid.configuration.barCornerRadius || 4)
                            height: {
                                const v = container.smoothed[barSlot.index] || 0;
                                return Math.max(2, (v / 100) * parent.height * 0.85 * root.fadeFactor);
                            }

                            // Kwybars dynamics: быстрый подъём, плавное падение
                            Behavior on height {
                                NumberAnimation {
                                    duration: {
                                        const target = (container.smoothed[barSlot.index] || 0) / 100
                                            * parent.height * 0.85 * root.fadeFactor;
                                        return bar.height < target ? 50 : 150;
                                    }
                                    easing.type: Easing.OutQuad
                                }
                            }

                            gradient: Gradient {
                                GradientStop {
                                    position: 0
                                    color: Plasmoid.configuration.barColor || "#afc6ff"
                                }
                                GradientStop {
                                    position: 1
                                    color: (Plasmoid.configuration.useGradient ?? true)
                                        ? (Plasmoid.configuration.barColor2 || "#bfc6dc")
                                        : (Plasmoid.configuration.barColor || "#afc6ff")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // === Mirror: бары из центра ===
    Component {
        id: mirrorComponent

        Item {
            id: container

            readonly property int count: Plasmoid.configuration.barCount || 50
            readonly property int gap: Math.max(1, Plasmoid.configuration.barGap || 2)
            readonly property int barW: Math.max(2,
                Math.floor((width - (count - 1) * gap) / count))

            property var smoothed: []
            function updateSmoothed() {
                const raw = root.barValues;
                const prev = smoothed;
                const alpha = 0.35;
                const result = [];
                for (let i = 0; i < raw.length; i++) {
                    result.push((prev[i] || 0) + ((raw[i] || 0) - (prev[i] || 0)) * alpha);
                }
                smoothed = result;
            }
            Connections {
                target: root
                function onBarValuesChanged() { container.updateSmoothed() }
            }

            Row {
                anchors.fill: parent
                spacing: container.gap

                Repeater {
                    // BassCenter: бас в центре
                    model: {
                        const count = container.count;
                        const indices = [];
                        const half = Math.floor(count / 2);
                        for (let i = 0; i < count; i++) {
                            const offset = Math.floor((i + 1) / 2);
                            indices.push(i % 2 === 0 ? half - offset : half + offset);
                        }
                        return indices;
                    }

                    Item {
                        id: mirrorSlot
                        required property var modelData
                        width: container.barW
                        height: parent.height

                        Rectangle {
                            id: mirrorBar
                            anchors.centerIn: parent
                            width: parent.width
                            radius: Math.min(width / 2, Plasmoid.configuration.barCornerRadius || 4)
                            height: {
                                const v = container.smoothed[mirrorSlot.modelData] || 0;
                                return Math.max(2, (v / 100) * parent.height * 0.6 * root.fadeFactor);
                            }

                            Behavior on height {
                                NumberAnimation {
                                    duration: {
                                        const target = (container.smoothed[mirrorSlot.modelData] || 0) / 100
                                            * parent.height * 0.6 * root.fadeFactor;
                                        return mirrorBar.height < target ? 50 : 150;
                                    }
                                    easing.type: Easing.OutQuad
                                }
                            }

                            gradient: Gradient {
                                GradientStop {
                                    position: 0
                                    color: Plasmoid.configuration.barColor || "#afc6ff"
                                }
                                GradientStop {
                                    position: 1
                                    color: Plasmoid.configuration.barColor2 || "#bfc6dc"
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // === Blocks: сегментированные бары снизу вверх ===
    Component {
        id: blocksComponent

        Item {
            id: container

            readonly property int count: Plasmoid.configuration.barCount || 50
            readonly property int gap: Math.max(1, Plasmoid.configuration.barGap || 2)
            readonly property int barW: Math.max(2,
                Math.floor((width - (count - 1) * gap) / count))
            readonly property int segLen: Plasmoid.configuration.segmentLength || 14
            readonly property int segGap: 2
            readonly property int maxSeg: Math.max(1,
                Math.floor(height * 0.85 / (segLen + segGap)))

            property var smoothed: []
            function updateSmoothed() {
                const raw = root.barValues;
                const prev = smoothed;
                const alpha = 0.35;
                const result = [];
                for (let i = 0; i < raw.length; i++) {
                    result.push((prev[i] || 0) + ((raw[i] || 0) - (prev[i] || 0)) * alpha);
                }
                smoothed = result;
            }
            Connections {
                target: root
                function onBarValuesChanged() { container.updateSmoothed() }
            }

            Row {
                anchors.fill: parent
                spacing: container.gap

                Repeater {
                    model: container.count

                    Item {
                        id: blockSlot
                        required property int index
                        width: container.barW
                        height: parent.height

                        // Сегменты прижаты к низу
                        Column {
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: container.segGap

                            Repeater {
                                model: container.maxSeg

                                Rectangle {
                                    id: block
                                    required property int index
                                    width: parent ? parent.width : container.barW
                                    height: container.segLen
                                    radius: 2

                                    visible: {
                                        const v = container.smoothed[blockSlot.index] || 0;
                                        const barHeight = (v / 100) * container.height * 0.85 * root.fadeFactor;
                                        const blockPos = (container.maxSeg - 1 - block.index)
                                            * (container.segLen + container.segGap);
                                        return blockPos < barHeight;
                                    }

                                    color: Plasmoid.configuration.barColor || "#afc6ff"
                                    opacity: 0.85
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // === Тестовая синусоида ===
    Timer {
        id: testTimer
        interval: 16
        running: Plasmoid.configuration.testMode ?? true
        repeat: true
        onTriggered: {
            const count = Plasmoid.configuration.barCount || 50;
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
