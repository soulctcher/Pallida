// SPDX-License-Identifier: MPL-2.0
import QtQuick
import net.asivery.AppLoad 1.0

Browser {
    id: app
    function unloading() { endpoint.terminate() }
    onRequest: cmd => endpoint.sendMessage(1, JSON.stringify(cmd))
    AppLoad {
        id: endpoint
        applicationID: "net.soulctcher.pallida"
        onMessageReceived: (kind, payload) => {
            if (kind === 1)
                app.receive(JSON.parse(payload))
        }
    }
}
