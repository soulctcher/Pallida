// SPDX-License-Identifier: MPL-2.0
import QtQuick

// Load the native module only for an explicit import. The host resolves
// the identifiers from the tablet's own QMLDiff table. No URL, filename
// or other document data is ever part of the QML source.
QtObject {
    id: bridge
    property string stage: "module"
    function submit(api, source, destination) {
        const valid = name => typeof name === "string" && /^[A-Za-z]{1,64}$/.test(name)
        if (!api || typeof api.module !== "string" || api.module.split(".").length !== 3 ||
                !api.module.split(".").every(valid) || ![api.store, api.importer, api.ready, api.submit].every(valid) ||
                (api.controller && !valid(api.controller)) || (api.create && !valid(api.create)))
            throw Error("Missing service")
        const controller = api.controller
            ? "typeof " + api.controller + " !== 'undefined' ? " + api.controller + " : null" : "null"
        const bindings = Qt.createQmlObject(
            "import QtQuick\nimport " + api.module + "\nQtObject {\n" +
            "    readonly property var store: " + api.store + "\n" +
            "    readonly property var controller: " + controller + "\n" +
            "    readonly property var importer: " + api.importer + "\n}", bridge)
        if (!bindings.store || typeof bindings.store[api.ready] !== "boolean" ||
                !bindings.importer || typeof bindings.importer[api.submit] !== "function")
            throw Error("Service unavailable")
        stage = "library"
        if (!bindings.store[api.ready]) throw Error("Not ready")
        if (destination==="create") {
            stage="folder"
            const folders = bindings.controller && typeof bindings.controller[api.create] === "function" ? bindings.controller : bindings.store
            if (!api.create || typeof folders[api.create] !== "function") throw Error("No folder service")
            destination = folders[api.create]("", "Pallida PDFs").toString()
            if (!/^[a-f0-9-]{36}$/.test(destination)) throw Error("No folder")
        }
        stage="document"
        bindings.importer[api.submit]([Qt.resolvedUrl(source)], destination)
        return destination
    }
}
