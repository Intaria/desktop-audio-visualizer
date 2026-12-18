/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.private.mpris as Mpris

// MPRIS-монитор через мультиплексер — агрегатор активного плеера.
// Чтение статуса по строкам модели гонялось с пересборкой фильтра
// (invalidateRowsFilter на каждый dataChanged — фликер playing).
// Статус мультиплексера обновляется только по реальным событиям.
Item {
    id: player

    property bool playing: false

    Mpris.Mpris2Model {
        id: mprisModel
    }

    // играющий плеер есть
    readonly property bool _playingRaw: mprisModel.currentPlayer
        && mprisModel.currentPlayer.playbackStatus === Mpris.PlaybackStatus.Playing

    on_PlayingRawChanged: {
        if (_playingRaw) {
            playing = true;
            playingDebounce.stop();
        } else {
            playingDebounce.restart();
        }
    }

    // короткие ложные «не играет» не проходят
    Timer {
        id: playingDebounce
        interval: 400
        onTriggered: if (!player._playingRaw) player.playing = false
    }

    // источник жив: пауза или игра; Stopped/отсутствие — закрыт
    readonly property bool alive: mprisModel.currentPlayer
        && mprisModel.currentPlayer.playbackStatus !== Mpris.PlaybackStatus.Stopped

    onPlayingChanged: console.log("CAVA: MPRIS playing=" + playing)
    onAliveChanged: console.log("CAVA: MPRIS alive=" + alive)
}
