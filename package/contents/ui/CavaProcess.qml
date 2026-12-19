/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support

Item {
    id: cava

    property int barCount: 50
    property bool running: false
    property var values: []
    // быстрый поллинг (32мс) пока true — внешний гейт рендера
    property bool fastPoll: false
    // temporal-сглаживание CAVA (0-100), применяется при старте
    property int noiseReduction: 30
    // метка времени последних данных (watchdog сенсора)
    property real lastDataMs: 0

    readonly property string configPath: "/tmp/opencode/cava-config"
    readonly property string outputPath: "/tmp/opencode/cava-output"
    readonly property string unitName: "cava-visualizer"

    // Debounce: серия вызовов start() схлопывается в один запуск
    function start() {
        startDebounce.restart();
    }

    function stop() {
        startDebounce.stop();
        startReaderDelay.stop();
        reader.connectedSources = [];
        runner.connectedSources = ["bash -c 'systemctl --user stop " + unitName
            + " 2>/dev/null; rm -f " + outputPath + "'"];
        running = false;
        values = [];
    }

    function _doStart() {
        // autosens=0: быстрая нормализация CAVA давала инверсию громкости
        // (на припеве бары падали) и медленно съедала усиление на всегда
        // включённом сенсоре. Громкость нормализует медленная АРУ в main.qml
        const config = "[general]\nframerate=60\nbars=" + barCount
            + "\nautosens=0\n\n[smoothing]\nnoise_reduction="
            + Math.max(0, Math.min(100, noiseReduction)) + "\n\n"
            + "[input]\nmethod=pipewire\n\n[output]\nmethod=raw\n"
            + "raw_target=/dev/stdout\ndata_format=ascii\n"
            + "ascii_max_range=1000\nchannels=mono\nbit_format=8bit\n";
        const encoded = Qt.btoa(config);

        // Одна команда: стоп старого юнита (синхронно) → конфиг → старт CAVA
        // PartOf: CAVA останавливается вместе с юнитом шелла (нет сирот),
        // но не требует его активности — сессия может жить вне systemd
        // (plasmashell --replace), BindsTo в такой сессии убивал CAVA мгновенно
        const cmd = "bash -c 'systemctl --user stop " + unitName + " 2>/dev/null; "
            + "echo " + encoded + " | base64 -d > " + configPath + "; "
            + "rm -f " + outputPath + "; "
            + "systemd-run --user --unit=" + unitName
            + " --property=PartOf=plasma-plasmashell.service bash -c \"cava -p "
            + configPath + " >> " + outputPath + " 2>/dev/null\"'";
        runner.connectedSources = [cmd];

        running = true;
        lastDataMs = Date.now();
        startReaderDelay.restart();
    }

    // Чтение: последняя строка + ротация файла при превышении лимита
    function _readerCmd() {
        return "bash -c 'tail -1 " + outputPath + " 2>/dev/null; "
            + "[ $(stat -c %s " + outputPath + " 2>/dev/null || echo 0) -le 524288 ] "
            + "|| truncate -s 0 " + outputPath + "'";
    }

    // Debounce: ждём всплеска start()-вызовов (resize + initial overlap)
    Timer {
        id: startDebounce
        interval: 400
        onTriggered: cava._doStart()
    }

    // Задержка: CAVA запущен → подключаем reader
    Timer {
        id: startReaderDelay
        interval: 500
        onTriggered: {
            reader.connectedSources = [cava._readerCmd()];
        }
    }

    // Выполнитель команд: systemd-run для CAVA
    Plasma5Support.DataSource {
        id: runner
        engine: "executable"
        interval: 0

        onNewData: (sourceName, data) => {
            const code = data["exit code"] ?? 0;
            if (code !== 0) {
                console.log("CAVA: launch failed, exit=" + code);
            }
            runner.disconnectSource(sourceName);
        }
    }

    // Reader: DataSource с reconnect через Timer
    Plasma5Support.DataSource {
        id: reader
        engine: "executable"
        interval: 0

        onNewData: (sourceName, data) => {
            reader.disconnectSource(sourceName);

            let output = (data["stdout"] || "").trim();
            if (output.length === 0) {
                pollDelay.restart();
                return;
            }

            const lines = output.split("\n").filter(l => l.trim().length > 0);
            if (lines.length === 0) {
                pollDelay.restart();
                return;
            }
            output = lines[lines.length - 1].trim();

            if (output.endsWith(";")) {
                output = output.slice(0, -1);
            }

            const parts = output.split(";");

            // неполный кадр: CAVA пишет строку прямо сейчас, tail поймал
            // обрезок — усечённый массив уронил бы все бары правее среза
            if (parts.length < cava.barCount) {
                pollDelay.restart();
                return;
            }

            const vals = [];
            for (let i = 0; i < cava.barCount; i++) {
                vals.push(parseInt(parts[i], 10) || 0);
            }

            cava.values = vals;
            cava.lastDataMs = Date.now();

            pollDelay.restart();
        }
    }

    // Reconnect через Timer (не внутри onNewData — иначе stack overflow).
    // Адаптивно: рендер активен — 32мс, иначе — 200мс
    Timer {
        id: pollDelay
        interval: cava.fastPoll ? 32 : 200
        onTriggered: {
            if (cava.running) {
                reader.connectSource(cava._readerCmd());
            }
        }
    }

    // Watchdog: сенсор всегда пишет кадры (60fps, даже тишину).
    // Нет данных 3с при running — сенсор убит снаружи (рестарт сессии,
    // потерянная гонка) — перезапускаем, дебаунс схлопывает всплески
    Timer {
        id: watchdog
        interval: 3000
        repeat: true
        running: cava.running
        onTriggered: {
            if (Date.now() - cava.lastDataMs > 3000) {
                console.log("CAVA: sensor stalled, restarting");
                cava.start();
            }
        }
    }

    Component.onDestruction: {
        runner.connectedSources = ["bash -c 'systemctl --user stop " + unitName + " 2>/dev/null'"];
    }
}
