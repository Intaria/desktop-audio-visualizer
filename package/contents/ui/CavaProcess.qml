/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support

// CAVA через периодический shell: читаем последние данные из FIFO
Item {
    id: cava

    property int barCount: 50
    property bool running: false
    property var values: []
    property bool idle: true

    // FIFO для данных CAVA
    readonly property string fifoPath: "/tmp/opencode/cava-fifo-" + barCount

    // Запуск CAVA в фоне
    function start() {
        // Создаём FIFO и запускаем CAVA
        const setup = "mkfifo " + fifoPath + " 2>/dev/null; "
            + "pkill -f 'cava.*" + fifoPath + "' 2>/dev/null; "
            + "cava -p /dev/stdin < <(echo '" + cavaConfig + "') > " + fifoPath + " &";

        runner.connectedSources = ["bash -c '" + setup + "'"];
        pollTimer.start();
        running = true;
    }

    function stop() {
        pollTimer.stop();
        runner.connectedSources = [];
        reader.connectedSources = [];
        const kill = "pkill -f 'cava.*" + fifoPath + "' 2>/dev/null; rm -f " + fifoPath;
        runner.connectedSources = ["bash -c '" + kill + "'"];
        runner.connectedSources = [];
        running = false;
        values = [];
    }

    readonly property string cavaConfig: "[general]\nframerate=60\nbars=" + barCount
        + "\nautosens=1\n\n[input]\nmethod=pulse\nsource=default\n\n[output]\n"
        + "method=raw\ndata_format=ascii\nascii_max_range=100\nchannels=mono\nraw_target=stdout\n"

    // Читаем из FIFO (tail -1 берёт последнюю строку)
    Timer {
        id: pollTimer
        interval: 16
        repeat: true
        onTriggered: {
            reader.connectedSources = [];
            reader.connectedSources = ["bash -c 'tail -c 200 " + cava.fifoPath + " 2>/dev/null || echo ""'"];
        }
    }

    Plasma5Support.DataSource {
        id: runner
        engine: "executable"
        interval: 0
    }

    Plasma5Support.DataSource {
        id: reader
        engine: "executable"
        interval: 0

        onNewData: (sourceName, data) => {
            let output = (data["stdout"] || "").trim();
            if (output.length === 0) return;

            // Берём последнюю строку (CAVA может вывести несколько)
            const lines = output.split("\n");
            output = lines[lines.length - 1];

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
        }
    }
}
