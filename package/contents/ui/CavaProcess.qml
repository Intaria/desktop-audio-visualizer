/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support

// CAVA через systemd-run (не умирает) + XMLHttpRequest для чтения
Item {
    id: cava

    property int barCount: 50
    property bool running: false
    property var values: []
    property bool idle: true

    readonly property string configPath: "/tmp/opencode/cava-config"
    readonly property string outputPath: "/tmp/opencode/cava-output"
    readonly property string unitName: "cava-visualizer-" + barCount

    function _run(cmd) {
        runner.connectedSources = [];
        runner.connectedSources = [cmd];
    }

    function start() {
        _stopSystemd();
        _writeConfig();
        startDelay.restart();
    }

    function stop() {
        pollTimer.stop();
        _stopSystemd();
        running = false;
        values = [];
    }

    function _stopSystemd() {
        _run("bash -c 'systemctl --user stop " + unitName + " 2>/dev/null; rm -f " + outputPath + "'");
    }

    function _writeConfig() {
        const config = "[general]\nframerate=60\nbars=" + barCount
            + "\nautosens=1\n\n[input]\nmethod=pipewire\n\n[output]\n"
            + "method=raw\nraw_target=/dev/stdout\ndata_format=ascii\n"
            + "ascii_max_range=100\nchannels=mono\nbit_format=8bit\n";
        const encoded = Qt.btoa(config);
        _run("bash -c 'echo " + encoded + " | base64 -d > " + configPath + "'");
    }

    function _startCava() {
        _run("bash -c 'systemd-run --user --unit=" + unitName
            + " bash -c \"cava -p " + configPath + " > " + outputPath + " 2>/dev/null\"'");
        running = true;
        readDelay.restart();
    }

    // Задержка: конфиг записан → запускаем CAVA
    Timer {
        id: startDelay
        interval: 100
        onTriggered: cava._startCava()
    }

    // Задержка: CAVA запущен → начинаем читать
    Timer {
        id: readDelay
        interval: 500
        onTriggered: pollTimer.start()
    }

    // Чтение через XMLHttpRequest
    Timer {
        id: pollTimer
        interval: 32
        repeat: true
        onTriggered: cava._readFile()
    }

    function _readFile() {
        try {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", "file://" + outputPath, false);
            xhr.send();

            let output = (xhr.responseText || "").trim();
            if (output.length === 0) return;

            // Только последние 500 байт (файл растёт)
            if (output.length > 500) {
                output = output.substring(output.length - 500);
                const lastNewline = output.lastIndexOf("\n");
                if (lastNewline > 0) output = output.substring(lastNewline + 1);
            }

            const lines = output.split("\n").filter(l => l.trim().length > 0);
            if (lines.length === 0) return;
            output = lines[lines.length - 1].trim();

            if (output.endsWith(";")) {
                output = output.slice(0, -1);
            }

            const parts = output.split(";");
            const vals = [];
            let anyNonZero = false;
            for (let i = 0; i < parts.length && i < barCount; i++) {
                const v = parseInt(parts[i], 10) || 0;
                vals.push(v);
                if (v > 0) anyNonZero = true;
            }

            values = vals;
            idle = !anyNonZero;
        } catch (e) {
            // file:// может быть недоступен
        }
    }

    // One-shot command runner
    Plasma5Support.DataSource {
        id: runner
        engine: "executable"
        interval: 0
    }

    Component.onDestruction: {
        _stopSystemd();
    }
}
