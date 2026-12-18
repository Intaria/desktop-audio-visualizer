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
    property bool audioPresent: false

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
        audioPresent = false;
    }

    function _doStart() {
        const config = "[general]\nframerate=60\nbars=" + barCount
            + "\nautosens=1\n\n[smoothing]\nmonstercat=2.5\nnoise_reduction=30\n\n"
            + "[input]\nmethod=pipewire\n\n[output]\nmethod=raw\n"
            + "raw_target=/dev/stdout\ndata_format=ascii\n"
            + "ascii_max_range=100\nchannels=mono\nbit_format=8bit\n";
        const encoded = Qt.btoa(config);

        // Одна команда: стоп старого юнита (синхронно) → конфиг → старт CAVA
        // BindsTo: CAVA умирает вместе с plasmashell — нет сирот при краше
        // Append (>>): после truncate O_APPEND пишет с нуля — файл ограничен
        const cmd = "bash -c 'systemctl --user stop " + unitName + " 2>/dev/null; "
            + "echo " + encoded + " | base64 -d > " + configPath + "; "
            + "rm -f " + outputPath + "; "
            + "systemd-run --user --unit=" + unitName
            + " --property=BindsTo=plasma-plasmashell.service bash -c \"cava -p "
            + configPath + " >> " + outputPath + " 2>/dev/null\"'";
        runner.connectedSources = [cmd];

        running = true;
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
            const vals = [];
            for (let i = 0; i < parts.length && i < cava.barCount; i++) {
                vals.push(parseInt(parts[i], 10) || 0);
            }

            cava.values = vals;
            cava.audioPresent = vals.some(v => v > 2);

            pollDelay.restart();
        }
    }

    // Reconnect через Timer (не внутри onNewData — иначе stack overflow).
    // Адаптивно: звук есть — 32мс, тишина — 200мс (детект пробуждения)
    Timer {
        id: pollDelay
        interval: cava.audioPresent ? 32 : 200
        onTriggered: {
            if (cava.running) {
                reader.connectSource(cava._readerCmd());
            }
        }
    }

    Component.onDestruction: {
        runner.connectedSources = ["bash -c 'systemctl --user stop " + unitName + " 2>/dev/null'"];
    }
}
