// The notification service: the shell is the session's notification daemon
// (org.freedesktop.Notifications). Every notification is kept in "list",
// newest first, until it is dismissed or cleared; the newest also pop up as
// toasts (Toasts.qml) for a few seconds, unless do not disturb is on, which
// lets only urgent ones through. Do not disturb is the do_not_disturb
// setting.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Singleton {
    id: root

    readonly property bool doNotDisturb: Settings.values.do_not_disturb === "true"
    // Every kept notification, newest first.
    readonly property var list: server.trackedNotifications.values.slice().reverse()
    // Those showing as toasts now, newest first.
    property var toasts: []
    // Seconds a toast stays when the sender does not say.
    readonly property int defaultSeconds: 6

    function setDoNotDisturb(on) {
        Settings.save({ do_not_disturb: on });
    }

    // Takes a notification off the toasts; it stays in the list.
    function hideToast(notification) {
        toasts = toasts.filter(n => n !== notification);
    }

    function clearAll() {
        for (const n of list)
            n.dismiss();
        toasts = [];
    }

    NotificationServer {
        id: server
        keepOnReload: true
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        imageSupported: false
        persistenceSupported: true

        onNotification: notification => {
            notification.tracked = true;
            if (!root.doNotDisturb || notification.urgency === NotificationUrgency.Critical)
                root.toasts = [notification].concat(root.toasts).slice(0, 4);
            notification.closed.connect(() => root.hideToast(notification));
        }
    }
}
