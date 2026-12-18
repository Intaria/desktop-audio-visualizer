/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.taskmanager as TaskManager

// Fullscreen-монитор: активное окно в fullscreen?
// Паттерн из KDE notificationmanager FullscreenTracker:
// activeTaskChanged + dataChanged → проверка роли IsFullScreen
Item {
    id: monitor

    property bool fullscreenActive: false
    property var excludedClasses: []

    TaskManager.TasksModel {
        id: tasksModel
        filterMinimized: true
        filterHidden: true

        onActiveTaskChanged: monitor._update()
        onDataChanged: monitor._update()
        Component.onCompleted: monitor._update()
    }

    onExcludedClassesChanged: _update()

    function _update() {
        const activeIdx = tasksModel.activeTask;
        if (!activeIdx) {
            fullscreenActive = false;
            return;
        }

        const isFs = tasksModel.data(activeIdx,
            TaskManager.AbstractTasksModel.IsFullScreen) === true;
        const appId = String(tasksModel.data(activeIdx,
            TaskManager.AbstractTasksModel.AppId) || "").toLowerCase();
        const short = appId.split(".").pop();
        const excluded = excludedClasses.some(e => e === appId || e === short);

        const was = fullscreenActive;
        fullscreenActive = isFs && !excluded;
        if (fullscreenActive !== was) {
            console.log("CAVA: fullscreen=" + fullscreenActive
                + (isFs ? " (appId=" + appId + ")" : ""));
        }
    }
}
