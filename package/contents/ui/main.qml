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

    // === Layout hints ===
    implicitWidth: visualizer.implicitWidth + Kirigami.Units.smallSpacing
    implicitHeight: Kirigami.Units.gridUnit * 4

    // === Рендеринг: Rectangle per bar, стиль из настроек ===
    // Дефолты синхронизированы с Kwybars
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

    // === Стиль: Line (простые бары, Kwybars default) ===
    Component {
        id: lineComponent

        Row {
            id: bars
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Plasmoid.configuration.barGap || 0

            Repeater {
                model: Plasmoid.configuration.barCount || 50

                Rectangle {
                    id: bar
                    required property int index

                    width: Plasmoid.configuration.barWidth || 8
                    radius: Math.min(width / 2, Plasmoid.configuration.barCornerRadius || 4)
                    height: {
                        const raw = root.barValues[index] || 0;
                        return Math.max(2, (raw / 100) * bars.parent.height * 0.8 * root.fadeFactor);
                    }

                    Behavior on height {
                        NumberAnimation {
                            duration: {
                                const target = (root.barValues[bar.index] || 0) / 100
                                    * bars.parent.height * 0.8 * root.fadeFactor;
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

    // === Стиль: Mirror (бары из центра, бас в середине) ===
    Component {
        id: mirrorComponent

        Row {
            id: bars
            anchors.centerIn: parent
            spacing: Plasmoid.configuration.barGap || 0

            Repeater {
                // BassCenter: бас в центре, высокие по краям (Kwybars default)
                model: {
                    const count = Plasmoid.configuration.barCount || 50;
                    const indices = [];
                    // Переставляем: низкие частоты → центр
                    for (let i = 0; i < count; i++) {
                        const half = Math.floor(count / 2);
                        const offset = Math.floor((i + 1) / 2);
                        indices.push(i % 2 === 0 ? half - offset : half + offset);
                    }
                    return indices;
                }

                Rectangle {
                    id: bar
                    required property int index
                    required property var modelData

                    width: Plasmoid.configuration.barWidth || 8
                    radius: Math.min(width / 2, Plasmoid.configuration.barCornerRadius || 4)
                    height: {
                        const raw = root.barValues[modelData] || 0;
                        return Math.max(2, (raw / 100) * bars.parent.height * 0.6 * root.fadeFactor);
                    }

                    Behavior on height {
                        NumberAnimation {
                            duration: {
                                const target = (root.barValues[bar.modelData] || 0) / 100
                                    * bars.parent.height * 0.6 * root.fadeFactor;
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

    // === Стиль: Blocks (сегментированные бары) ===
    Component {
        id: blocksComponent

        Row {
            id: bars
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: (Plasmoid.configuration.barGap || 0) + 2

            Repeater {
                model: Plasmoid.configuration.barCount || 50

                Column {
                    id: blockBar
                    required property int index

                    spacing: 2
                    anchors.bottom: parent.bottom

                    Repeater {
                        model: Math.ceil((parent ? parent.parent ? parent.parent.height * 0.8 : 100 : 100)
                            / ((Plasmoid.configuration.segmentLength || 14) + 2))

                        Rectangle {
                            required property int index
                            width: Plasmoid.configuration.barWidth || 8
                            height: Plasmoid.configuration.segmentLength || 14
                            radius: 2

                            readonly property int blockIndex: index
                            readonly property int totalBlocks: parent ? parent.children.length - 1 : 0

                            // Показываем блок только если bar достаточно высок
                            visible: {
                                const raw = root.barValues[blockBar.index] || 0;
                                const barHeight = (raw / 100) * bars.parent.height * 0.8 * root.fadeFactor;
                                const blockThreshold = (blockBar.children.length - 1 - blockIndex)
                                    * ((Plasmoid.configuration.segmentLength || 14) + 2);
                                return blockThreshold < barHeight;
                            }

                            color: Plasmoid.configuration.barColor || "#afc6ff"
                            opacity: 0.85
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
                // Симулируем BassCenter: бас в середине
                const center = Math.abs(i - count / 2) / (count / 2);
                const freq = 2 + (1 - center) * 3;
                const amp = 40 + 30 * (1 - center);
                values.push(Math.abs(Math.sin(t * freq + i) * amp));
            }
            root.barValues = values;
        }
    }
}
