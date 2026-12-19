import Foundation

@MainActor
final class WatchLaterState {
    private(set) var knownAids = Set<Int>()
    private(set) var snapshotRevision = 0
    private var pendingMembership = [Int: Bool]()

    @discardableResult
    func replaceAll(aids: [Int], ifCurrent revision: Int? = nil) -> Bool {
        if let revision, revision != snapshotRevision { return false }
        knownAids = Set(aids)
        invalidateSnapshots()
        return true
    }

    func invalidateSnapshots() {
        snapshotRevision += 1
    }

    func contains(aid: Int) -> Bool {
        knownAids.contains(aid)
    }

    func displayedMembership(aid: Int) -> Bool {
        pendingMembership[aid] ?? contains(aid: aid)
    }

    func beginMutation(aid: Int, isInWatchLater: Bool? = nil) -> Bool? {
        guard aid > 0, pendingMembership[aid] == nil else { return nil }
        let target = isInWatchLater ?? !contains(aid: aid)
        pendingMembership[aid] = target
        return target
    }

    func completeMutation(aid: Int, isInWatchLater: Bool) {
        guard pendingMembership.removeValue(forKey: aid) != nil else { return }
        if isInWatchLater {
            knownAids.insert(aid)
        } else {
            knownAids.remove(aid)
        }
        invalidateSnapshots()
    }

    func failMutation(aid: Int) {
        pendingMembership.removeValue(forKey: aid)
    }

    nonisolated static func buttonTitle(isInWatchLater: Bool) -> String {
        isInWatchLater ? "已加稍后" : "稍后再看"
    }
}
