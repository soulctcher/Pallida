// SPDX-License-Identifier: MPL-2.0
import QtQuick

// Separate exclusive grabs allow a pen to act even if a hand was resting
// before proximity was reported. A cancelled finger never commits on lift.
Item {
    id: surface
    required property var guard
    property bool allowDrag: false
    property bool acceptTouch: true
    property bool holdMenu: false
    readonly property bool pressed: finger.held || marker.held
    signal gesture(point start, point finish, bool heldDown)
    signal dragStarted(point position)
    signal tracking(point position)
    signal cancelled()
    onEnabledChanged: if (!enabled) { finger.held = false; marker.held = false }
    component Contact: TapHandler {
        id: contact
        required property bool pen
        property bool held: false
        property point start
        property point last
        property double began: 0
        acceptedDevices: pen ? PointerDevice.Stylus :
                         surface.acceptTouch ? PointerDevice.Mouse | PointerDevice.TouchScreen | PointerDevice.TouchPad :
                                               PointerDevice.Mouse | PointerDevice.TouchPad
        acceptedPointerTypes: pen ? PointerDevice.Pen | PointerDevice.Eraser : PointerDevice.AllPointerTypes
        acceptedButtons: pen ? Qt.NoButton : Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        // Emit a context action while contact is still down. Consume that
        // contact before opening the menu so release cannot activate a row.
        longPressThreshold: surface.holdMenu ? 0.6 : 0
        onLongPressed: {
            if (!held || !surface.holdMenu || !surface.enabled ||
                (!pen && surface.guard.palmBlocked)) return
            held = false
            if (pen) surface.guard.markContact()
            surface.gesture(start, start, true)
        }
        onGrabChanged: (transition,eventPoint) => {
            if (transition === PointerDevice.GrabExclusive) {
                if (pen) surface.guard.markContact()
                held = pen || !surface.guard.palmBlocked
                start = surface.mapFromItem(null, eventPoint.scenePosition)
                last = start
                began = Date.now()
                if (held && surface.allowDrag) {
                    surface.dragStarted(start)
                    surface.tracking(start)
                }
            } else if (transition === PointerDevice.CancelGrabExclusive) {
                if (held) surface.cancelled()
                held = false
            } else if (transition === PointerDevice.UngrabExclusive && held) {
                held = false
                if (pen) surface.guard.markContact()
                if (!pen && surface.guard.palmBlocked) return
                const end = pen ? last : surface.mapFromItem(null, eventPoint.scenePosition)
                if (!surface.allowDrag && !surface.contains(end)) return
                surface.gesture(start, end, !surface.holdMenu && Date.now() - began > 600)
            }
        }
        onPointChanged: {
            if (held && surface.allowDrag && pressed && (!pen || point.pressedButtons || point.pressure>0))
                surface.tracking(point.position)
            if (pen && held && pressed && (point.pressedButtons || point.pressure > 0)
                    && isFinite(point.position.x) && isFinite(point.position.y))
                last = point.position
        }
    }
    Contact {
        id: finger
        pen: false
        enabled: surface.enabled && !surface.guard.palmBlocked
        onEnabledChanged: if (!enabled && held) {held=false;surface.cancelled()}
    }
    Contact { id: marker; pen: true; enabled: surface.enabled }
}
