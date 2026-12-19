//
//  ToViewViewController.swift
//  BilibiliLive
//
//  Created by Etan Chen on 2021/4/5.
//

import SnapKit
import UIKit

class ToViewViewController: StandardVideoCollectionViewController<ToViewData> {
    private var isClearingWatched = false

    override func setupCollectionView() {
        super.setupCollectionView()
        NotificationCenter.default.addObserver(self, selector: #selector(reloadIfMembershipChanged), name: WatchLaterState.didSubmitMutation, object: nil)
        collectionVC.showHeader = true
        collectionVC.customHeaderConfig = FeedHeaderConfig(
            viewType: ToViewHeaderSupplementaryView.self,
            estimatedHeight: 90
        ) { [weak self] headerView, _ in
            headerView.onClearWatchedTapped = { [weak self] in
                self?.confirmClearWatched()
            }
        }
        collectionVC.didSelect = { [weak self] record in
            guard let self,
                  let record = record as? ToViewData
            else { return }
            goDetail(with: record)
        }
        collectionVC.didLongPress = {
            [weak self] record in
            guard let self else { return }
            let deleteAction = UIAlertAction(title: NSLocalizedString("Delete", comment: "Delete Action"), style: .destructive) { [weak self] _ in
                guard let self,
                      let record = record as? ToViewData
                else { return }
                del(with: record)
            }
            let cancelAction = UIAlertAction(title: NSLocalizedString("Cancel", comment: "Cancel Action"), style: .cancel)
            let alert = UIAlertController(
                title: NSLocalizedString("Confirm Delete", comment: "Delete Alert title"),
                message: NSLocalizedString("Delete this video from your watch later list", comment: "Delete Alert message"),
                preferredStyle: .alert
            )
            alert.addAction(deleteAction)
            alert.addAction(cancelAction)
            alert.applyBLTheme()
            self.present(alert, animated: true, completion: nil)
        }
    }

    override func supportPullToLoad() -> Bool {
        return false
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        reloadIfMembershipChanged()
    }

    override func goDetail(with feed: ToViewData) {
        let vc = VideoDetailViewController.create(aid: feed.aid, cid: feed.cid)
        vc.present(from: self)
    }

    @objc private func reloadIfMembershipChanged() {
        guard viewIfLoaded?.window != nil, !isClearingWatched, !reloading else { return }
        let displayedAids = Set(collectionVC.displayDatas.compactMap { ($0 as? ToViewData)?.aid })
        if displayedAids != WatchLaterState.shared.knownAids {
            reloadData()
        }
    }

    private func confirmClearWatched() {
        guard !isClearingWatched else { return }
        let clearAction = UIAlertAction(title: "清除", style: .destructive) { [weak self] _ in
            self?.clearWatched()
        }
        let cancelAction = UIAlertAction(title: NSLocalizedString("Cancel", comment: "Cancel Action"), style: .cancel)
        let alert = UIAlertController(
            title: "清除已看完",
            message: "将从稍后再看中移除所有已看完的视频，此操作无法撤销",
            preferredStyle: .alert
        )
        alert.addAction(clearAction)
        alert.addAction(cancelAction)
        alert.applyBLTheme()
        present(alert, animated: true, completion: nil)
    }

    private func clearWatched() {
        guard !isClearingWatched else { return }
        isClearingWatched = true
        let state = WatchLaterState.shared
        Task { [weak self] in
            defer { self?.isClearingWatched = false }
            do {
                guard state === WatchLaterState.shared else { return }
                try await WebRequest.requestClearViewedToView()
            } catch {
                self?.presentActionError(title: "清除失败", error: error)
                return
            }

            state.invalidateSnapshots()
            guard state === WatchLaterState.shared else { return }
            do {
                let items = try await WebRequest.requestToView()
                self?.collectionVC.displayDatas = items
                self?.lastReloadDate = Date()
            } catch {
                self?.presentActionError(title: "刷新稍后再看失败", error: error)
            }
        }
    }

    func del(with toViewItem: ToViewData) {
        let aid = toViewItem.aid
        let state = WatchLaterState.shared
        guard let target = state.beginMutation(aid: aid, isInWatchLater: false) else { return }
        Task { [weak self] in
            do {
                try await state.submitMutation(aid: aid, isInWatchLater: target)
                self?.collectionVC.displayDatas.removeAll { ($0 as? ToViewData)?.aid == aid }
                self?.reloadData()
            } catch {
                self?.presentActionError(title: "移出稍后再看失败", error: error)
            }
        }
    }

    override func request(page: Int) async throws -> [ToViewData] {
        return try await WebRequest.requestToView()
    }
}

struct ToViewData: PlayableData, Codable {
    let title: String
    let cid: Int
    let aid: Int
    let owner: VideoOwner
    let pic: URL?
    let pubdate: Int
    let duration: Int
    let stat: Stat?

