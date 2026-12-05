import UIKit
import Capacitor
import UniformTypeIdentifiers

/*
 DOGFOOD SYNC: A FOLDER YOU CHOOSE, TWO FILES IN IT.

   pickFolder()            -> { name } or { cancelled: true }
   status()                -> { linked, available, name, reason? }
   readPlan()              -> { exists, text? }     reads plan.json from the folder
   writeExport({ text })   -> { written }           writes export.json atomically
   forget()                -> {}                    drops the saved folder

 The folder is picked once in Files (OneDrive works; iCloud Drive is refused on purpose) and
 remembered as a security-scoped bookmark. Nothing else on the phone is touched, and nothing
 is read or written except these two files. The web app does all the checking and merging.
*/
@objc(SyncFolderPlugin)
public class SyncFolderPlugin: CAPPlugin, CAPBridgedPlugin, UIDocumentPickerDelegate {
    public let identifier = "SyncFolderPlugin"
    public let jsName = "SyncFolder"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "pickFolder", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "readPlan", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "writeExport", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "forget", returnType: CAPPluginReturnPromise)
    ]
    private let bookmarkKey = "dogfood.sync.folderBookmark"
    private var pickCall: CAPPluginCall?

    private func isICloud(_ url: URL) -> Bool {
        let p = url.path
        if p.contains("com~apple~CloudDocs") || p.contains("Mobile Documents") { return true }
        if let v = try? url.resourceValues(forKeys: [.isUbiquitousItemKey]), v.isUbiquitousItem == true { return true }
        return false
    }

    /* Resolve the saved bookmark. Returns the URL, or nil with a reason. Refreshes a stale one. */
    private func resolve() -> (url: URL?, reason: String?) {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return (nil, "none") }
        var stale = false
        do {
            let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
            if stale {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                    UserDefaults.standard.set(fresh, forKey: bookmarkKey)
                }
            }
            return (url, nil)
        } catch {
            return (nil, "unavailable")
        }
    }

    @objc func pickFolder(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            guard let vc = self.bridge?.viewController else { call.reject("No screen to show Files on"); return }
            self.pickCall = call
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
            picker.delegate = self
            picker.allowsMultipleSelection = false
            vc.present(picker, animated: true)
        }
    }

    public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let call = pickCall else { return }
        pickCall = nil
        guard let url = urls.first else { call.resolve(["cancelled": true]); return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if isICloud(url) {
            call.reject("iCloud Drive isn't used for this. Pick a OneDrive folder instead."); return
        }
        do {
            let data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(data, forKey: bookmarkKey)
            call.resolve(["name": url.lastPathComponent])
        } catch {
            call.reject("Could not keep access to that folder")
        }
    }

    public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        pickCall?.resolve(["cancelled": true])
        pickCall = nil
    }

    @objc func status(_ call: CAPPluginCall) {
        let r = resolve()
        guard let url = r.url else {
            call.resolve(["linked": r.reason == "unavailable", "available": false, "reason": r.reason ?? "none"]); return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var isDir: ObjCBool = false
        let ok = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
        call.resolve(["linked": true, "available": ok, "name": url.lastPathComponent, "reason": ok ? "" : "unavailable"])
    }

    @objc func readPlan(_ call: CAPPluginCall) {
        guard let folder = resolve().url else { call.reject("Folder unavailable"); return }
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        let file = folder.appendingPathComponent("plan.json")
        /* A OneDrive file may be a placeholder; ask for it to be downloaded first. */
        try? FileManager.default.startDownloadingUbiquitousItem(at: file)
        var coordError: NSError?
        var result: String?
        var readError: Error?
        var missing = false
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: file, options: [], error: &coordError) { url in
            if !FileManager.default.fileExists(atPath: url.path) { missing = true; return }
            do { result = try String(contentsOf: url, encoding: .utf8) } catch { readError = error }
        }
        if missing { call.resolve(["exists": false]); return }
        if coordError != nil || readError != nil { call.reject("Could not read plan.json"); return }
        call.resolve(["exists": true, "text": result ?? ""])
    }

    @objc func writeExport(_ call: CAPPluginCall) {
        guard let text = call.getString("text"), let data = text.data(using: .utf8) else {
            call.reject("Nothing to write"); return
        }
        guard let folder = resolve().url else { call.reject("Folder unavailable"); return }
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        let dest = folder.appendingPathComponent("export.json")
        /* Write beside it, then swap in, so a reader never sees half a file. */
        let tmp = folder.appendingPathComponent(".export.json.\(UUID().uuidString).tmp")
        var coordError: NSError?
        var failed = false
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: dest, options: .forReplacing, error: &coordError) { url in
            do {
                try data.write(to: tmp, options: .atomic)
                if FileManager.default.fileExists(atPath: url.path) {
                    _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
                } else {
                    try FileManager.default.moveItem(at: tmp, to: url)
                }
            } catch {
                failed = true
                try? FileManager.default.removeItem(at: tmp)
            }
        }
        if coordError != nil || failed { call.reject("Could not write export.json"); return }
        call.resolve(["written": true])
    }

    @objc func forget(_ call: CAPPluginCall) {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        call.resolve()
    }
}
