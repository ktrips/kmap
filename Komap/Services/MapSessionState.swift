import CoreLocation
import Foundation

/// カメラ移動の1回のリクエスト。同じ座標への再移動でも`id`が異なれば
/// 「新しい移動要求」として扱えるようにするためのラッパー。
struct CameraMoveRequest: Equatable {
    let id: UUID
    let coordinate: CLLocationCoordinate2D
    /// このズームレベルまで動かしたい場合に指定する。`nil`の場合は今のズームレベルのまま
    /// 座標だけ移動する（従来通りの挙動）。
    let zoom: Float?

    init(_ coordinate: CLLocationCoordinate2D, zoom: Float? = nil) {
        self.id = UUID()
        self.coordinate = coordinate
        self.zoom = zoom
    }

    static func == (lhs: CameraMoveRequest, rhs: CameraMoveRequest) -> Bool {
        lhs.id == rhs.id
    }
}

/// マップ画面（古地図の選択・不透明度・カメラ位置）とタブ選択を、
/// 「My TimeTrip」など他タブと共有するための状態。
///
/// 「My TimeTrip」から過去のウォーキングを「再スタート」した時、
/// その時に使っていた古地図・不透明度を復元してマップタブへ切り替えるために使う。
@MainActor
final class MapSessionState: ObservableObject {
    @Published var selectedOverlay: HistoricalOverlayMap? = OldMapCatalog.defaultOverlay {
        didSet {
            // 新しく追加された古地図を一度開いたら、アイコンのバッジの数に数えないようにする。
            if let id = selectedOverlay?.id, id != oldValue?.id {
                AppBadgeService.markOverlayOpened(id)
            }
        }
    }
    @Published var overlayOpacity: Double = MapSessionState.defaultOverlayOpacity
    @Published var cameraMoveRequest: CameraMoveRequest?
    /// 古地図オーバーレイを貼り直したい（作り直しではなく、一旦マップから外して
    /// 付け直すだけ）というリクエスト。同じ古地図が選び直された時に使う
    /// （`id`が変わらないと`GoogleMapRepresentable`側の作り直し処理が走らないため）。
    @Published var overlayReattachRequest: UUID?
    @Published var selectedTab: AppTab = .map
    /// 「全ての古地図を表示」が選ばれているかどうか。右上のハンバーガーメニュー内の
    /// 「古地図選択」と、マップ下部の`OverlayControlPanel`の両方から操作する。
    @Published var isShowingAllOverlays: Bool = false
    /// 「新しい古地図を登録」の検索シートを表示するかどうか。
    @Published var isShowingOldMapSearch: Bool = false
    /// 「現在地から古地図を探す」が選ばれたことを`MapScreen`へ伝えるリクエスト
    /// （現在地は`MapScreen`の`LocationManager`が持っているため）。
    @Published var currentLocationSearchRequest: UUID?
    /// 古地図の選び方が「現在地」（現在地を含む古地図を自動で選ぶ）かどうか。
    /// 既定は「現在地」で、他の古地図・「全地図」・「地図無し」を選ぶと`false`になる。
    @Published var isCurrentLocationMode: Bool = true
    /// 地図が最後に止まった時の表示範囲。「古地図を検索」で、作る地図を今見ている範囲や
    /// その周囲に限定するために使う（変わるたびに画面を再描画しないよう`@Published`にはしない）。
    var visibleBounds: OldMapSearchBounds?
    /// 歩行記録中（iPhone本体・Apple Watchどちらでも）かどうか。`MapScreen`が
    /// 実際の記録状態（`LocationManager.isRecordingWalk`等）と同期させる。左上・下部の
    /// 古地図コントロールなど、`MapScreen`の外からも「今歩いているか」を参照したい
    /// 場面のために公開している。
    @Published var isWalking: Bool = false

    private static let defaultOverlayOpacityKey = "defaultOverlayOpacity"
    /// セットアップ画面で変更していない場合の、古地図濃度の初期値。
    private static let fallbackDefaultOverlayOpacity: Double = 0.5
    /// 歩いて記録中は「古地図の上を歩いている」ように見せたいので、古地図が
    /// 選ばれていなければ自動で表示し、不透明度もこの値まで引き上げる
    /// （既にこれより濃く見せている場合はそのまま）。
    static let walkingOverlayOpacity: Double = 0.5

