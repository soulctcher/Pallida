// SPDX-License-Identifier: MPL-2.0
import QtQuick
import xofm.libs.library

// Load this component only on a tablet during an explicit import. Native
// reMarkable services own folder creation, indexing and synchronization.
QtObject {
    property string stage: "library"
    function submit(source, destination) {
        if (!Library.isReady) throw Error("Not ready")
        if (destination==="create") {
            stage="folder"
            // The collection method moved between firmware versions.
            if (typeof LibraryController!=="undefined" && LibraryController.createCollection)
                destination=LibraryController.createCollection("", "Pallida PDFs").toString()
            else destination=Library.createCollection("", "Pallida PDFs").toString()
            if (!/^[a-f0-9-]{36}$/.test(destination)) throw Error("No folder")
        }
        stage="document"
        DocumentImporter.importFromUrls([Qt.resolvedUrl(source)], destination)
        return destination
    }
}
