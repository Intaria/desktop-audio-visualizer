/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.private.mpris as Mpris

// MPRIS-монитор (модель plasmusic): событийный, без поллинга.
// Mpris2Model из plasma-workspace подписан на DBus-сигналы
// (NameOwnerChanged + PropertiesChanged) — строки обновляются мгновенно.
// Строка 0 — мультиплексер (агрегатор активного плеера), 1..N — плееры.
Item {
    id: player

    property bool playing: false
    property bool alive: false

    // Mpris2SourceModel::ContainerRole — контейнер плеера в строке
    readonly property int containerRole: Qt.UserRole + 1

    Mpris.Mpris2Model {
        id: mprisModel
        onRowsInserted: player._update()
        onRowsRemoved: player._update()
        onDataChanged: player._update()
        Component.onCompleted: player._update()
    }

    function _update() {
        const n = mprisModel.rowCount();
        const newAlive = n > 1;
        let anyPlaying = false;
        for (let i = 1; i < n; i++) {
            const c = mprisModel.data(mprisModel.index(i, 0), containerRole);
            if (c && c.playbackStatus === Mpris.PlaybackStatus.Playing) {
                anyPlaying = true;
                break;
            }
        }
        if (playing !== anyPlaying || alive !== newAlive) {
            playing = anyPlaying;
            alive = newAlive;
            console.log("CAVA: MPRIS playing=" + playing + " alive=" + alive);
        }
    }
}
