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
        suppressMaximizedClasses: root.suppressMaximizedClasses
    }

    // Сенсор: CAVA всегда запущен (autosens не сбрасывается),
    // рендер gated по MPRIS — неиграющий плеер не пропускает данные
    CavaProcess {
        id: cavaProcess
        barCount: root.barCount + root.spectrumOffset
        // быстрый поллинг пока данные рендерятся или бары затухают
        fastPoll: playerMonitor.playing || root.barsDecaying
        noiseReduction: Plasmoid.configuration.noiseReduction ?? 30

        onValuesChanged: {
            if (Plasmoid.configuration.testMode ?? true) {
                return;
            }
            if (playerMonitor.playing) {
                root.barValues = root.agcValues(values.slice(root.spectrumOffset));
            } else {
                // сессия не играет: данные не рендерятся — бары опущены
                root.barValues = new Array(root.barCount).fill(0);
            }
        }
    }

    // Классы развёрнутых (оконный режим) окон, глушащих визуализатор
    readonly property var suppressMaximizedClasses: {
        const raw = Plasmoid.configuration.suppressMaximizedClasses || "";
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
        || (sourceShown && !fullscreenMonitor.suppressed)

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
        width: root.screenGeometry.width
        height: root.height
        visible: false

        // сдвиг контента: положительный Y — вниз, X — вправо.
        // anchorY прижимает бары к нижней границе экрана, куда бы
        // containment ни поставил item (snap-сетка folder-view,
        // strut-ы панелей, репозиция при изменениях) — ручной
        // offsetY остаётся точной подстройкой от «впритык».
        // -availX компенсирует регион контейнера без панелей: бары идут
        // от края экрана независимо от панелей
        transform: Translate {
            x: root.offsetX - root.availX
            y: root.anchorY + root.offsetY
        }

        sourceComponent: root.visualizerStyle === "blocks"
            ? blocksComponent : barsComponent
    }

    // === Общие вычисления ===
    readonly property int barWidth: Math.max(2, Plasmoid.configuration.barWidth || 8)
    readonly property int barGap: Math.max(0, Plasmoid.configuration.barGap ?? 2)
    readonly property int barCount: Math.max(4,
        Math.floor(root.screenGeometry.width / (barWidth + barGap)))

    // Сдвиг спектра: суб-бас (20-60Гц) не имеет контента в музыке —
    // CAVA считает barCount + offset баров, QML пропускает мёртвую зону
    readonly property int spectrumOffset: Math.floor(barCount / 20)

    readonly property real barOpacity: Math.max(0.1,
        Math.min(1.0, (Plasmoid.configuration.barOpacity ?? 0.8)))

    // === Стиль и зеркалирование ===
    readonly property string visualizerStyle: Plasmoid.configuration.visualizerStyle === "blocks"
        ? "blocks" : "bars"
    readonly property bool mirror: Plasmoid.configuration.mirror ?? false
    readonly property bool mirrorEnabled: mirror
    readonly property string mirrorDirection: Plasmoid.configuration.mirrorDirection || "fromCenter"

    // === Положение контента (сдвиг контента внутри бокса) ===
    readonly property int offsetX: Math.max(-100,
        Math.min(100, Plasmoid.configuration.offsetX ?? 0))
    readonly property int offsetY: Math.max(-100,
        Math.min(100, Plasmoid.configuration.offsetY ?? 0))
    // левый отступ региона контейнера от края экрана (ширина левой панели)
    readonly property int availX: Plasmoid.containment?.availableScreenRect?.x ?? 0
    // авто-якорь низа: сколько контенту не хватает до нижней границы экрана
    readonly property int anchorY: Math.round(
        root.screenGeometry.height - (root.Kirigami.ScenePosition.y + root.height))

    // === Цвета ===
    readonly property string colorMode: Plasmoid.configuration.colorMode || "gradient"
    readonly property color barColor: Plasmoid.configuration.barColor || "#7aa2f7"
    readonly property color barColor2: Plasmoid.configuration.barColor2 || "#bb9af7"
    property var randomHues: []
    onBarCountChanged: randomHues = Colors.buildHues(barCount)

    // === Медленная АРУ: громкость прослушивания нормализуется (~20с),
    // динамика внутри трека (куплет → припев) сохраняется полностью ===
    property real agcPeak: 0
    property bool agcInit: false
    readonly property real agcFloor: 15
    readonly property int peakTarget: Math.max(30,
        Math.min(95, Plasmoid.configuration.peakTarget ?? 65))

    function agcValues(vals) {
        let peak = 0;
        for (let i = 0; i < vals.length; i++) {
            if (vals[i] > peak) {
                peak = vals[i];
            }
        }
        if (peak > 0) {
            if (!agcInit) {
                agcPeak = peak;
                agcInit = true;
            } else {
                agcPeak += (peak - agcPeak) * 0.002;
            }
        }
        const gain = peakTarget / Math.max(agcPeak, agcFloor);
        const result = new Array(vals.length);
        for (let i = 0; i < vals.length; i++) {
            const v = vals[i] * gain;
            result[i] = v > 100 ? 100 : v;
        }
        return result;
    }

    // === Kwybars smoothing: быстрая атака, плавный спад ===
    readonly property real attackAlpha: Math.max(0.1,
        Math.min(0.95, Plasmoid.configuration.attack ?? 0.75))
    readonly property real releaseAlpha: Math.max(0.05,
        Math.min(0.9, Plasmoid.configuration.release ?? 0.35))

    property var smoothed: []
    function updateSmoothed() {
        const raw = barValues;
        const prev = smoothed;
        const result = [];
        for (let i = 0; i < raw.length; i++) {
            const p = prev[i] || 0;
            const r = raw[i] || 0;
            let v = p + (r - p) * (r > p ? attackAlpha : releaseAlpha);
            // мёртвая зона: экспоненциальное затухание не достигает нуля —
            // нижний сегмент блоков светился бы вечно
            if (v < 0.75) {
                v = 0;
            }
            result.push(v);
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
        // noise_reduction применяется при старте CAVA — рестартуем
        function onNoiseReductionChanged() {
            if (!Plasmoid.configuration.testMode) {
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
