import Foundation
import Testing
@testable import Enso

/// A sidebar page is rebuilt only when its inputs change, so they must
/// change with everything the page draws, and with nothing else.
@MainActor
struct SpacePageInputsTests {
    private let store: TerminalSessionStore

    init() {
        func session(_ name: String) -> TerminalSession {
            TerminalSession(title: name, workingDirectory: "/tmp")
        }
        store = TerminalSessionStore(
            spaces: ["One", "Two"].map { name in
                SidebarSpace(
                    name: name,
                    pinnedFolders: [TerminalFolder(title: "F", sessions: [session("f1"), session("f2")])],
                    pinnedSessions: [session("a"), session("b")],
                    tabs: []
                )
            },
            persistToDisk: false
        )
    }

    private func inputs(_ index: Int) -> SpacePageInputs {
        SpacePageInputs(space: store.spaces[index], store: store)
    }

    /// Which of the two pages a change rebuilds.
    private func pagesRebuilt(by change: () -> Void) -> [Int] {
        let before = [inputs(0), inputs(1)]
        change()
        return [0, 1].filter { inputs($0) != before[$0] }
    }

    @Test func onlyTheOwningPageChanges() {
        let first = store.spaces[0].sessions
        let folder = store.spaces[1].allFolders[0]
        #expect(pagesRebuilt {} == [])
        #expect(pagesRebuilt { store.rename(first[0], to: "New") } == [0])
        #expect(pagesRebuilt { store.pickPane(first[1].id) } == [0])
        #expect(pagesRebuilt { store.setWorking(first[2].id, true) } == [0])
        #expect(pagesRebuilt { store.toggleFolderExpansion(folder.id) } == [1])
        #expect(pagesRebuilt { store.pendingSpaceDeletion = store.spaces[1].id } == [])
        #expect(pagesRebuilt { store.splitSelection(direction: .horizontal) } == [0])
        #expect(inputs(0).splitContainers.count == 1)
        #expect(inputs(1).splitContainers.isEmpty)
    }

    @Test func viewModeReachesEveryPage() {
        let mode = store.sidebarViewMode
        defer { store.sidebarViewMode = mode }
        #expect(pagesRebuilt { store.sidebarViewMode = mode == .active ? .folders : .active } == [0, 1])
    }

    @Test func requestsReachOnlyTheirPage() {
        let id = store.spaces[1].sessions[0].id
        #expect(pagesRebuilt { store.renameRequest = .session(id) } == [1])
        #expect(inputs(1).renameRequest == .session(id))
        store.renameRequest = nil

        let folder = store.createFolder(inSpace: store.spaces[0].id)
        #expect(inputs(0).renameRequest == .folder(folder))
        #expect(inputs(0).topRequest?.spaceID == store.spaces[0].id)
        #expect(inputs(1).renameRequest == nil)
        #expect(inputs(1).topRequest == nil)

        // Asking again is a new request.
        #expect(pagesRebuilt { store.createFolder(inSpace: store.spaces[0].id, title: "Named") } == [0])
    }

    /// The menus name the other spaces and act on the whole multi-select,
    /// wherever its tabs are.
    @Test func menuDataIsCovered() {
        #expect(pagesRebuilt { store.renameSpace(store.spaces[0].id, to: "Uno") } == [0, 1])
        #expect(inputs(1).otherSpaces.map(\.name) == ["Uno"])

        let here = store.spaces[0].sessions[0].id, there = store.spaces[1].sessions[0].id
        store.multiSelection = [here]
        #expect(inputs(0).multiSelection == [here])
        #expect(inputs(1).multiSelection.isEmpty)
        #expect(pagesRebuilt { store.multiSelection = [here, there] } == [0, 1])
        #expect(inputs(0).awakeMultiSelection == [here, there])
        store.putToSleep(sessionIDs: [there])
        store.multiSelection = [here, there]
        #expect(inputs(0).awakeMultiSelection == [here])
    }
}
