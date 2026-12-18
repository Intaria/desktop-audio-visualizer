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

    // === Layout hints для ресайза ===
    implicitWidth: bars.implicitWidth + Kirigami.Units.smallSpacing
    implicitHeight: Kirigami.Units.gridUnit * 4

    // === Рендеринг: Rectangle per bar ===
    // Kwybars dynamics реализованы через Behavior on height:
    // быстрый подъём (attack) + медленное падение (release)
    // exponential smoothing = нативная NumberAnimation
    Row {
        id: bars
        anchors.centerIn: parent
        spacing: Plasmoid.configuration.barGap || 2

        Repeater {
            model: Plasmoid.configuration.barCount || 32

            Rectangle {
                id: bar
                required property int index

                width: Plasmoid.configuration.barWidth || 8
                height: {
                    const raw = root.barValues[index] || 0;
                    const v = Math.max(2, (raw / 100) * bars.parent.height * 0.8);
                    return v * root.fadeFactor;
                }

                // Kwybars attack/release: быстрый подъём, медленное падение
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

                // Градиент
                gradient: Gradient {
                    GradientStop {
                        position: 0
                        color: Plasmoid.configuration.barColor || "#1e90ff"
                    }
                    GradientStop {
                        position: 1
                        color: (Plasmoid.configuration.useGradient ?? true)
                            ? (Plasmoid.configuration.barColor2 || "#00b894")
                            : (Plasmoid.configuration.barColor || "#1e90ff")
                    }
                }
            }
        }
    }

    // === Тестовая синусоида (заменить на CAVA) ===
    Timer {
        id: testTimer
        interval: 16 // ~60fps
        running: Plasmoid.configuration.testMode ?? true
        repeat: true
        onTriggered: {
            const count = Plasmoid.configuration.barCount || 32;
            const t = Date.now() / 1000;
            const values = [];
            for (let i = 0; i < count; i++) {
                const freq = 2 + i * 0.3;
                const amp = 30 + 20 * Math.sin(t * 0.5 + i * 0.1);
                values.push(Math.abs(Math.sin(t * freq + i) * amp));
            }
            root.barValues = values;
        }
    }
}
