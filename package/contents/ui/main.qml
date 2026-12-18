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

    // === Данные от CAVA (сырые значения 0-100) ===
    property var barValues: []

    // === Fade multiplier: 1 = видимый, 0 = скрытый ===
    property real fadeFactor: 1.0

    Behavior on fadeFactor {
        NumberAnimation {
            duration: Plasmoid.configuration.fadeDuration || 300
            easing.type: Easing.OutCubic
        }
    }

    // === Прозрачный фон ===
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    // === Layout: виджет занимает всю доступную область ===
    implicitWidth: Kirigami.Units.gridUnit * 8
    implicitHeight: Kirigami.Units.gridUnit * 3

    // === Рендеринг ===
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

    // === Стиль: Line — бары заполняют всю ширину ===
    Component {
        id: lineComponent

        Item {
            id: barsContainer

            // Рассчитываем ширину бара от доступного пространства
            readonly property int count: Plasmoid.configuration.barCount || 50
            readonly property int gap: Math.max(1, Plasmoid.configuration.barGap || 2)
            readonly property int calculatedBarWidth: Math.max(2,
                Math.floor((width - (count - 1) * gap) / count))

            Row {
                id: bars
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: barsContainer.gap

                Repeater {
                    model: barsContainer.count

                    Rectangle {
                        id: bar
                        required property int index

                        width: barsContainer.calculatedBarWidth
                        radius: Math.min(width / 2, Plasmoid.configuration.barCornerRadius || 4)
                        height: {
                            const raw = root.barValues[index] || 0;
                            return Math.max(2, (raw / 100) * barsContainer.height * 0.8 * root.fadeFactor);
                        }

                        Behavior on height {
                            NumberAnimation {
                                duration: {
                                    const target = (root.barValues[bar.index] || 0) / 100
                                        * barsContainer.height * 0.8 * root.fadeFactor;
                                    return bar.height < target ? 16 : (Plasmoid.configuration.fadeDuration || 300);
                                }
                                easing.type: Easing.OutCubic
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

    // === Стиль: Mirror — бары из центра, заполняют всю ширину ===
    Component {
        id: mirrorComponent

        Item {
            id: barsContainer

            readonly property int count: Plasmoid.configuration.barCount || 50
            readonly property int gap: Math.max(1, Plasmoid.configuration.barGap || 2)
            readonly property int calculatedBarWidth: Math.max(2,
                Math.floor((width - (count - 1) * gap) / count))

            Row {
                id: bars
                anchors.centerIn: parent
                spacing: barsContainer.gap

                Repeater {
                    // BassCenter: бас в центре, высокие по краям
                    model: {
                        const count = barsContainer.count;
                        const indices = [];
                        const half = Math.floor(count / 2);
                        for (let i = 0; i < count; i++) {
                            const offset = Math.floor((i + 1) / 2);
                            indices.push(i % 2 === 0 ? half - offset : half + offset);
                        }
                        return indices;
                    }

                    Rectangle {
                        id: bar
                        required property int index
                        required property var modelData

                        width: barsContainer.calculatedBarWidth
                        radius: Math.min(width / 2, Plasmoid.configuration.barCornerRadius || 4)
                        height: {
                            const raw = root.barValues[modelData] || 0;
                            return Math.max(2, (raw / 100) * barsContainer.height * 0.6 * root.fadeFactor);
                        }

                        Behavior on height {
                            NumberAnimation {
                                duration: {
                                    const target = (root.barValues[bar.modelData] || 0) / 100
                                        * barsContainer.height * 0.6 * root.fadeFactor;
                                    return bar.height < target ? 16 : (Plasmoid.configuration.fadeDuration || 300);
                                }
                                easing.type: Easing.OutCubic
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

    // === Стиль: Blocks — сегментированные бары, заполняют всю ширину ===
    Component {
        id: blocksComponent

        Item {
            id: barsContainer

            readonly property int count: Plasmoid.configuration.barCount || 50
            readonly property int gap: Math.max(1, Plasmoid.configuration.barGap || 2)
            readonly property int calculatedBarWidth: Math.max(2,
                Math.floor((width - (count - 1) * gap) / count))
            readonly property int segmentLen: Plasmoid.configuration.segmentLength || 14
            readonly property int segmentGap: 2
            readonly property int maxSegments: Math.max(1,
                Math.floor(height * 0.8 / (segmentLen + segmentGap)))

            Row {
                id: bars
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: barsContainer.gap

                Repeater {
                    model: barsContainer.count

                    Column {
                        id: blockBar
                        required property int index

                        spacing: barsContainer.segmentGap
                        anchors.bottom: parent.bottom

                        Repeater {
                            model: barsContainer.maxSegments

                            Rectangle {
                                required property int index
                                width: barsContainer.calculatedBarWidth
                                height: barsContainer.segmentLen
                                radius: 2

                                // Показываем блок только если бар достаточно высок
                                visible: {
                                    const raw = root.barValues[blockBar.index] || 0;
                                    const barHeight = (raw / 100) * barsContainer.height * 0.8 * root.fadeFactor;
                                    const blockPos = (barsContainer.maxSegments - 1 - index)
                                        * (barsContainer.segmentLen + barsContainer.segmentGap);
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
