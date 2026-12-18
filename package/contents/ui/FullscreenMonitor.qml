/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick

import org.kde.taskmanager as TaskManager

// Монитор подавления (паттерн KDE notificationmanager FullscreenTracker):
// activeTaskChanged + dataChanged → роли активного окна.
//
// Два механизма:
// 1. True-fullscreen окно (IsFullScreen — игнорирует maxpadd, весь экран):
//    виджет под ним не виден → подавляется всегда.
// 2. Окно в оконном режиме, развёрнутое (IsMaximized — сжимается maxpadd,
//    остаются зазоры): виджет чуть виден в зазорах → работает по умолчанию,
//    но классы из suppressMaximizedClasses глушат его от отвлечения.
Item {
    id: monitor

    property bool suppressed: false
    property var suppressMaximizedClasses: []

    TaskManager.TasksModel {
        id: tasksModel
        filterMinimized: true
        filterHidden: true

        onActiveTaskChanged: monitor._update()
        onDataChanged: monitor._update()
        Component.onCompleted: monitor._update()
    }

    onSuppressMaximizedClassesChanged: _update()

    function _update() {
        const activeIdx = tasksModel.activeTask;
        if (!activeIdx) {
            suppressed = false;
            return;
        }

        const isFs = tasksModel.data(activeIdx,
            TaskManager.AbstractTasksModel.IsFullScreen) === true;
        const isMax = tasksModel.data(activeIdx,
            TaskManager.AbstractTasksModel.IsMaximized) === true;
        const appId = String(tasksModel.data(activeIdx,
            TaskManager.AbstractTasksModel.AppId) || "").toLowerCase();
        const short = appId.split(".").pop();
        const listed = suppressMaximizedClasses
            .some(e => e === appId || e === short);

        const was = suppressed;
        suppressed = isFs || (isMax && listed);
        if (suppressed !== was) {
            console.log("CAVA: suppressed=" + suppressed
                + (isFs ? " (fullscreen, appId=" + appId + ")"
                    : " (maximized, appId=" + appId + ")"));
        }
    }
}
