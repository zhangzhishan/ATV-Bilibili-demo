//
//  VideoQuickActionMenu.swift
//  BilibiliLive
//
//  视频快捷操作菜单：加入/移出稍后再看、收藏视频、不感兴趣。
//  经典 Feed（FeedCollectionViewController）与沉浸式 Feed（FeedFlowBrowserViewController）共用。
//

import UIKit

@MainActor
final class VideoQuickActionMenu {
    static let shared = VideoQuickActionMenu()

    private init() {}

    func present(aid: Int, title: String?, from presenter: UIViewController) {
        guard aid > 0 else { return }
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)

        let state = WatchLaterState.shared
        let isInWatchLater = state.contains(aid: aid)
        let actionTitle = isInWatchLater ? "移出稍后再看" : "加入稍后再看"
        let actionStyle: UIAlertAction.Style = isInWatchLater ? .destructive : .default
        alert.addAction(UIAlertAction(title: actionTitle, style: actionStyle) { [weak presenter] _ in
            guard state === WatchLaterState.shared,
                  let target = state.beginMutation(aid: aid, isInWatchLater: !isInWatchLater)
            else { return }
            Task { [weak presenter] in
                do {
                    try await state.submitMutation(aid: aid, isInWatchLater: target)
                } catch {
                    presenter?.presentActionError(title: actionTitle + "失败", error: error)
                }
            }
        })

        alert.addAction(UIAlertAction(title: "收藏视频", style: .default) { [weak self, weak presenter] _ in
            self?.favorite(aid: aid, presenter: presenter)
        })

        alert.addAction(UIAlertAction(title: "不感兴趣", style: .default) { _ in
            ApiRequest.requestDislike(aid: aid, dislike: true)
        })

        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.applyBLTheme()
        presenter.present(alert, animated: true)
    }

    // MARK: - 收藏

    private func favorite(aid: Int, presenter: UIViewController?) {
        Task { [weak presenter] in
            let favList: [FavListData]
            do {
                favList = try await WebRequest.requestFavVideosList()
            } catch let err {
                presenter?.presentActionError(title: "获取收藏夹失败", error: err)
                return
            }
            guard let presenter, presenter.viewIfLoaded?.window != nil else { return }
            let alert = UIAlertController(title: "收藏", message: nil, preferredStyle: .actionSheet)
            for fav in favList {
                alert.addAction(UIAlertAction(title: fav.title, style: .default) { _ in
                    WebRequest.requestFavorite(aid: aid, mid: fav.id)
                })
            }
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.applyBLTheme()
            presenter.present(alert, animated: true)
        }
    }
}

extension UIViewController {
    func presentActionError(title: String, error: Error) {
        guard !(error is CancellationError), viewIfLoaded?.window != nil else { return }
        var message = "\(error)"
        if let requestError = error as? RequestError,
           case let .statusFail(code, msg) = requestError
        {
            message = "\(msg) (\(code))"
        }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Ok", style: .cancel))
        alert.applyBLTheme()
        present(alert, animated: true)
    }
}

extension WebRequest {
    /// POST /x/v2/history/toview/add，参数 aid + csrf（csrf 由 requestData 自动附带）
    static func requestAddToView(aid: Int) async throws {
        _ = try await requestJSON(method: .post,
                                  url: "https://api.bilibili.com/x/v2/history/toview/add",
                                  parameters: ["aid": aid])
    }

    /// POST /x/v2/history/toview/del，参数 aid + csrf
    static func requestRemoveToView(aid: Int) async throws {
        _ = try await requestJSON(method: .post,
                                  url: "https://api.bilibili.com/x/v2/history/toview/del",
                                  parameters: ["aid": aid])
    }
}
