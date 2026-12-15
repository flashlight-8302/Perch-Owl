import Foundation

/// Disclosure preferences only. Neither the text nor the summary switches belong here.
struct SessionFolds {
    enum Item: Hashable, Codable {
        case recent, projects, standalone
        case project(String), chat(String)

        func initiallyOpen(filtering: Bool) -> Bool {
            switch self {
            case .recent, .projects, .standalone: return true
            case .project: return filtering
            case .chat: return false
            }
        }
    }

    private static let key = "sessionListFolds.v1"
    private let defaults: UserDefaults
    // Store only exceptions to the defaults. Search results have their own temporary set.
    private var changes: Set<Item>
    private var results: Set<Item>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        changes = defaults.data(forKey: Self.key).flatMap {
            try? JSONDecoder().decode(Set<Item>.self, from: $0)
        } ?? []
    }

    mutating func resetFilter(active: Bool) {
        results = active ? [] : nil
    }

    func isOpen(_ item: Item) -> Bool {
        item.initiallyOpen(filtering: results != nil) != (results ?? changes).contains(item)
    }

    mutating func toggle(_ item: Item) {
        if results != nil {
            results?.formSymmetricDifference([item])
        } else {
            changes.formSymmetricDifference([item])
            save()
        }
    }

    /// Hiding the top level should not discard the user's open projects or individual chats.
    mutating func setSections(_ sections: Set<Item>, open: Bool) {
        let changed = sections.filter { isOpen($0) != open }
        if results != nil {
            results?.formSymmetricDifference(changed)
        } else {
            changes.formSymmetricDifference(changed)
            save()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(changes) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