    var durationString: String {
        let formatter = DateComponentsFormatter()
        if duration >= 3600 {
            formatter.allowedUnits = [.hour, .minute, .second]
        } else {
            formatter.allowedUnits = [.minute, .second]
        }
        formatter.zeroFormattingBehavior = .pad
        formatter.unitsStyle = .positional
        return formatter.string(from: TimeInterval(duration)) ?? ""
    }

    struct Stat: Codable, Hashable {
        let view: Int
        let danmaku: Int
    }

    var ownerName: String {
        return owner.name
    }

    var avatar: URL? {
        if owner.face != nil {
            return URL(string: owner.face!)
        }
        return nil
    }

    var date: String? {
        return DateFormatter.stringFor(timestamp: pubdate)
    }

    var overlay: DisplayOverlay? {
        var leftItems = [DisplayOverlay.DisplayOverlayItem]()
        var rightItems = [DisplayOverlay.DisplayOverlayItem]()
        if let stat {
            leftItems.append(DisplayOverlay.DisplayOverlayItem(icon: "play.rectangle", text: stat.view == 0 ? "-" : stat.view.numberString()))
            leftItems.append(DisplayOverlay.DisplayOverlayItem(icon: "list.bullet.rectangle", text: stat.danmaku == 0 ? "-" : stat.danmaku.numberString()))
        }
        rightItems.append(DisplayOverlay.DisplayOverlayItem(icon: nil, text: durationString))
        return DisplayOverlay(leftItems: leftItems, rightItems: rightItems)
    }
}

extension WatchLaterState {
    static let didSubmitMutation = Notification.Name("WatchLaterDidSubmitMutation")
    private static var accountID: Int?
    private static var accountState = WatchLaterState()

    static var shared: WatchLaterState {
        let accountID = AccountManager.shared.activeAccount?.profile.mid
        if accountID != self.accountID {
            self.accountID = accountID
            accountState = WatchLaterState()
        }
        return accountState
    }

    func submitMutation(aid: Int, isInWatchLater: Bool) async throws {
        do {
            guard self === Self.shared else { throw CancellationError() }
            if isInWatchLater {
                try await WebRequest.requestAddToView(aid: aid)
            } else {
                try await WebRequest.requestRemoveToView(aid: aid)
            }
            guard self === Self.shared else { throw CancellationError() }
            completeMutation(aid: aid, isInWatchLater: isInWatchLater)
            NotificationCenter.default.post(name: Self.didSubmitMutation, object: self)
        } catch {
            failMutation(aid: aid)
            throw error
        }
    }
}

extension WebRequest {
    @MainActor
    static func requestToView() async throws -> [ToViewData] {
        struct Resp: Codable {
            var list: [ToViewData]?
        }
        let state = WatchLaterState.shared
        while state === WatchLaterState.shared {
            let revision = state.snapshotRevision
            let res: Resp = try await request(url: "https://api.bilibili.com/x/v2/history/toview")
            try Task.checkCancellation()
            guard state === WatchLaterState.shared else { break }
            let items = res.list ?? []
            // Read again if another refresh or a confirmed write overtook this request.
            if state.replaceAll(aids: items.map(\.aid), ifCurrent: revision) {
                return items
            }
        }
        throw CancellationError()
    }

    /// 清除稍后再看中所有已看完的视频，code != 0 时抛出 RequestError.statusFail
    static func requestClearViewedToView() async throws {
        // POST 请求会由 requestData 自动附带 csrf
        _ = try await requestJSON(method: .post,
                                  url: "https://api.bilibili.com/x/v2/history/toview/del",
                                  parameters: ["viewed": "true"])
    }
}

class ToViewHeaderSupplementaryView: UICollectionReusableView {
    let clearWatchedButton = BLCustomTextButton()
    var onClearWatchedTapped: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(clearWatchedButton)
        clearWatchedButton.title = "清除已看完"
        clearWatchedButton.titleFont = .systemFont(ofSize: 26, weight: .medium)
        clearWatchedButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(30)
            make.top.equalToSuperview().offset(10)
            make.bottom.equalToSuperview().offset(-20)
        }
        clearWatchedButton.onPrimaryAction = { [weak self] _ in
            self?.onClearWatchedTapped?()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
