/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support

// MPRIS-монитор: любой плеер в состоянии Playing?
// Поллинг busctl через executable engine — MPRIS-dataengine в Plasma 6 отсутствует
Item {
    id: player

    property bool playing: false

    readonly property string scriptPath: "/tmp/opencode/cava-mpris-check.sh"

    Component.onCompleted: {
        const script = "#!/bin/bash\n"
            + "for n in $(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus "
            + "org.freedesktop.DBus ListNames 2>/dev/null | tr -d '\"' | "
            + "grep -o 'org.mpris.MediaPlayer2[a-zA-Z0-9.]*' | sort -u); do\n"
            + "    if busctl --user get-property \"$n\" /org/mpris/MediaPlayer2 "
            + "org.mpris.MediaPlayer2.Player PlaybackStatus 2>/dev/null | grep -q Playing; then\n"
            + "        echo 1\n"
            + "        exit 0\n"
            + "    fi\n"
            + "done\n"
            + "echo 0\n";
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
            const wasPlaying = player.playing;
            player.playing = (data["stdout"] || "").trim() === "1";
            if (player.playing !== wasPlaying) {
                console.log("CAVA: MPRIS playing=" + player.playing);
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
