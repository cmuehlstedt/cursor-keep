import AppKit
import SwiftUI
import KeepCore
import ServiceManagement

final class Model: ObservableObject {
    @Published var data: Archive
    @Published var view = "editor"
    @Published var error = ""
    @Published var recording = false
    @Published var shortcutError = ""
    @Published var busy = false
    let store: EncryptedStore
    let hotkey = GlobalShortcut()
    let legacy: URL
    let fixture: Bool
    var changed: (() -> Void)?
    var editorRequested: (() -> Void)?
    private var scheduled: DispatchWorkItem?
    init(store: EncryptedStore, legacy: URL, fixture: Bool) throws { self.store = store; self.legacy = legacy; self.fixture = fixture; data = try store.load() }
    func edit(_ text: String) { data.edit(text); scheduled?.cancel(); let job = DispatchWorkItem { [weak self] in _ = self?.flush() }; scheduled = job; DispatchQueue.main.asyncAfter(deadline: .now()+0.18, execute: job) }
    @discardableResult func flush() -> Bool { scheduled?.cancel(); scheduled = nil; do { try store.save(data); error = ""; return true } catch { self.error = "Couldn’t save. Keep this app open. Your text is still here."; return false } }
    func newNote() { guard flush() else { return }; data.newNote(); view = "editor"; _ = flush(); editorRequested?() }
    func select(_ id: String) { guard flush() else { return }; do { try data.select(id); view = "editor"; _ = flush(); editorRequested?() } catch { self.error = "Couldn’t select note." } }
    func delete(_ id: String) { guard flush() else { return }; do { try data.delete(id); _ = flush() } catch { self.error = "Couldn’t delete note." } }
    func undo() { guard flush() else { return }; data.undo(); _ = flush() }
    func setReopen(_ value: String) { data.reopen = value; _ = flush() }
    func beginRecording() { if recording { cancelRecording(); return }; shortcutError = ""; hotkey.suspended = true; hotkey.unregister(data.shortcut); recording = true }
    func cancelRecording() {
        if recording {
            if hotkey.register(data.shortcut) { hotkey.retainOnly(data.shortcut) }
            else { error = "Shortcut is in use. Choose another." }
        }
        recording = false; hotkey.suspended = false
    }
    func changeShortcut(_ value: String) {
        defer { cancelRecording() }
        do { try Shortcut.replace(current: data.shortcut, next: value, registered: hotkey.registered, register: hotkey.register, unregister: hotkey.unregister) { value in
            let old = self.data.shortcut; self.data.shortcut = value
            guard self.flush() else { self.data.shortcut = old; throw KeepError.unavailable }
        }; hotkey.retainOnly(data.shortcut); changed?() } catch { self.error = "Shortcut unavailable or couldn’t save. The previous shortcut is retained." }
    }
    var loginEnabled: Bool { !fixture && SMAppService.mainApp.status == .enabled }
    func setLogin(_ enabled: Bool) {
        guard !fixture else { return }; let previous = loginEnabled
        do { if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; data.login = enabled
            if !flush() { if previous { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }; data.login = previous }
        } catch { self.error = "macOS couldn’t change startup. Saved notes are preserved." }; changed?()
    }
    struct Transfer: Decodable { let archive: Archive; let encryptedSource: String; let statusSource: String; let sourceDigest: String }
    func activate(_ transfer: Transfer) throws {
        guard let bytes = Data(base64Encoded: transfer.encryptedSource), let status = Data(base64Encoded: transfer.statusSource), Migration.digest(bytes) == transfer.sourceDigest else { throw KeepError.invalidData }
        data = try Migration.activate(transfer.archive, source: bytes, status: status, store: store)
        if hotkey.register(data.shortcut) { hotkey.retainOnly(data.shortcut) } else { error = "Imported shortcut is in use. Open from the menu bar to change it." }
        if !fixture && data.login != loginEnabled { setLogin(data.login) }; view = "editor"; changed?()
    }
    func bridge(_ recovery: Bool) {
        guard flush() else { return }
        let picker = NSOpenPanel(); picker.title = "Choose the matching Cursor Keep Legacy Migration.app"; picker.allowedContentTypes = [.applicationBundle]; picker.canChooseDirectories = false
        guard picker.runModal() == .OK, let url = picker.url else { return }; busy = true
        let archive = data, root = legacy, synthetic = fixture
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let output = try LegacyBridge.run(using: url, root: root, mode: recovery ? "rollback" : "export", input: recovery ? JSONEncoder().encode(archive) : nil, synthetic: synthetic)
                if recovery {
                    struct Reply: Decodable { var encryptedSource: String }
                    let reply = try JSONDecoder().decode(Reply.self,from:output); guard let bytes = Data(base64Encoded: reply.encryptedSource) else { throw KeepError.invalidData }
                    let folder = root.appendingPathComponent("native-rollback").appendingPathComponent(UUID().uuidString)
                    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700]); try EncryptedStore.atomicWrite(bytes,to:folder.appendingPathComponent("notes.encrypted"))
                    DispatchQueue.main.async { self?.busy = false; self?.error = "Encrypted recovery saved separately. The original files remain unchanged." }
                } else {
                    let transfer = try JSONDecoder().decode(Transfer.self,from:output)
                    DispatchQueue.main.async { do { try self?.activate(transfer) } catch { self?.error = "Migration couldn’t finish. Original notes remain unchanged." }; self?.busy = false }
                }
            } catch { DispatchQueue.main.async { self?.busy = false; self?.error = "Migration unavailable. Quit Electron and choose the matching trusted utility. Original notes remain unchanged." } }
        }
    }
}
