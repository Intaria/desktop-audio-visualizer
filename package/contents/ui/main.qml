/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

import "code/colors.js" as Colors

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

    // Сенсор: CAVA всегда запущен (autosens не сбрасывается),
    // рендер gated по MPRIS — неиграющий плеер не пропускает данные
    CavaProcess {
        id: cavaProcess
        barCount: root.barCount + root.spectrumOffset
        // быстрый поллинг пока данные рендерятся или бары затухают
        fastPoll: playerMonitor.playing || root.barsDecaying

        onValuesChanged: {
            if (Plasmoid.configuration.testMode ?? true) {
                return;
            }
            if (playerMonitor.playing) {
                // шум-гейт: остаточный шум CAVA в тишине (autosens поднимает
                // усиление) отсекается — не должно быть «моргания» и хвостов
                root.barValues = values.slice(root.spectrumOffset)
                    .map(v => v <= 5 ? 0 : v);
            } else {
                // пауза: данные не рендерятся — бары плавно опускаются
                root.barValues = new Array(root.barCount).fill(0);
            }
        }
    }

    readonly property var excludedClasses: {
        const raw = Plasmoid.configuration.excludedWindowClasses || "";
        return raw.split(",").map(s => s.trim().toLowerCase()).filter(s => s.length > 0);
    }

    // === Гейт видимости (модель plasmusic) ===
    // Пробуждение: плеер заиграл (MPRIS Playing).
    // Засыпание: источник полностью закрыт (MPRIS-имя исчезло).
    // Системные звуки и аудио без MPRIS гейт не открывают.
    property bool sourceShown: false

    function updateSourceGate() {
        if (playerMonitor.playing) {
            sourceShown = true;
        } else if (!playerMonitor.alive) {
            sourceShown = false;
        }
    }

    Connections {
        target: playerMonitor
        function onPlayingChanged() { root.updateSourceGate() }
        function onAliveChanged() { root.updateSourceGate() }
    }

    readonly property bool shouldRun: Plasmoid.configuration.testMode
        || (sourceShown && (!Plasmoid.configuration.hideOnFullscreen
            || !fullscreenMonitor.fullscreenActive))

    onShouldRunChanged: {
        if (shouldRun) {
            suppressTimer.stop();
            visualizer.visible = true;
            visualizer.opacity = 1;
            fadeFactor = 1;
            if (!Plasmoid.configuration.testMode && !cavaProcess.running) {
                cavaProcess.start();
            }
        } else {
            fadeFactor = 0;
            suppressTimer.restart();
        }
    }

    // Затухание завершено: прячем рендер, CAVA-сенсор продолжает работать
    Timer {
        id: suppressTimer
        interval: (Plasmoid.configuration.fadeDuration || 300) + 400
        onTriggered: {
            visualizer.opacity = 0;
            visualizer.visible = false;
        }
    }

    Loader {
        id: visualizer
        anchors.fill: parent
        visible: false

        sourceComponent: {
            switch (root.visualizerStyle) {
            case "blocks": return blocksComponent;
            case "line": return lineComponent;
            case "wave": return waveComponent;
            default: return barsComponent;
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

    // === Стиль и зеркалирование (legacy: "mirror" → бары + зеркало) ===
    readonly property string styleRaw: Plasmoid.configuration.visualizerStyle || "bars"
    readonly property string visualizerStyle: styleRaw === "mirror" ? "bars" : styleRaw
    readonly property bool mirror: (Plasmoid.configuration.mirror ?? false) || styleRaw === "mirror"
    // линия — единый контур, зеркалирование неприменимо
    readonly property bool mirrorEnabled: mirror && visualizerStyle !== "line"
    readonly property string mirrorDirection: Plasmoid.configuration.mirrorDirection || "fromCenter"

    // === Цвета ===
    readonly property string colorMode: Plasmoid.configuration.colorMode || "gradient"
    readonly property color barColor: Plasmoid.configuration.barColor || "#7aa2f7"
    readonly property color barColor2: Plasmoid.configuration.barColor2 || "#bb9af7"
    property var randomHues: []
    onBarCountChanged: randomHues = Colors.buildHues(barCount)

    // Градиент canvas по ширине для всех цветовых режимов.
    // Один путь с одним градиентом вместо посегментных штрихов — быстро.
    function canvasGradient(ctx, w, count) {
        if (colorMode === "solid") {
            return barColor;
        }
        const g = ctx.createLinearGradient(0, 0, w, 0);
        for (let i = 0; i < count; i++) {
            const t = count > 1 ? i / (count - 1) : 0;
            const c = colorMode === "gradient"
                ? Colors.lerp(barColor, barColor2, t)
                : Colors.colorAt(colorMode, barColor, i, count, randomHues);
            g.addColorStop(t, c);
        }
        return g;
    }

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

    // Бары ещё не опустились — поллинг держим быстрым, чтобы спуск
    // был плавным (иначе затухание идёт ступенями по 200мс)
    readonly property bool barsDecaying: {
        for (let i = 0; i < smoothed.length; i++) {
            if (smoothed[i] > 1) {
                return true;
            }
        }
        return false;
    }

    // === Стиль: Bars — колонны от анкера ===
    Component {
        id: barsComponent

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

                    readonly property real barLen: (root.smoothed[slot.index] || 0) / 100
                        * slot.height * 0.85 * root.fadeFactor
                    // высота анкерной части: целиком или половина при toCenter
                    readonly property real barLenA: !root.mirrorEnabled
                        || root.mirrorDirection === "fromCenter" ? barLen : barLen / 2

                    Rectangle {
                        id: barA
                        width: parent.width
                        radius: Math.min(width / 2, Plasmoid.configuration.barCornerRadius || 4)
                        opacity: root.barOpacity
                        height: slot.barLenA
                        y: !root.mirrorEnabled ? slot.height - height
                            : root.mirrorDirection === "fromCenter"
                                ? (slot.height - height) / 2 : 0

                        Behavior on height {
                            NumberAnimation {
                                duration: barA.height < slot.barLenA ? 50 : 150
                                easing.type: Easing.OutQuad
                            }
                        }

                        gradient: Gradient {
                            GradientStop {
                                position: 0
                                color: root.colorMode === "gradient" ? root.barColor
                                    : Colors.colorAt(root.colorMode, root.barColor,
                                        slot.index, root.barCount, root.randomHues)
                            }
                            GradientStop {
                                position: 1
                                color: root.colorMode === "gradient" ? root.barColor2
                                    : Colors.colorAt(root.colorMode, root.barColor,
                                        slot.index, root.barCount, root.randomHues)
                            }
                        }
                    }

                    // toCenter: нижняя половина — от нижнего края к центру
                    Rectangle {
                        id: barB
                        visible: root.mirrorEnabled && root.mirrorDirection === "toCenter"
                        width: parent.width
                        radius: Math.min(width / 2, Plasmoid.configuration.barCornerRadius || 4)
                        opacity: root.barOpacity
                        height: visible ? slot.barLen / 2 : 0
                        y: slot.height - height

                        Behavior on height {
                            NumberAnimation {
                                duration: barB.height < slot.barLen / 2 ? 50 : 150
                                easing.type: Easing.OutQuad
                            }
                        }

                        gradient: Gradient {
                            GradientStop {
                                position: 0
                                color: root.colorMode === "gradient" ? root.barColor
                                    : Colors.colorAt(root.colorMode, root.barColor,
                                        slot.index, root.barCount, root.randomHues)
                            }
                            GradientStop {
                                position: 1
                                color: root.colorMode === "gradient" ? root.barColor2
                                    : Colors.colorAt(root.colorMode, root.barColor,
                                        slot.index, root.barCount, root.randomHues)
                            }
                        }
                    }
                }
            }
        }
    }

    // === Стиль: Blocks — сегменты от анкера ===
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

                    readonly property int segLength: Plasmoid.configuration.segmentLength || 14
                    readonly property int segStep: segLength + 3
                    readonly property int segCount: Math.max(1, Math.floor(slot.height / segStep))
                    readonly property real barLen: (root.smoothed[slot.index] || 0) / 100
                        * slot.height * 0.85 * root.fadeFactor

                    Column {
                        id: column
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: {
                            if (!root.mirrorEnabled) return slot.height - height;
                            if (root.mirrorDirection === "fromCenter") return (slot.height - height) / 2;
                            return 0;
                        }
                        spacing: 3

                        Repeater {
                            model: slot.segCount

                            Rectangle {
                                id: block
                                required property int index
                                width: slot.width
                                height: slot.segLength
                                radius: 2
                                opacity: root.barOpacity

                                // no mirror: снизу вверх; fromCenter: от центра; toCenter: у краёв
                                visible: {
                                    const step = slot.segStep;
                                    if (!root.mirrorEnabled) {
                                        return (slot.segCount - 1 - block.index) * step < slot.barLen;
                                    }
                                    if (root.mirrorDirection === "fromCenter") {
                                        return Math.abs(block.index - (slot.segCount - 1) / 2) * step * 2 < slot.barLen;
                                    }
                                    return block.index * step < slot.barLen / 2
                                        || (slot.segCount - 1 - block.index) * step < slot.barLen / 2;
                                }

                                color: root.colorMode === "gradient"
                                    ? Colors.lerp(root.barColor, root.barColor2,
                                        block.index / Math.max(1, slot.segCount - 1))
                                    : Colors.colorAt(root.colorMode, root.barColor,
                                        slot.index, root.barCount, root.randomHues)
                            }
                        }
                    }
                }
            }
        }
    }

    // === Стиль: Line — лестница-кардиограмма (Square-геометрия luisbocanegra) ===
    Component {
        id: lineComponent

        Canvas {
            id: lineCanvas
            anchors.fill: parent

            Connections {
                target: root
                function onSmoothedChanged() { lineCanvas.requestPaint() }
                function onFadeFactorChanged() { lineCanvas.requestPaint() }
                function onColorModeChanged() { lineCanvas.requestPaint() }
                function onBarColorChanged() { lineCanvas.requestPaint() }
                function onBarColor2Changed() { lineCanvas.requestPaint() }
                function onRandomHuesChanged() { lineCanvas.requestPaint() }
                function onBarWidthChanged() { lineCanvas.requestPaint() }
                function onBarGapChanged() { lineCanvas.requestPaint() }
                function onBarOpacityChanged() { lineCanvas.requestPaint() }
            }

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const n = root.smoothed.length;
                if (n < 2) return;

                // тишина — линии нет (нулевые данные не рисуем плоскую линию)
                let any = false;
                for (let i = 0; i < n; i++) {
                    if ((root.smoothed[i] || 0) > 0) {
                        any = true;
                        break;
                    }
                }
                if (!any) return;

                const step = root.barWidth + root.barGap;
                const H = height;
                const amp = H * 0.85 * root.fadeFactor;

                ctx.lineWidth = root.barWidth;
                ctx.lineJoin = "miter";
                ctx.lineCap = "butt";
                ctx.globalAlpha = root.barOpacity;
                ctx.strokeStyle = root.canvasGradient(ctx, width, n);

                // лестница: горизонталь на уровне колонки + вертикальный шаг
                const yAt = i => H - (root.smoothed[i] || 0) / 100 * amp;
                ctx.beginPath();
                ctx.moveTo(step / 2, yAt(0));
                let prevY = yAt(0);
                for (let i = 1; i < n; i++) {
                    const x = i * step + step / 2;
                    const y = yAt(i);
                    ctx.lineTo(x, prevY);
                    ctx.lineTo(x, y);
                    prevY = y;
                }
                ctx.stroke();
            }
        }
    }

    // === Стиль: Wave — гладкая волна из редких точек (kwybars: 10-30 точек) ===
    Component {
        id: waveComponent

        Canvas {
            id: waveCanvas
            anchors.fill: parent

            Connections {
                target: root
                function onSmoothedChanged() { waveCanvas.requestPaint() }
                function onFadeFactorChanged() { waveCanvas.requestPaint() }
                function onColorModeChanged() { waveCanvas.requestPaint() }
                function onBarColorChanged() { waveCanvas.requestPaint() }
                function onBarColor2Changed() { waveCanvas.requestPaint() }
                function onRandomHuesChanged() { waveCanvas.requestPaint() }
                function onBarWidthChanged() { waveCanvas.requestPaint() }
                function onBarOpacityChanged() { waveCanvas.requestPaint() }
                function onMirrorEnabledChanged() { waveCanvas.requestPaint() }
                function onMirrorDirectionChanged() { waveCanvas.requestPaint() }
            }

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const n = root.smoothed.length;
                if (n < 4) return;

                // прореживание с усреднением групп: крупная гладкая волна
                const target = Math.max(8, Math.floor(width / 60));
                const stride = Math.max(1, Math.ceil(n / target));
                const groups = [];
                let any = false;
                for (let g = 0; g < n; g += stride) {
                    let sum = 0;
                    let cnt = 0;
                    for (let j = g; j < Math.min(g + stride, n); j++) {
                        sum += root.smoothed[j] || 0;
                        cnt++;
                    }
                    const v = sum / cnt;
                    groups.push(v);
                    if (v > 0) any = true;
                }
                if (!any) return;

                const H = height;
                const half = H * 0.85 / 2 * root.fadeFactor;
                const m = groups.length;
                const xw = width / (m - 1);

                // no mirror: огибающая от низа; fromCenter: конверт вокруг центра;
                // toCenter: кривые от краёв сходятся к центру
                const pointY = (i, side) => {
                    const v = groups[i] / 100;
                    if (!root.mirrorEnabled) {
                        return H - v * H * 0.85 * root.fadeFactor;
                    }
                    if (root.mirrorDirection === "fromCenter") {
                        return side === 0 ? H / 2 - v * half : H / 2 + v * half;
                    }
                    return side === 0 ? v * half : H - v * half;
                };

                ctx.lineWidth = root.barWidth;
                ctx.lineJoin = "round";
                ctx.lineCap = "round";
                ctx.globalAlpha = root.barOpacity;
                ctx.strokeStyle = root.canvasGradient(ctx, width, m);

                // гладкая кривая через середины (квадратичные Безье)
                const sides = root.mirrorEnabled ? [0, 1] : [0];
                for (const side of sides) {
                    ctx.beginPath();
                    ctx.moveTo(0, pointY(0, side));
                    let prevX = 0;
                    let prevY = pointY(0, side);
                    for (let i = 1; i < m; i++) {
                        const x = i * xw;
                        const y = pointY(i, side);
                        const midX = x - xw / 2;
                        const midY = (prevY + y) / 2;
                        ctx.quadraticCurveTo(prevX, prevY, midX, midY);
                        prevX = x;
                        prevY = y;
                    }
                    ctx.lineTo(prevX, prevY);
                    ctx.stroke();
                }
            }
        }
    }

    // Управление CAVA: старт/стоп только через testMode (сенсор всегда жив)
    Connections {
        target: Plasmoid.configuration
        function onTestModeChanged() {
            if (Plasmoid.configuration.testMode) {
                cavaProcess.stop();
            } else {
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
            if (!(Plasmoid.configuration.testMode ?? true)) {
                cavaProcess.start();
            }
        }
    }

    Timer {
        id: cavaResizeDelay
        interval: 300
        onTriggered: {
            if (!Plasmoid.configuration.testMode) {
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
