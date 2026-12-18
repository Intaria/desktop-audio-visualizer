/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.plasmoid

// Запуск CAVA через DataSource engine "executable"
// CAVA выводит ASCII значения баров, разделённые точкой с запятой
Item {
    id: cava

    // === Параметры CAVA ===
    property int barCount: 50
    property int framerate: 60
    property bool running: false

    // === Выходные данные (0-100 per bar) ===
    property var values: []
    property bool idle: true
    property bool hasError: false
    property string error: ""

    // === CAVA конфиг ===
    readonly property string cavaConfig: "[general]\n"
        + "framerate=" + framerate + "\n"
        + "bars=" + barCount + "\n"
        + "autosens=1\n\n"
        + "[input]\n"
        + "method=pulse\n"
        + "source=default\n\n"
        + "[output]\n"
        + "method=raw\n"
        + "data_format=ascii\n"
        + "ascii_max_range=100\n"
        + "channels=mono\n"
        + "raw_target=/dev/stdout\n"

    // === Запуск через DataSource ===
    property string _sourceName: ""

    function start() {
        if (_sourceName !== "") {
            stop();
        }

        const command = "bash -c 'exec cava -p /dev/stdin <<EOF\n"
            + cavaConfig
            + "EOF'";

        dataSource.connectedSources = [];
        _sourceName = command;
        dataSource.connectedSources = [command];
        running = true;
    }

    function stop() {
        if (_sourceName !== "") {
            dataSource.connectedSources = [];
            _sourceName = "";
        }
        running = false;
        values = [];
        idle = true;
    }

    Plasma5Support.DataSource {
        id: dataSource
        engine: "executable"

        onNewData: (sourceName, data) => {
            if (sourceName !== cava._sourceName) return;

            const exitCode = data["exit code"];
            if (exitCode > 0) {
                cava.hasError = true;
                cava.error = data["stderr"] || "Unknown error";
                cava.stop();
                return;
            }

            let output = (data["stdout"] || "").trim();
            if (output.endsWith(";")) {
                output = output.slice(0, -1);
            }

            const parts = output.split(";");
            const vals = [];
            let anyNonZero = false;
            for (let i = 0; i < parts.length; i++) {
                const v = parseInt(parts[i], 10) || 0;
                vals.push(v);
                if (v > 0) anyNonZero = true;
            }

            cava.values = vals;
            cava.idle = !anyNonZero;
        }

        onSourceAdded: sourceName => {
            if (sourceName === cava._sourceName) {
                dataSource.connectSource(sourceName);
            }
        }
    }
}