    /// 古地図が表示されていなければ（選択なし、かつ「全ての古地図を表示」でもない）
    /// デフォルトの古地図を選び直し、不透明度も歩行中の見やすさを確保できる値まで
    /// 引き上げる。歩行記録中に古地図の選択が意図せず外れてしまった時、
    /// 左上・下部の古地図コントロールをもう一度押すだけで復帰できるようにするために使う。
    func restoreOldMapForWalking() {
        isCurrentLocationMode = false
        if selectedOverlay == nil && !isShowingAllOverlays {
            selectedOverlay = OldMapCatalog.defaultOverlay
        }
        if overlayOpacity < Self.walkingOverlayOpacity {
            overlayOpacity = Self.walkingOverlayOpacity
        }
    }

    /// 起動時・「セットアップ」で変更していない限り古地図濃度に使う値。
    /// セットアップ画面の設定を保存・反映するために`UserDefaults`に永続化する。
    static var defaultOverlayOpacity: Double {
        get {
            let stored = UserDefaults.standard.object(forKey: defaultOverlayOpacityKey) as? Double
            return stored ?? fallbackDefaultOverlayOpacity
        }
        set {
            UserDefaults.standard.set(newValue, forKey: defaultOverlayOpacityKey)
        }
    }

    /// 古地図のリージョンを切り替える（「設定」と「古地図を選択」の両方から呼ぶ）。
    /// 別のリージョンの古地図が「最初に表示する古地図」や表示中の古地図だった場合は、
    /// 選択肢から消えたまま残らないよう、新しいリージョンの既定の古地図に戻す。
    func changeRegion(to region: MapRegion) {
        guard AppSettings.mapRegion != region else { return }
        AppSettings.mapRegion = region
        if let defaultID = AppSettings.defaultOverlayMapID, OldMapCatalog.isHiddenBySettings(overlayID: defaultID) {
            AppSettings.defaultOverlayMapID = AppSettings.defaultOverlayCurrentLocationToken
        }
        if let selected = selectedOverlay, OldMapCatalog.isHiddenBySettings(selected) {
            selectedOverlay = OldMapCatalog.defaultOverlay
        }
        // 選べる古地図が変わるので、アイコンのバッジの数も計算し直す。
        AppBadgeService.refresh()
    }

    /// 「セットアップ」画面から呼ぶ。次回以降の起動時に使うデフォルト濃度として保存しつつ、
    /// 今表示中の濃度にもすぐ反映する。
    func updateDefaultOverlayOpacity(_ value: Double) {
        Self.defaultOverlayOpacity = value
        overlayOpacity = value
    }

    func moveCamera(to coordinate: CLLocationCoordinate2D, zoom: Float? = nil) {
        cameraMoveRequest = CameraMoveRequest(coordinate, zoom: zoom)
    }

    /// 「設定」の「最初に表示する古地図」（現在地・全地図・特定の古地図）を、起動時の状態に反映する。
    init() {
        switch AppSettings.defaultOverlayMapID {
        case AppSettings.defaultOverlayAllToken:
            isShowingAllOverlays = true
            isCurrentLocationMode = false
        case let id? where id != AppSettings.defaultOverlayCurrentLocationToken:
            if let overlay = OldMapCatalog.resolve(id: id), !OldMapCatalog.isHiddenBySettings(overlay) {
                selectedOverlay = overlay
                isCurrentLocationMode = false
            }
        default:
            break // 現在地（最初に現在地が取れた時に、現在地を含む古地図を自動で選ぶ）
        }
    }

    func requestCurrentLocationSearch() {
        currentLocationSearchRequest = UUID()
    }

    /// 古地図の選択メニューから、今表示中と同じ古地図であっても選び直された時に呼ぶ。
    /// 歩行中にGoogle Maps SDK側のGPU不具合で古地図が見えなくなった時、
    /// もう一度同じ古地図を選ぶだけでオーバーレイを貼り直して復帰できるようにするため。
    func requestOverlayReattach() {
        overlayReattachRequest = UUID()
    }

    /// 「My TimeTrip」の記録から、その時の古地図・不透明度・位置を復元してマップタブへ移動する。
    func resume(overlayMapID: String?, overlayOpacity: Double, cameraTarget: CLLocationCoordinate2D?) {
        isShowingAllOverlays = false
        selectedOverlay = OldMapCatalog.resolve(id: overlayMapID)
        self.overlayOpacity = overlayOpacity
        if let cameraTarget {
            moveCamera(to: cameraTarget)
        }
        selectedTab = .map
    }
}

enum AppTab: Hashable {
    case map
    case myTimeTrip
    case settings
}
