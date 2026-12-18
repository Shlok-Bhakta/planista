import Foundation
import Observation

@Observable
final class AppModel {
    var rootURLString: String {
        didSet { UserDefaults.standard.set(rootURLString, forKey: Self.rootKey) }
    }

    var recents: [UploadRecord] {
        didSet { persistRecents() }
    }

    init() {
        rootURLString = UserDefaults.standard.string(forKey: Self.rootKey) ?? ""
        recents = Self.loadRecents()
    }

    var rootURL: URL? {
        PlanistaClient.normalizedRoot(from: rootURLString)
    }

    func remember(_ record: UploadRecord) {
        recents.removeAll { $0.permalink == record.permalink }
        recents.insert(record, at: 0)
        if recents.count > 20 {
            recents = Array(recents.prefix(20))
        }
    }

    func clearRecents() {
        recents = []
    }

    private func persistRecents() {
        if let data = try? JSONEncoder().encode(recents) {
            UserDefaults.standard.set(data, forKey: Self.recentsKey)
        }
    }

    private static func loadRecents() -> [UploadRecord] {
        guard let data = UserDefaults.standard.data(forKey: recentsKey) else { return [] }
        return (try? JSONDecoder().decode([UploadRecord].self, from: data)) ?? []
    }

    private static let rootKey = "planista.rootURL"
    private static let recentsKey = "planista.recents"
}

struct UploadRecord: Codable, Identifiable, Hashable {
    var id: UUID
    var permalink: URL
    var filename: String
    var contentType: String
    var createdAt: Date
}
