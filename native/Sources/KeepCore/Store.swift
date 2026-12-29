import Foundation
import CryptoKit
import Security
import Darwin

public final class InstanceLock {
    private let descriptor: Int32
    public init(_ path: URL) throws {
        descriptor = open(path.path, O_CREAT | O_RDWR | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw KeepError.unavailable }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { close(descriptor); throw KeepError.locked }
    }
    deinit { flock(descriptor, LOCK_UN); close(descriptor) }
}

public enum NativeKey {
    public static func load(create: Bool) throws -> SymmetricKey {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.pcbstudios.cursornotes.native-v1",
            kSecAttrAccount as String: "notes-key"]
        var request = query; request[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecSuccess, let bytes = result as? Data, bytes.count == 32 { return SymmetricKey(data: bytes) }
        guard status == errSecItemNotFound, create else { throw KeepError.unavailable }
        let key = SymmetricKey(size: .bits256)
        var add = query
        add[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { throw KeepError.unavailable }
        return key
    }
}

public final class EncryptedStore {
    public let root: URL
    public var file: URL { root.appendingPathComponent("archive.v1.encrypted") }
    private let key: SymmetricKey
    private let writer: (Data, URL) throws -> Void
    private let lock: InstanceLock
    public init(root: URL, key: SymmetricKey, writer: @escaping (Data, URL) throws -> Void = EncryptedStore.atomicWrite) throws {
        self.root = root; self.key = key; self.writer = writer
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let values = try root.resourceValues(forKeys: [.isSymbolicLinkKey])
        guard values.isSymbolicLink != true else { throw KeepError.unavailable }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
        lock = try InstanceLock(root.appendingPathComponent("writer.lock"))
    }
    public static func atomicWrite(_ bytes: Data, to file: URL) throws {
        let temporary = file.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).pending")
        let fd = open(temporary.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw KeepError.unavailable }
        defer { close(fd); try? FileManager.default.removeItem(at: temporary) }
        try bytes.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let count = Darwin.write(fd, buffer.baseAddress!.advanced(by: offset), buffer.count - offset)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw KeepError.unavailable }; offset += count
            }
        }
        guard fsync(fd) == 0, rename(temporary.path, file.path) == 0 else { throw KeepError.unavailable }
        let directory = open(file.deletingLastPathComponent().path, O_RDONLY)
        if directory >= 0 { _ = fsync(directory); close(directory) }
    }
    public func seal(_ archive: Archive) throws -> Data {
        try archive.validate()
        let plaintext = try JSONEncoder().encode(archive)
        guard let bytes = try AES.GCM.seal(plaintext, using: key, authenticating: Data("cursor-keep/native-v1".utf8)).combined else { throw KeepError.invalidData }
        return bytes
    }
    public func decode(_ bytes: Data) throws -> Archive {
        let plaintext = try AES.GCM.open(AES.GCM.SealedBox(combined: bytes), using: key, authenticating: Data("cursor-keep/native-v1".utf8))
        let archive = try JSONDecoder().decode(Archive.self, from: plaintext); try archive.validate(); return archive
    }
    public func load() throws -> Archive {
        guard FileManager.default.fileExists(atPath: file.path) else { return Archive() }
        return try decode(Data(contentsOf: file))
    }
    public func save(_ archive: Archive) throws {
        let bytes = try seal(archive)
        guard try decode(bytes) == archive else { throw KeepError.invalidData }
        try writer(bytes, file)
    }
}
