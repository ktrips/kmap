import Foundation
import UserNotifications

/// アプリアイコン右上の赤いバッジに出す数字を決めて、アイコンに設定する。
///
/// 数えるのは次の 2 つ。
/// 1. 未完了の記録: 記録中の旅、または「完了」を押した後に保存・破棄をまだ決めていない記録。
///    途中の状態は端末に保存せず、いま開いているアプリの中の状態だけを見る。
/// 2. 新しく追加された古地図: アプリのアップデートで増えた同梱の古地図のうち、まだ開いていないもの。
///    一度開いた（選んだ・詳細を見た）古地図は数えない。
///
/// 選んでいるリージョンの外の古地図は選べないので、数えない。
/// バナー通知は出さず、バッジだけを更新する（通知の許可も「バッジ」だけ求める）。
/// アイコンのバッジに数えている内容を、画面（「マイ時空旅」のお知らせカード）に見せるための状態。
/// `AppBadgeService.refresh()`が更新する。
@MainActor
final class AppBadgeModel: ObservableObject {
    static let shared = AppBadgeModel()

    /// 記録中、または保存・破棄を決めていない記録があるか。
    @Published private(set) var hasUnfinishedWalk = false
    /// まだ開いていない新しい古地図（いま選べるリージョンのもの）。
    @Published private(set) var newOverlays: [HistoricalOverlayMap] = []

    /// アイコンのバッジに出している数字。
    var count: Int { (hasUnfinishedWalk ? 1 : 0) + newOverlays.count }

    fileprivate func update(hasUnfinishedWalk: Bool, newOverlays: [HistoricalOverlayMap]) {
        if self.hasUnfinishedWalk != hasUnfinishedWalk { self.hasUnfinishedWalk = hasUnfinishedWalk }
        if self.newOverlays.map(\.id) != newOverlays.map(\.id) { self.newOverlays = newOverlays }
    }
}

@MainActor
enum AppBadgeService {
    /// バッジ機能を入れた版までに同梱されていた古地図のID。
    /// 端末に「確認済みの古地図の一覧」がまだ無い時（この機能が初めて動いた時）の基準に使う。
    /// 以降は端末に保存した一覧と比べるので、この一覧は更新しなくてよい。
    private static let baselineBundledIDs: Set<String> = [
        "edo-castle-1850s", "asakusa-edo", "meiji-writers", "nihonbashi-edo", "goshiki-fudo-meiji",
        "basho-oku-no-hosomichi-meiji", "akasaka-kioicho-meiji", "tokaido-edo", "nakasendo-edo",
        "ginza-kabukiza", "oyama-kaido", "kiminona-seichi", "ghibli-seichi", "tokyo-toilet-perfect-days",
        "amsterdam-medieval", "helsinki-old-town", "stockholm-old-town", "tallinn-old-town",
        "paris-montmartre", "london-shakespeare", "brussels-1850", "easterneurope-heritage",
        "balkans-heritage", "ottoman-conquest", "beijing-qing", "xian-changan", "lhasa-holy-city",
        "angkor-yasodharapura", "delhi-shahjahanabad", "isfahan-safavid", "jerusalem-old-city",
        "boston-colonial", "newyork-new-amsterdam", "mexico-tenochtitlan", "cusco-inca",
        "buenosaires-colonial",
    ]

    private static let knownIDsKey = "appBadge.knownBundledOverlayIDs"
    private static let unopenedIDsKey = "appBadge.unopenedNewOverlayIDs"
    private static let permissionAskedKey = "appBadge.permissionAsked"

    /// 記録中、または保存・破棄を決めていない記録があるか（`MapScreen`が知らせる）。
    private static var hasUnfinishedWalk = false

    /// 未完了の記録の有無が変わった時に呼ぶ。
    static func setUnfinishedWalk(_ value: Bool) {
        guard hasUnfinishedWalk != value else { return }
        hasUnfinishedWalk = value
        refresh()
    }

    /// 古地図を開いた（選んだ・詳細を見た）時に呼ぶ。同じ古地図を何度開いても、一度目以降は何もしない。
    static func markOverlayOpened(_ id: String) {
        var unopened = storedSet(unopenedIDsKey)
        guard unopened.remove(id) != nil else { return }
        UserDefaults.standard.set(Array(unopened), forKey: unopenedIDsKey)
        refresh()
    }

    /// バッジの数字を計算し直して、アイコンに設定する。
    /// 起動・フォアグラウンド・バックグラウンドに移る時、リージョンを変えた時などに呼ぶ。
    static func refresh() {
        detectNewOverlays()
        let newOverlays = unopenedNewOverlays()
        AppBadgeModel.shared.update(hasUnfinishedWalk: hasUnfinishedWalk, newOverlays: newOverlays)
        apply((hasUnfinishedWalk ? 1 : 0) + newOverlays.count)
    }

    /// いま選べる（リージョンの内側の）新しい古地図を、すべて確認済みにする。
    /// 「マイ時空旅」のお知らせカードの「すべて確認済みにする」から呼ぶ。
    static func markAllNewOverlaysOpened() {
        var unopened = storedSet(unopenedIDsKey)
        unopened.subtract(unopenedNewOverlays().map(\.id))
        UserDefaults.standard.set(Array(unopened), forKey: unopenedIDsKey)
        refresh()
    }

    // MARK: - 新しく追加された古地図

    /// 前回確認した同梱の古地図の一覧と比べて、増えたものを「未開封」の一覧に加える。
    /// 確認済みの一覧は、いまの同梱の古地図に置き換える。
    private static func detectNewOverlays() {
        let bundled = Set(OldMapCatalog.all.map(\.id))
        let defaults = UserDefaults.standard
        let known = defaults.object(forKey: knownIDsKey) == nil
            ? baselineBundledIDs
            : storedSet(knownIDsKey)

        var unopened = storedSet(unopenedIDsKey)
        unopened.formUnion(bundled.subtracting(known))
        unopened.formIntersection(bundled)

        defaults.set(Array(bundled), forKey: knownIDsKey)
        defaults.set(Array(unopened), forKey: unopenedIDsKey)
    }

    /// 未開封の古地図のうち、いま選んでいるリージョンで選べるもの（同梱の一覧の並び順）。
    private static func unopenedNewOverlays() -> [HistoricalOverlayMap] {
        let unopened = storedSet(unopenedIDsKey)
        return OldMapCatalog.all.filter {
            unopened.contains($0.id) && !OldMapCatalog.isHiddenBySettings($0)
        }
    }

    // MARK: - アイコンへの反映

    private static func apply(_ count: Int) {
        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            // 数字を出す時にだけ、バッジの許可を一度求める（数字が0の間は求めない）。
            if count > 0, !UserDefaults.standard.bool(forKey: permissionAskedKey) {
                UserDefaults.standard.set(true, forKey: permissionAskedKey)
                _ = try? await center.requestAuthorization(options: [.badge])
            }
            try? await center.setBadgeCount(count)
        }
    }

    private static func storedSet(_ key: String) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }
}
