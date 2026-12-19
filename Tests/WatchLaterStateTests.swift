import Foundation

@main
@MainActor
struct WatchLaterStateTests {
    static func main() {
        testInitialStateAndTitles()
        testAddAndRemove()
        testFailedMutation()
        testSnapshots()
        testIndependentVideos()
        print("WatchLaterStateTests passed")
    }

    private static func testInitialStateAndTitles() {
        let state = WatchLaterState()
        precondition(!state.contains(aid: 1))
        precondition(!state.displayedMembership(aid: 1))
        precondition(state.beginMutation(aid: 0) == nil)
        precondition(WatchLaterState.buttonTitle(isInWatchLater: false) == "稍后再看")
        precondition(WatchLaterState.buttonTitle(isInWatchLater: true) == "已加稍后")
    }

    private static func testAddAndRemove() {
        let state = WatchLaterState()
        precondition(state.beginMutation(aid: 1) == true)
        precondition(state.beginMutation(aid: 1) == nil)
        precondition(state.displayedMembership(aid: 1))
        precondition(!state.contains(aid: 1))
        state.completeMutation(aid: 1, isInWatchLater: true)
        precondition(state.contains(aid: 1))

        precondition(state.beginMutation(aid: 1) == false)
        precondition(state.beginMutation(aid: 1) == nil)
        precondition(!state.displayedMembership(aid: 1))
        precondition(state.contains(aid: 1))
        state.completeMutation(aid: 1, isInWatchLater: false)
        precondition(!state.contains(aid: 1))
        precondition(state.beginMutation(aid: 1) == true)
    }

    private static func testFailedMutation() {
        let state = WatchLaterState()
        precondition(state.beginMutation(aid: 1) == true)
        state.failMutation(aid: 1)
        precondition(!state.displayedMembership(aid: 1))
        precondition(!state.contains(aid: 1))
        precondition(state.beginMutation(aid: 1) == true)
        state.completeMutation(aid: 1, isInWatchLater: true)

        precondition(state.beginMutation(aid: 1) == false)
        state.failMutation(aid: 1)
        precondition(state.displayedMembership(aid: 1))
        precondition(state.contains(aid: 1))
        precondition(state.beginMutation(aid: 1) == false)
    }

    private static func testSnapshots() {
        let state = WatchLaterState()
        state.replaceAll(aids: [1, 2, 2])
        precondition(state.knownAids == [1, 2])
        precondition(state.beginMutation(aid: 1) == false)
        state.replaceAll(aids: [1, 3])
        precondition(state.knownAids == [1, 3])
        precondition(!state.displayedMembership(aid: 1))
        precondition(state.beginMutation(aid: 1) == nil)

        let beforeMutation = state.snapshotRevision
        state.completeMutation(aid: 1, isInWatchLater: false)
        precondition(!state.replaceAll(aids: [1, 3], ifCurrent: beforeMutation))
        precondition(state.knownAids == [3])

        let beforeRefresh = state.snapshotRevision
        precondition(state.replaceAll(aids: [4], ifCurrent: beforeRefresh))
        precondition(!state.replaceAll(aids: [3], ifCurrent: beforeRefresh))
        precondition(state.knownAids == [4])

        let beforeClear = state.snapshotRevision
        state.invalidateSnapshots()
        precondition(!state.replaceAll(aids: [4], ifCurrent: beforeClear))
        precondition(state.replaceAll(aids: [], ifCurrent: state.snapshotRevision))
        precondition(state.knownAids.isEmpty)

        precondition(state.beginMutation(aid: 4) == true)
        state.replaceAll(aids: [4])
        state.failMutation(aid: 4)
        precondition(state.contains(aid: 4))
        precondition(state.beginMutation(aid: 4) == false)
    }

    private static func testIndependentVideos() {
        let state = WatchLaterState()
        state.replaceAll(aids: [2])
        precondition(state.beginMutation(aid: 1) == true)
        precondition(state.beginMutation(aid: 2, isInWatchLater: false) == false)
        state.completeMutation(aid: 1, isInWatchLater: true)
        precondition(state.contains(aid: 1))
        precondition(state.contains(aid: 2))
        precondition(!state.displayedMembership(aid: 2))
        precondition(state.beginMutation(aid: 2) == nil)
        state.failMutation(aid: 2)
        precondition(state.knownAids == [1, 2])
        precondition(state.displayedMembership(aid: 2))

        precondition(state.beginMutation(aid: 3, isInWatchLater: false) == false)
        state.completeMutation(aid: 3, isInWatchLater: false)
        precondition(state.knownAids == [1, 2])
    }
}
