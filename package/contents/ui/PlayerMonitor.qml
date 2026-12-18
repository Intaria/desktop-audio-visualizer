/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.plasma.private.mpris as Mpris

// MPRIS-гейт сессии через мультиплексер (агрегатор активного плеера).
//
// Пробуждение мгновенное (DBus-сигнал), засыпание липкое — 3 секунды
// устойчивого «не играет». Фликеры статуса MPRIS (пересборка строк
// фильтра, транзиентные состояния) короче окна и не доходят до
// рендера. Цена позднего закрытия нулевая: к моменту срабатывания
// звук уже молчит и бары уже опущены данными, а не гейтом.
Item {
    id: player

    property bool playing: false
    property bool alive: false

    Mpris.Mpris2Model {
        id: mprisModel
    }

    // истинные статусы мультиплексера
    readonly property bool _playingRaw: mprisModel.currentPlayer
        && mprisModel.currentPlayer.playbackStatus === Mpris.PlaybackStatus.Playing
    readonly property bool _aliveRaw: mprisModel.currentPlayer
        && mprisModel.currentPlayer.playbackStatus !== Mpris.PlaybackStatus.Stopped

    on_PlayingRawChanged: {
        if (_playingRaw) {
            playing = true;
            playingStick.stop();
        } else {
            playingStick.restart();
        }
    }

    on_AliveRawChanged: {
        if (_aliveRaw) {
            alive = true;
            aliveStick.stop();
        } else {
            aliveStick.restart();
        }
    }

    Timer {
        id: playingStick
        interval: 3000
        onTriggered: if (!player._playingRaw) player.playing = false
    }

    Timer {
        id: aliveStick
        interval: 3000
        onTriggered: if (!player._aliveRaw) player.alive = false
    }

    onPlayingChanged: console.log("CAVA: MPRIS playing=" + playing)
    onAliveChanged: console.log("CAVA: MPRIS alive=" + alive)
}
