import Foundation

/// Tiny JSON-file store for favourites, history and resume points.
///
/// Files live in Application Support, which is backed up with the device and is
/// excluded from shared containers. The directory is injectable so tests never
/// touch the real one.
struct FileStore: Sendable {
    let directory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(directory: URL) {
        self.directory = directory
        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601
    }

    static func applicationSupport() -> FileStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = base.appendingPathComponent("AniOS", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return FileStore(directory: directory)
    }

    private func url(for name: String) -> URL {
        directory.appendingPathComponent("\(name).json")
    }

    func load<Value: Decodable>(_ name: String, as type: Value.Type) -> Value? {
        guard let data = try? Data(contentsOf: url(for: name)) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    func save<Value: Encodable>(_ value: Value, as name: String) {
        guard let data = try? encoder.encode(value) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: url(for: name), options: [.atomic])
    }

    func remove(_ name: String) {
        try? FileManager.default.removeItem(at: url(for: name))
    }
}
