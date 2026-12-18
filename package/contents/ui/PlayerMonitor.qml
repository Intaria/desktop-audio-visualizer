/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support

// MPRIS-монитор (модель plasmusic):
// 2 — есть играющий плеер (пробуждение)
// 1 — плеер зарегистрирован, но не играет (пауза — виджет жив)
// 0 — плееров нет (источник закрыт — виджет прячется)
Item {
    id: player

    property bool playing: false
    property bool alive: false

    readonly property string scriptPath: "/tmp/opencode/cava-mpris-check.sh"

    Component.onCompleted: {
        const script = "#!/bin/bash\n"
            + "players=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus "
            + "org.freedesktop.DBus ListNames 2>/dev/null | tr -d '\"' | "
            + "grep -o 'org.mpris.MediaPlayer2[a-zA-Z0-9.]*' | sort -u)\n"
            + "if [ -z \"$players\" ]; then\n"
            + "    echo 0\n"
            + "    exit 0\n"
            + "fi\n"
            + "for n in $players; do\n"
            + "    if busctl --user get-property \"$n\" /org/mpris/MediaPlayer2 "
            + "org.mpris.MediaPlayer2.Player PlaybackStatus 2>/dev/null | grep -q Playing; then\n"
            + "        echo 2\n"
            + "        exit 0\n"
            + "    fi\n"
            + "done\n"
            + "echo 1\n";
        writer.connectedSources = ["bash -c 'echo " + Qt.btoa(script)
            + " | base64 -d > " + scriptPath + "'"];
        firstPoll.restart();
    }

    function _poll() {
        poller.connectedSources = ["bash " + scriptPath];
    }

    // Первый опрос сразу после записи скрипта
    Timer {
        id: firstPoll
        interval: 300
        onTriggered: player._poll()
    }

    Plasma5Support.DataSource {
        id: writer
        engine: "executable"
        interval: 0

        onNewData: (sourceName, data) => writer.disconnectSource(sourceName)
    }

    Plasma5Support.DataSource {
        id: poller
        engine: "executable"
        interval: 0

        onNewData: (sourceName, data) => {
            poller.disconnectSource(sourceName);
            const out = (data["stdout"] || "").trim();
            const wasPlaying = player.playing;
            const wasAlive = player.alive;
            player.playing = out === "2";
            player.alive = out !== "0";
            if (player.playing !== wasPlaying || player.alive !== wasAlive) {
                console.log("CAVA: MPRIS playing=" + player.playing
                    + " alive=" + player.alive);
            }
            pollDelay.restart();
        }
    }

    Timer {
        id: pollDelay
        interval: 2000
        onTriggered: player._poll()
    }
}
