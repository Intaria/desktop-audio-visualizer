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
    onFastPollChanged: console.log('CAVA: fastPoll=' + fastPoll)

    // телеметрия реального интервала чтения (диагностика темпа)
    property real lastReadMs: 0
    property real readIntervalSum: 0
    property int readCount: 0

    function _noteRead() {
        const now = Date.now();
        if (lastReadMs > 0) {
            readIntervalSum += now - lastReadMs;
            readCount++;
            if (readCount >= 100) {
                console.log("CAVA: avg read interval="
                    + Math.round(readIntervalSum / readCount) + "ms (fastPoll=" + fastPoll + ")");
                readIntervalSum = 0;
                readCount = 0;
            }
        }
        lastReadMs = now;
    }

    // метка времени последней записи в файл (mtime, watchdog сенсора):
    // строки могут быть стейлыми при внешнем килле юнита — живость
    // определяется свежестью самого файла
    property real lastAliveMs: 0
    // счётчик неудачных пробуждений (бэкофф watchdog)
    property int watchdogFails: 0

    readonly property string runDir: "/tmp/desktop-audio-visualizer"
    readonly property string configPath: runDir + "/cava-config"
    readonly property string outputPath: runDir + "/cava-output"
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
            + "systemctl --user reset-failed " + unitName + " 2>/dev/null; "
            + "mkdir -p " + runDir + "; "
            + "echo " + encoded + " | base64 -d > " + configPath + "; "
            + "rm -f " + outputPath + "; "
            + "systemd-run --user --unit=" + unitName
            + " --property=PartOf=plasma-plasmashell.service bash -c \"cava -p "
            + configPath + " >> " + outputPath + " 2>/dev/null\"'";
        runner.connectedSources = [cmd];

        running = true;
        lastAliveMs = Date.now();
        startReaderDelay.restart();
    }

    // Чтение: последняя строка + mtime файла (живость сенсора).
    // Ротация вынесена в отдельный медленный цикл — команда поллинга
    // обязана быть лёгкой: она в горячем пути бита
    function _readerCmd() {
        return "bash -c 'tail -1 " + outputPath + " 2>/dev/null; "
            + "echo T$(stat -c %Y " + outputPath + " 2>/dev/null || echo 0)'";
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
            cava._noteRead();

            let output = (data["stdout"] || "").trim();
            if (output.length === 0) {
                pollDelay.restart();
                return;
            }

            const lines = output.split("\n").map(l => l.trim()).filter(l => l.length > 0);
            if (lines.length === 0) {
                pollDelay.restart();
                return;
            }

            // хвостовая строка T<mtime> — живость файла (обновляется каждой
            // записью CAVA, 60fps даже в тишине)
            if (lines[lines.length - 1].startsWith("T")) {
                const mtime = parseInt(lines[lines.length - 1].substring(1), 10) || 0;
                if (mtime > 0) {
                    cava.lastAliveMs = mtime * 1000;
                }
                lines.pop();
            }

            if (lines.length === 0) {
                pollDelay.restart();
                return;
            }
            output = lines[0];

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

            pollDelay.restart();
        }
    }

    // Reconnect через Timer (не внутри onNewData — иначе stack overflow).
    // Адаптивно: рендер активен — 20мс, иначе — 200мс.
    // Горячий путь бита: цикл = интервал + спавн команды (~12мс) ≈ 32мс
    Timer {
        id: pollDelay
        interval: cava.fastPoll ? 20 : 200
        onTriggered: {
            if (cava.running) {
                reader.connectSource(cava._readerCmd());
            }
        }
    }

    // Ротация файла вывода (лимит ОЗУ) — вне горячего пути
    Plasma5Support.DataSource {
        id: rotator
        engine: "executable"
        interval: 0

        onNewData: (sourceName, data) => rotator.disconnectSource(sourceName)
    }

    Timer {
        id: rotatorDelay
        interval: 2000
        repeat: true
        running: cava.running
        onTriggered: {
            rotator.connectedSources = ["bash -c '[ $(stat -c %s "
                + cava.outputPath + " 2>/dev/null || echo 0) -le 524288 ] "
                + "|| truncate -s 0 " + cava.outputPath + "'"];
        }
    }

    // Watchdog: CAVA пишет кадры в файл всегда (60fps, даже тишину).
    // Файл не обновляется 3с при running — сенсор убит снаружи (рестарт
    // сессии, внешний килл, потерянная гонка) — перезапускаем. Бэкофф:
    // первые 5 попыток быстро (транзиентные блипы), дальше раз в минуту —
    // при персистентном отказе фоновая нагрузка ~0. Живой кадр сбрасывает
    // счётчик и возвращает быстрые проверки
    Timer {
        id: watchdog
        interval: 3000
        repeat: true
        running: cava.running
        onTriggered: {
            if (Date.now() - cava.lastAliveMs > 3000) {
                cava.watchdogFails++;
                watchdog.interval = Math.min(3000 * Math.pow(2, cava.watchdogFails - 1), 60000);
                console.log("CAVA: sensor stalled, restart #" + cava.watchdogFails
                    + " (next in " + watchdog.interval + "ms)");
                cava.start();
                watchdog.restart();
            } else if (cava.watchdogFails > 0) {
                cava.watchdogFails = 0;
                watchdog.interval = 3000;
            }
        }
    }

    Component.onDestruction: {
        runner.connectedSources = ["bash -c 'systemctl --user stop " + unitName + " 2>/dev/null'"];
    }
}
