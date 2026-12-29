import Foundation
import CryptoKit

public enum KeepError: Error { case unavailable, locked, invalidData, bridgeUntrusted, migrationConflict }
public struct Note: Codable, Equatable, Identifiable {
    public var id: String
    public var text: String
    public var updated: Double
    public init(id: String = UUID().uuidString, text: String = "", updated: Double = Date().timeIntervalSince1970 * 1000) { self.id = id; self.text = text; self.updated = updated }
}
public struct Archive: Codable, Equatable {
    public var version: Int = 1
    public var reopen: String = "resume"
    public var active: String
    public var notes: [Note]
    public var trash: [Note] = []
    public var shortcut: String = "CommandOrControl+Shift+N"
    public var login: Bool = false
    public var migrationDigest: String?
    public init() { let note = Note(); active = note.id; notes = [note] }
    enum CodingKeys: String, CodingKey { case version, reopen, active, notes, trash, shortcut, login, migrationDigest }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version); reopen = try c.decode(String.self, forKey: .reopen)
        active = try c.decode(String.self, forKey: .active); notes = try c.decode([Note].self, forKey: .notes)
        trash = try c.decodeIfPresent([Note].self, forKey: .trash) ?? []; shortcut = try c.decodeIfPresent(String.self, forKey: .shortcut) ?? "CommandOrControl+Shift+N"
        login = try c.decodeIfPresent(Bool.self, forKey: .login) ?? false; migrationDigest = try c.decodeIfPresent(String.self, forKey: .migrationDigest)
        try validate()
    }
    public func validate() throws {
        guard version == 1, ["resume","new"].contains(reopen), !notes.isEmpty, notes.contains(where: { $0.id == active }), Set(notes.map(\.id)).count == notes.count, Shortcut(shortcut) != nil else { throw KeepError.invalidData }
        let all = notes + trash
        guard all.allSatisfy({ !$0.id.isEmpty && $0.updated.isFinite }), Set(all.map(\.id)).count == all.count else { throw KeepError.invalidData }
    }
    public var current: Note { notes.first(where: { $0.id == active })! }
    public var pristine: Bool { migrationDigest == nil && trash.isEmpty && notes.count == 1 && notes[0].text.isEmpty }
    public mutating func edit(_ text: String, now: Double = Date().timeIntervalSince1970 * 1000) { guard let i = notes.firstIndex(where: { $0.id == active }) else { return }; notes[i].text = text; notes[i].updated = now }
    public mutating func newNote() { if let n = notes.first(where: { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) { active = n.id } else { let n = Note(); notes.insert(n,at:0); active = n.id } }
    public mutating func reopened() { if reopen == "new" { newNote() } }
    public mutating func select(_ id: String) throws { guard notes.contains(where: { $0.id == id }) else { throw KeepError.invalidData }; active = id }
    public mutating func delete(_ id: String) throws { guard let i = notes.firstIndex(where: { $0.id == id }) else { throw KeepError.invalidData }; trash.append(notes.remove(at: i)); if active == id { if let n = notes.first { active = n.id } else { newNote() } } }
    public mutating func undo() { if let n = trash.popLast() { notes.insert(n,at:0); active = n.id } }
}

public enum Migration {
    public static func digest(_ bytes: Data) -> String { SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() }
    public static func activate(_ imported: Archive, source: Data, status: Data, store: EncryptedStore) throws -> Archive {
        try imported.validate()
        let hash = digest(source); let current = try store.load()
        if current.migrationDigest == hash { return current }
        guard current.pristine else { throw KeepError.migrationConflict }
        var next = imported; next.migrationDigest = hash
        let backup = store.root.appendingPathComponent("legacy-backup-" + hash)
        try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let original = backup.appendingPathComponent("notes.encrypted")
        if FileManager.default.fileExists(atPath: original.path) { guard try Data(contentsOf: original) == source else { throw KeepError.invalidData } }
        else { try EncryptedStore.atomicWrite(source, to: original) }
        try EncryptedStore.atomicWrite(status, to: backup.appendingPathComponent("status.json"))
        try store.save(next); guard try store.load() == next else { throw KeepError.invalidData }; return next
    }
}
