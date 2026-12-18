/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support

// CAVA через фоновый процесс + периодическое чтение из файла
Item {
    id: cava

    property int barCount: 50
    property bool running: false
    property var values: []
    property bool idle: true

    readonly property string configPath: "/tmp/opencode/cava-config"
    readonly property string outputPath: "/tmp/opencode/cava-output"

    // CAVA конфиг: pipewire input, ASCII output на stdout
    function writeConfig() {
        const config = "[general]\n"
            + "framerate=60\n"
            + "bars=" + barCount + "\n"
            + "autosens=1\n\n"
            + "[input]\n"
            + "method=pipewire\n\n"
            + "[output]\n"
            + "method=raw\n"
            + "raw_target=/dev/stdout\n"
            + "data_format=ascii\n"
            + "ascii_max_range=100\n"
            + "channels=mono\n"
            + "bit_format=8bit\n";

        starter.connectedSources = [];
        starter.connectedSources = ["bash -c 'cat > " + configPath + " << CAVAEOF\n"
            + config + "CAVAEOF'"];
    }

    function start() {
        stop();
        writeConfig();

        // Небольшая задержка — конфиг должен записаться
        startDelay.restart();
    }

    function stop() {
        pollTimer.stop();
        reader.connectedSources = [];
        starter.connectedSources = ["bash -c 'pkill -f \"cava.*" + configPath + "\" 2>/dev/null; rm -f " + outputPath + "'"];
        starter.connectedSources = [];
        running = false;
        values = [];
    }

    // Задержка перед запуском CAVA (после записи конфига)
    Timer {
        id: startDelay
        interval: 100
        onTriggered: {
            // Запускаем CAVA в фоне
            starter.connectedSources = [];
            starter.connectedSources = ["bash -c 'nohup cava -p " + cava.configPath
                + " > " + cava.outputPath + " 2>/dev/null &'"];
            running = true;

            // Начинаем читать
            cavaStartReadDelay.restart();
        }
    }

    // Ещё одна задержка — CAVA должен успеть начать писать
    Timer {
        id: cavaStartReadDelay
        interval: 300
        onTriggered: {
            pollTimer.start();
        }
    }

    // Читаем последнюю строку из output файла
    Timer {
        id: pollTimer
        interval: 16 // ~60fps
        repeat: true
        onTriggered: {
            reader.connectedSources = [];
            reader.connectedSources = ["bash -c 'tail -1 " + cava.outputPath + " 2>/dev/null'"];
        }
    }

    // DataSource для запуска/остановки команд
    Plasma5Support.DataSource {
        id: starter
        engine: "executable"
        interval: 0
    }

    // DataSource для чтения данных
    Plasma5Support.DataSource {
        id: reader
        engine: "executable"
        interval: 0

        onNewData: (sourceName, data) => {
            let output = (data["stdout"] || "").trim();
            if (output.length === 0) return;

            // Берём последнюю строку
            const lines = output.split("\n");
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
        }
    }

    Component.onDestruction: {
        stop();
    }
}
