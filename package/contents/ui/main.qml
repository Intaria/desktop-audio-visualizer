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

    // Прозрачный фон — визуализатор без рамки
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    // === Данные от CAVA ===
    property var barValues: []
    property real fadeFactor: 1.0

    // === Fade-анимация ===
    Behavior on fadeFactor {
        NumberAnimation {
            duration: Plasmoid.configuration.fadeDuration
            easing.type: Easing.OutCubic
        }
    }

    // === Рендеринг ===
    Canvas {
        id: canvas
        anchors.fill: parent
        opacity: root.fadeFactor

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();

            const count = Plasmoid.configuration.barCount || 32;
            const barW = Plasmoid.configuration.barWidth || 8;
            const gap = Plasmoid.configuration.barGap || 2;
            const totalW = count * (barW + gap) - gap;
            const startX = Math.max(0, (width - totalW) / 2);

            const alignBottom = Plasmoid.configuration.alignBottom ?? true;

            for (let i = 0; i < count; i++) {
                const v = (root.barValues[i] || 0) / 100;
                const h = Math.max(2, v * height * 0.8);
                const x = startX + i * (barW + gap);
                const y = alignBottom ? height - h : (height - h) / 2;

                if (Plasmoid.configuration.useGradient ?? true) {
                    const grad = ctx.createLinearGradient(x, y, x, y + h);
                    grad.addColorStop(0, Plasmoid.configuration.barColor || "#1e90ff");
                    grad.addColorStop(1, Plasmoid.configuration.barColor2 || "#00b894");
                    ctx.fillStyle = grad;
                } else {
                    ctx.fillStyle = Plasmoid.configuration.barColor || "#1e90ff";
                }

                ctx.fillRect(x, y, barW, h);
            }
        }
    }

    // Перерисовка при изменении данных
    onBarValuesChanged: canvas.requestPaint()
    onFadeFactorChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    // === Тестовая синусоида (заменить на CAVA) ===
    // TODO: реальный CAVA-процесс
    Timer {
        id: testTimer
        interval: 16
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
