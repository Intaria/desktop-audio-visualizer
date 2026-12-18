/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.plasma5support as Plasma5Support

// MPRIS-монитор: есть ли зарегистрированный плеер (живой источник звука).
// Присутствие самого звука определяется данными CAVA (audioPresent) —
// здесь только гистерезис «источник жив»: пауза не прячет виджет,
// полное закрытие плеера — прячет.
Item {
    id: player

    property bool hasPlayer: false

    readonly property string scriptPath: "/tmp/opencode/cava-mpris-check.sh"

    Component.onCompleted: {
        const script = "#!/bin/bash\n"
            + "if busctl --user call org.freedesktop.DBus /org/freedesktop/DBus "
            + "org.freedesktop.DBus ListNames 2>/dev/null | tr -d '\"' | "
            + "grep -q 'org.mpris.MediaPlayer2'; then\n"
            + "    echo 1\n"
            + "else\n"
            + "    echo 0\n"
            + "fi\n";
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
            const was = player.hasPlayer;
            player.hasPlayer = (data["stdout"] || "").trim() === "1";
            if (player.hasPlayer !== was) {
                console.log("CAVA: MPRIS player " + (player.hasPlayer ? "registered" : "gone"));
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
