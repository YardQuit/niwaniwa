// A radio button drawn as "(•)" or "( )" before its text.

import QtQuick
import QtQuick.Controls.Basic as B
import ".."

B.RadioButton {
    id: control

    spacing: 8
    padding: 4

    indicator: Indicator {
        button: control
        on: "(•)"
        off: "( )"
    }
    contentItem: CheckLabel {
        button: control
    }
}
