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
    property bool idle: true

    readonly property string configPath: "/tmp/opencode/cava-config"
    readonly property string outputPath: "/tmp/opencode/cava-output"
    readonly property string unitName: "cava-visualizer"

    // === Управление CAVA ===

    function start() {
        _stopSystemd();
        _writeConfig();
        startDelay.restart();
    }

    function stop() {
        reader.connectedSources = [];
        _stopSystemd();
        running = false;
        values = [];
    }

    function _stopSystemd() {
        runner.connectedSources = [];
        runner.connectedSources = ["bash -c 'systemctl --user stop cava-visualizer* 2>/dev/null; pkill -f \"cava.*cava-config\" 2>/dev/null; rm -f " + outputPath + "'"];
    }

    function _writeConfig() {
        const config = "[general]\nframerate=60\nbars=" + barCount
            + "\nlower_cutoff_freq=50"
            + "\nautosens=1\n\n[input]\nmethod=pipewire\n\n[output]\n"
            + "method=raw\nraw_target=/dev/stdout\ndata_format=ascii\n"
            + "ascii_max_range=100\nchannels=mono\nbit_format=8bit\n";
        const encoded = Qt.btoa(config);
        runner.connectedSources = ["bash -c 'echo " + encoded + " | base64 -d > " + configPath + "'"];
    }

    function _startCava() {
        runner.connectedSources = ["bash -c 'systemd-run --user --unit=" + unitName
            + " bash -c \"cava -p " + configPath + " > " + outputPath + " 2>/dev/null\"'"];
        running = true;
        cavaStartDelay.restart();
    }

    // Задержка перед запуском CAVA (после записи конфига)
    Timer {
        id: startDelay
        interval: 100
        onTriggered: cava._startCava()
    }

    // Задержка: CAVA запущен → подключаем reader
    Timer {
        id: cavaStartDelay
        interval: 500
        onTriggered: {
            // Подключаем reader — он будет сам опрашивать через onNewData
            reader.connectedSources = ["bash -c 'tail -1 " + cava.outputPath + " 2>/dev/null'"];
        }
    }

    // === Reader: DataSource с auto-reconnect ===
    // Паттерн: onNewData → disconnect → connect → движок перезапускает команду
    Plasma5Support.DataSource {
        id: reader
        engine: "executable"
        interval: 0

        onNewData: (sourceName, data) => {
            reader.disconnectSource(sourceName);

            // Парсим данные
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
            let anyNonZero = false;
            for (let i = 0; i < parts.length && i < cava.barCount; i++) {
                const v = parseInt(parts[i], 10) || 0;
                vals.push(v);
                if (v > 0) anyNonZero = true;
            }

            cava.values = vals;
            cava.idle = !anyNonZero;

            // Reconnect через Timer (не здесь — иначе stack overflow)
            pollDelay.restart();
        }
    }

    // Задержка перед повторным чтением (прерывает рекурсию)
    Timer {
        id: pollDelay
        interval: 32
        onTriggered: {
            if (cava.running) {
                reader.connectSource("bash -c 'tail -1 " + cava.outputPath + " 2>/dev/null'");
            }
        }
    }

    // One-shot runner для команд запуска/остановки
    Plasma5Support.DataSource {
        id: runner
        engine: "executable"
        interval: 0
    }

    Component.onDestruction: {
        _stopSystemd();
    }
}
