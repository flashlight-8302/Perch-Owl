import Foundation

// swiftc SessionFolds.swift tests/SessionFoldsTests.swift -o /tmp/SessionFoldsTests
private final class MemoryDefaults: UserDefaults {
    var data = [String:Data]()
    override func data(forKey key:String) -> Data? { data[key] }
    override func set(_ value:Any?,forKey key:String) { data[key] = value as? Data }
}

@main
enum SessionFoldsTests {
    static func main() {
        let defaults = MemoryDefaults()
        var folds = SessionFolds(defaults:defaults)
        let groups: Set<SessionFolds.Item> = [.projects,.standalone,.recent]
        let first = SessionFolds.Item.project("first")
        let second = SessionFolds.Item.project("second")
        let children: [SessionFolds.Item] = [.chat("first"),.chat("two"),.chat("independent")]

        precondition(groups.allSatisfy(folds.isOpen))
        precondition(!folds.isOpen(first) && !folds.isOpen(second))
        precondition(children.allSatisfy { !folds.isOpen($0) })

        folds.toggle(first)
        folds.toggle(second)
        children.forEach { folds.toggle($0) }
        folds.toggle(first)
        precondition(!folds.isOpen(first) && folds.isOpen(second))
        precondition(children.allSatisfy(folds.isOpen))
        folds.toggle(first)
        folds.toggle(.chat("two"))
        precondition(!folds.isOpen(.chat("two")) && folds.isOpen(.chat("first")))
        folds.toggle(.standalone)
        precondition(folds.isOpen(.projects) && !folds.isOpen(.standalone))
        folds.setSections(groups,open:false)
        precondition(!groups.contains(where:folds.isOpen))

        // Reload from local preferences. Hidden descendants keep their independent state.
        folds = SessionFolds(defaults:defaults)
        precondition(!groups.contains(where:folds.isOpen))
        folds.setSections(groups,open:true)
        precondition(groups.allSatisfy(folds.isOpen))
        precondition(folds.isOpen(first) && folds.isOpen(second))
        precondition(folds.isOpen(children[0]) && !folds.isOpen(children[1]) && folds.isOpen(children[2]))

        folds.toggle(second)
        folds.toggle(.recent)
        let beforeSearch = defaults.data
        precondition(!beforeSearch.isEmpty)
        folds.resetFilter(active:true)
        precondition(folds.isOpen(first) && folds.isOpen(second))
        folds.toggle(first)
        folds.toggle(.chat("only-in-search"))
        precondition(!folds.isOpen(first) && folds.isOpen(.chat("only-in-search")))
        folds.setSections([.projects],open:false)
        precondition(!folds.isOpen(.projects) && folds.isOpen(.standalone))
        folds.resetFilter(active:true)
        precondition(folds.isOpen(.projects) && folds.isOpen(first) && !folds.isOpen(.chat("only-in-search")))
        folds.resetFilter(active:false)
        precondition(defaults.data == beforeSearch)
        precondition(folds.isOpen(first) && !folds.isOpen(second) && !folds.isOpen(.recent))
        precondition(folds.isOpen(children[0]) && !folds.isOpen(.chat("only-in-search")))

        defaults.data = beforeSearch.mapValues { _ in Data("corrupt".utf8) }
        folds = SessionFolds(defaults:defaults)
        precondition(groups.allSatisfy(folds.isOpen) && !folds.isOpen(first))
        print("Passed independent folds, grouping, state restoration, filter isolation and fallback.")
    }
}
