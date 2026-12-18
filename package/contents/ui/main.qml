/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window

import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

ContainmentItem {
    id: root

    // === Данные от CAVA ===
    property var barValues: []
    property real fadeFactor: 1.0

    // === Множитель для fade-анимации ===
    Behavior on fadeFactor {
        NumberAnimation {
            duration: Plasmoid.configuration.fadeDuration
            easing.type: Easing.OutCubic
        }
    }

    // === MPRIS-монитор ===
    property bool mprisActive: false
    property var mprisNames: []

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            const names = Qt.createQmlObject(
                'import QtQuick; Item { property var list: [] }', root).list;
            // MPRIS проверяем через DBus
            checkMpris();
        }
    }

    function checkMpris() {
        // Запрос через DBus: ListNames → фильтр org.mpris.MediaPlayer2.*
        // Реализуем через подключение к DBus
        mprisActive = mprisNames.length > 0;
    }

    // === CAVA-процесс (через QML Process — нет C++ плагина в v0.1) ===
    // Используем PlasmaCore.DataSource engine "executable"
    // Но это legacy. Лучше — минимальный C++ Process.
    // Для прототипа: запускаем cava напрямую через execute

    // Для прототипа: симулируем данные (замените на CAVA позже)
    // TODO: подключить cava через процесс

    // === Рендеринг ===
    Canvas {
        id: canvas
        anchors.fill: parent
        opacity: root.fadeFactor

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();

            const count = Plasmoid.configuration.barCount;
            const barW = Plasmoid.configuration.barWidth;
            const gap = Plasmoid.configuration.barGap;
            const totalW = count * (barW + gap) - gap;
            const startX = (width - totalW) / 2;

            const alignBottom = Plasmoid.configuration.alignBottom;

            for (let i = 0; i < count; i++) {
                const v = (root.barValues[i] || 0) / 100 * root.fadeFactor;
                const h = Math.max(2, v * height * 0.8);
                const x = startX + i * (barW + gap);
                const y = alignBottom ? height - h : (height - h) / 2;

                if (Plasmoid.configuration.useGradient) {
                    const grad = ctx.createLinearGradient(x, y, x, y + h);
                    grad.addColorStop(0, Plasmoid.configuration.barColor);
                    grad.addColorStop(1, Plasmoid.configuration.barColor2);
                    ctx.fillStyle = grad;
                } else {
                    ctx.fillStyle = Plasmoid.configuration.barColor;
                }

                ctx.fillRect(x, y, barW, h);
            }
        }

        // Перерисовка при изменении данных
        Connections {
            target: root
            function onBarValuesChanged() {
                canvas.requestPaint();
            }
            function onFadeFactorChanged() {
                canvas.requestPaint();
            }
        }
    }

    // === Прототип: тестовая синусоида ===
    // Заменить на CAVA output
    Timer {
        id: testTimer
        interval: 16 // ~60fps
        running: true
        repeat: true
        onTriggered: {
            const count = Plasmoid.configuration.barCount;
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
