import CoreLocation
import PhotosUI
import SwiftData
import SwiftUI

/// メインのマップ画面。現在地・古地図オーバーレイ・タップ操作をまとめる。
struct MapScreen: View {
    @StateObject private var locationManager = LocationManager()
    @StateObject private var watchConnectivity = WatchConnectivityManager()
    /// `AppSettings.cameraLinkHost`はUserDefaultsを直接読み書きするだけで、
    /// SwiftUIの状態変更としては扱われない。「設定」画面でホストを変更しても
    /// このマップ画面（常時マウントされたまま）の`Menu`が再描画されず、
    /// 「未設定なのに連携カメラの選択肢が残ったまま」になり得るため、
    /// `@AppStorage`で同じキーを直接監視し、確実に再描画されるようにする。
    @AppStorage("cameraLinkHost") private var cameraLinkHostRaw: String = ""
    /// `AppSettings.currentLocationIconStyle`と同じキーを`@AppStorage`で直接監視し、
    /// 「設定」画面で見た目を変えたらこのマップ画面（常時マウントされたまま）の
    /// 現在地マークにもすぐ反映されるようにする（`cameraLinkHostRaw`と同じ理由）。
    @AppStorage("currentLocationIconStyle") private var currentLocationIconStyleRaw: String = CurrentLocationIconStyle.blueDot.rawValue
    /// `AppSettings.mapRegion`と同じキー。設定でリージョンを切り替えた時に、全地図表示の古地図・
    /// チェックポイントとWatchへ送る古地図の一覧を作り直すために監視する。
    @AppStorage(AppSettings.mapRegionKey) private var mapRegionRaw = MapRegion.japan.rawValue
    @EnvironmentObject private var authService: AuthService
    @EnvironmentObject private var mapSession: MapSessionState
    @EnvironmentObject private var plusStore: PlusStore
    /// Komap Plus の比較ページを開く理由（写真投稿を押した・初めて旅を保存した）。
    @State private var plusPaywallReason: PlusFeature?
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WalkRoute.startedAt, order: .reverse) private var allSavedRoutes: [WalkRoute]
    @Query private var allCollectedStamps: [CollectedStamp]
    @Query private var allPhotoPosts: [WalkPhotoPost]
    /// 今サインインしているアカウントで保存したものだけ（`AccountOwned`）。
    private var savedRoutes: [WalkRoute] { allSavedRoutes.owned(by: authService.userID) }
    /// 今サインインしているアカウントで保存したものだけ（`AccountOwned`）。
    private var collectedStamps: [CollectedStamp] { allCollectedStamps.owned(by: authService.userID) }
    /// 今サインインしているアカウントで保存したものだけ（`AccountOwned`）。
    private var photoPosts: [WalkPhotoPost] { allPhotoPosts.owned(by: authService.userID) }

    /// 古地図の選択メニューで直前に選ばれていた古地図のID。同じ古地図が選び直された
    /// 時だけオーバーレイの貼り直しリクエストを出すために使う（`mapSession.selectedOverlay`
    /// 自体は`@Published`のため、同じ値を代入してもここより先にpublishされてしまい、
    /// 選び直し後の値との比較には使えない）。
    @State private var lastSelectedOverlayID: String?
    /// 起動後、最初に現在地が取れた時に一度だけ「現在地」の古地図を自動選択したかどうか。
    @State private var didAutoSelectCurrentLocationOverlay = false
    /// 「現在地から古地図を探す」で見つからなかった時などに見せる案内。
    @State private var currentLocationSearchMessage: String?
    /// チェックポイントのマーカー上の小さなアイコンボタンがタップされた時に表示する史跡。
    @State private var tappedCheckpoint: HistoricSite?
    /// 地図の3秒長押しで、チェックポイントを追加するか確認している地点。
    @State private var checkpointAddRequest: CheckpointAddRequest?
    /// 地図上の写真ピンがタップされた時に表示する投稿。
    @State private var tappedPhotoPost: WalkPhotoPost?
    @State private var newlyCollectedSite: HistoricSite?
    @State private var newlyCollectedStamp: CollectedStamp?
    /// 記録中のウォーキングを識別するID。停止時に`WalkRoute`へそのまま使い、
    /// 記録中に獲得した御朱印もこのIDで紐付ける。
    @State private var activeWalkSessionID: UUID?
    /// 記録を開始した日時。歩いた時間の算出に使う。
    @State private var activeWalkStartedAt: Date?
    /// 「記録終了」を押した直後、保存するかどうかの確認待ちになっているルート。
    /// 「保存する」が選ばれたらこの内容で`WalkRoute`を作成する。
    @State private var pendingWalkRoute: PendingWalkRoute?
    /// 前回の記録中にアプリが落ちる等して正常に終われず、一時保存だけ残っていた場合の
    /// 復元候補。`nil`でない間、復元方法を選ぶダイアログを出す。
    @State private var recoveredWalkDraft: InProgressWalkDraftStore.Draft?
    /// 動きがない時間が続き、自動的に一時停止した時に見せる確認ダイアログ。
    @State private var isShowingAutoPauseAlert = false
    /// 最長記録時間を超えて自動的に保存・終了した時に見せる通知ダイアログ。
    @State private var isShowingMaxDurationAlert = false
    /// 記録中に自由なタイミングで写真を投稿するためのピッカー選択値。
    @State private var photoPostPickerItem: PhotosPickerItem?
    /// 「写真投稿」メニューの「iPhoneで撮る」で開いたカメラ画面の左下ボタンから
    /// ライブラリに切り替えた時に、`.photosPicker`をプログラム的に開くためのフラグ
    /// （`Menu`内に`PhotosPicker`を直接置くと開かないため）。
    @State private var isShowingPhotoLibraryPicker = false
    /// カメラ画面の左下ボタンでライブラリに切り替える時、`fullScreenCover`の
    /// 閉じるアニメーションと`.photosPicker`の表示が同時に起きて競合しないよう、
    /// カメラが完全に閉じ終わってからライブラリを開くための一時フラグ。
    @State private var shouldShowPhotoLibraryAfterCameraDismiss = false
    @State private var isPostingPhoto = false
    /// 写真投稿で獲得したポイントを一瞬だけ知らせるトースト表示。
    @State private var pointsToastMessage: String?
    /// 写真投稿のクラウドアップロードに失敗した時のメッセージ。
    /// 失敗しても端末には保存されているが、原因がわかるよう表示しておく。
    @State private var photoSyncErrorMessage: String?
    /// Watch自身のGPSで記録中かどうか（GPSはWatch側、iPhoneはこの状態を表示するだけ）。
    @State private var isWatchTrackingActive = false
    @State private var isWatchTrackingPaused = false
    /// Watch自身のGPSで記録中のセッションID。iPhone側の`activeWalkSessionID`が無い間、
    /// このIDで写真投稿・御朱印獲得を紐付け、記録終了時に届く`WalkRoute`と一致させる。
    @State private var activeWatchSessionID: UUID?
    /// Watch単体のGPSで記録中、Watchから転送されてきた軌跡。iPhone側の地図にも
    /// リアルタイムで表示するために使う（GPS自体はWatch側のまま）。
    @State private var watchTrackedPath: [CLLocationCoordinate2D] = []
    /// iPhoneで記録中（`activeWalkSessionID`）、Watchも接続していれば伴走させている
    /// Watch自身のGPSから届いた軌跡。iPhone単体のGPSより正確なことが多いため、
    /// 記録の表示・保存には、より多くの点を捉えられている方（＝より完全な方）を使う
    /// （`displayedLiveWalkPath`／`stopWalkRecording`参照）。
    @State private var companionWatchPath: [CLLocationCoordinate2D] = []
    /// カメラで写真を撮って投稿するためのシート表示状態。
    @State private var isShowingPhotoPostCamera = false
    /// 現在地にカメラを追従させ続けるかどうか。基本は現在地中心のままにし、
    /// ユーザーが指で地図をドラッグ・ピンチ操作したら追従をやめる
    /// （現在地ボタンを押す・「スタート」を押すと再び追従を始める）。
    @State private var isFollowingCurrentLocation = true

    private let syncService = SyncService()
    private let stepCounter = StepCounter()
    /// Apple Watchと連携して歩いた記録の歩数を、Apple Healthからより正確に取得するために使う。
    private let healthKitStepReader = HealthKitStepReader()
    private let healthKitWorkoutSaver = HealthKitWorkoutSaver()

    /// この距離（メートル）以内にチェックポイントへ近づいたら御朱印を獲得する。
    private let stampCollectionRadiusMeters: CLLocationDistance = 60

    /// 「スタート」を押した瞬間、現在地へ寄ってマークが見やすくなるよう
    /// 合わせるズームレベル。現在地ボタン単体では従来通り現在のズームを保つ。
    private let walkStartZoom: Float = 18

    /// 画面下部に浮かせているパネル（アクションボタン＋古地図コントロール）が占める高さ。
    /// Google純正の現在地ボタンなどがこのパネルに隠れて押せなくなるのを防ぐため、
    /// `GoogleMapRepresentable` にこの分の下余白を持たせる。
    private let bottomPanelHeight: CGFloat = 100

    /// 完了・失敗のトーストメッセージの上余白。`RootView`が上部中央に重ねている
    /// 選択中の古地図名ラベル（padding.top 8、高さ含めて約40pt）の下に来るよう、
    /// それより大きい値にして重ならないようにする。
    private static let toastTopPadding: CGFloat = 56

    /// 獲得済み御朱印のサイトID集合。`savedWalkPaths`と同じ理由（GPS更新のたびの
    /// `body`再評価）で計算プロパティのままにせず、実際に獲得済み件数が変わった時
    /// だけ`recomputeCollectedSiteIDs()`で更新する。
    @State private var cachedCollectedSiteIDs: Set<String> = []

    private func recomputeCollectedSiteIDs() {
        cachedCollectedSiteIDs = Set(collectedStamps.map(\.siteID))
    }

    /// 地図に描く保存済みルートの座標配列（非表示に設定したものは除く）。
    ///
    /// - Important: `cachedActiveCheckpoints`と同じ理由で、GPSの更新など無関係な
    ///   `body`再評価のたびに、保存済み全ルートぶんの座標配列（記録が長いほど数千点に
    ///   及ぶこともある）を毎回作り直すのは無駄が大きい。ルートの追加・削除・
    ///   表示/非表示切り替えがあった時だけ`recomputeSavedWalkPaths()`で更新する。
    @State private var cachedSavedWalkPaths: [[CLLocationCoordinate2D]] = []

    private func recomputeSavedWalkPaths() {
        cachedSavedWalkPaths = savedRoutes.filter { !$0.isHiddenOnMap }.map(\.coordinates)
    }

    private var isCameraLinkConfigured: Bool {
        !cameraLinkHostRaw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var currentLocationIconStyle: CurrentLocationIconStyle {
        CurrentLocationIconStyle(rawValue: currentLocationIconStyleRaw) ?? .blueDot
    }

    /// 現在選択中の古地図に紐づくチェックポイント（5箇所程度）。
    /// 「全ての古地図を表示」中は、同梱・登録済みの古地図すべてのチェックポイントを返す。
    /// 同じ実在の場所が複数の古地図（谷中七福神と上野の不忍池辯天堂など）にまたがって
    /// 登録されている場合、マーカーが同じ座標に重なって表示がおかしくなるため、
    /// 座標が同じチェックポイントは1つにまとめる。
    ///
    /// - Important: GPSの更新など、選択中の古地図と無関係な理由でもこの画面のbodyは
    ///   頻繁に再評価される。ここを計算プロパティのままにすると、その都度
    ///   （「全ての古地図を表示」中は約70件の）フィルタ処理をやり直すことになるため、
    ///   `cachedActiveCheckpoints`に結果をキャッシュし、実際に古地図の選択が
    ///   変わった時だけ`recomputeActiveCheckpoints()`で更新する。
    @State private var cachedActiveCheckpoints: [HistoricSite] = []

    private func recomputeActiveCheckpoints() {
        if mapSession.isShowingAllOverlays {
            var seenCoordinateKeys = Set<String>()
            cachedActiveCheckpoints = HistoricSiteCatalog.visibleIncludingCustom.filter { site in
                let key = "\((site.coordinate.latitude * 100_000).rounded()),\((site.coordinate.longitude * 100_000).rounded())"
                return seenCoordinateKeys.insert(key).inserted
            }
        } else {
            cachedActiveCheckpoints = HistoricSiteCatalog.sites(forOverlayID: mapSession.selectedOverlay?.id)
        }
    }

    /// 地図の長押しした地点に、チェックポイントを追加できる古地図があれば確認を出す。
    /// 1枚表示中はその古地図（範囲の外でも追加できる）、全地図表示中はその地点を含む古地図が対象。
    /// 同梱の古地図は管理者だけ、自分で追加した古地図は誰でも追加できる（`OverlayCheckpointEditing`）。
    private func requestCheckpointAdd(at coordinate: CLLocationCoordinate2D) {
        let candidates = mapSession.isShowingAllOverlays
            ? OldMapCatalog.visibleIncludingCustom.filter { $0.contains(coordinate) }
            : [mapSession.selectedOverlay].compactMap { $0 }
        guard let overlay = candidates.first(where: {
            OverlayCheckpointEditing.canEditCheckpoints(overlayID: $0.id, isAdmin: authService.isAdmin)
        }) else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        checkpointAddRequest = CheckpointAddRequest(overlay: overlay, coordinate: coordinate)
    }

    private func addCheckpoint(_ request: CheckpointAddRequest, name: String, summary: String) {
        OverlayCheckpointEditing.addCheckpoint(
            toOverlayID: request.overlay.id, name: name, summary: summary, coordinate: request.coordinate
        )
        recomputeActiveCheckpoints()
        // 公開中の自分の古地図なら、「みんなの古地図」の公開データにも反映する。
        guard CustomOverlayMapStore.isPublic(id: request.overlay.id) else { return }
        let mapID = request.overlay.id
        let userID = authService.userID
        let displayName = authService.displayName
        Task {
            try? await OverlayMapShareService().publish(mapID: mapID, userID: userID, ownerDisplayName: displayName)
        }
    }

    /// 現在地を含む古地図（同梱・追加済みの両方）を探して選択する。1枚も無ければ、
    /// 現在地付近の古地図を新しく作る検索画面へ移る（その場所の名前を検索文に入れておく）。
    private func searchOldMapAtCurrentLocation() async {
        guard let location = locationManager.currentLocation else {
            currentLocationSearchMessage = "現在地を取得できませんでした。位置情報の許可を確認して、もう一度お試しください。"
            return
        }

        if selectOverlayContaining(location) { return }

        guard AppSettings.allowAddingNewMapContent, SecretsConfig.isOldMapSearchConfigured else {
            currentLocationSearchMessage = "現在地を含む古地図はありませんでした。現在地から古地図を作るには、「設定」→「アドバンス設定」→「AI設定」で\(AppSettings.aiProvider.apiKeyLabel)を設定し、「新しい地図を追加」をオンにしてください。"
            return
        }

        let placeName = await Self.placeName(for: location)
        let coordinateText = String(format: "緯度%.4f・経度%.4f", location.latitude, location.longitude)
        OldMapSearchCache.shared.clear()
        OldMapSearchCache.shared.query = "\(placeName ?? "現在地")付近（\(coordinateText)）の古地図を見つけて"
        mapSession.isShowingOldMapSearch = true
    }

    /// 現在地を含む古地図があれば、それを選択して`true`を返す（複数ある時は中心が最も近いもの）。
    @discardableResult
    private func selectOverlayContaining(_ location: CLLocationCoordinate2D) -> Bool {
        let matches = OldMapCatalog.visibleIncludingCustom.filter { $0.contains(location) }
        guard let nearest = matches.min(by: {
            distanceToCenter($0, from: location) < distanceToCenter($1, from: location)
        }) else { return false }
        mapSession.isShowingAllOverlays = false
        if nearest.id == mapSession.selectedOverlay?.id {
            mapSession.requestOverlayReattach()
        }
        mapSession.selectedOverlay = nearest
        mapSession.isCurrentLocationMode = true
        lastSelectedOverlayID = nearest.id
        // 古地図の選択に伴うカメラのフィットの後で、画面の中心を現在地に合わせる。
        mapSession.moveCamera(to: location)
        return true
    }

    private func distanceToCenter(_ overlay: HistoricalOverlayMap, from location: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: overlay.center.latitude, longitude: overlay.center.longitude)
            .distance(from: CLLocation(latitude: location.latitude, longitude: location.longitude))
    }

    /// 現在地の地名（市区町村＋町名など）。取得できなければ`nil`。
    private static func placeName(for location: CLLocationCoordinate2D) async -> String? {
        let placemarks = try? await CLGeocoder().reverseGeocodeLocation(
            CLLocation(latitude: location.latitude, longitude: location.longitude),
            preferredLocale: Locale(identifier: "ja_JP")
        )
        guard let placemark = placemarks?.first else { return nil }
        let parts = [placemark.administrativeArea, placemark.locality, placemark.subLocality].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined()
    }

    /// 今の記録セッションのID。iPhoneでの記録中は`activeWalkSessionID`、
    /// Apple Watch単体での記録中は`activeWatchSessionID`を使う。
    /// 御朱印獲得・写真投稿を、後で作られる`WalkRoute`と正しく紐付けるために使う。
    private var currentSessionID: UUID? {
        activeWalkSessionID ?? activeWatchSessionID
    }

    /// 地図に描く「記録中の軌跡」。Apple Watch単体で記録中はWatchから転送された軌跡、
    /// iPhoneで記録中は、Watchが伴走していてiPhone自身より多くの点を捉えられていれば
    /// そちらを、そうでなければiPhone自身のGPSを使う。
    private var displayedLiveWalkPath: [CLLocationCoordinate2D] {
        if isWatchTrackingActive { return watchTrackedPath }
        if companionWatchPath.count > locationManager.walkPath.count { return companionWatchPath }
        return locationManager.walkPath
    }

    private var isCheckInSheetPresented: Binding<Bool> {
        Binding(
            get: { newlyCollectedSite != nil && newlyCollectedStamp != nil },
            set: { isPresented in
                if !isPresented {
                    newlyCollectedSite = nil
                    newlyCollectedStamp = nil
                }
            }
        )
    }

    /// 地図本体（`body`の式が大きくなりすぎて型検査が終わらなくなるため分けている）。
    private var mapLayer: some View {
        GoogleMapRepresentable(
            overlayMap: mapSession.selectedOverlay,
            overlayOpacity: Float(mapSession.overlayOpacity),
            currentLocation: locationManager.currentLocation,
            currentHeading: locationManager.currentCourse,
            currentLocationIconStyle: currentLocationIconStyle,
            showAllOverlays: mapSession.isShowingAllOverlays,
            moveCameraRequest: mapSession.cameraMoveRequest,
            reattachOverlayRequest: mapSession.overlayReattachRequest,
            bottomInset: bottomPanelHeight,
            savedWalkPaths: cachedSavedWalkPaths,
            liveWalkPath: displayedLiveWalkPath,
            isRecordingWalk: locationManager.isRecordingWalk || isWatchTrackingActive,
            checkpoints: cachedActiveCheckpoints,
            collectedSiteIDs: cachedCollectedSiteIDs,
            photoPosts: photoPosts,
            onTap: { coordinate in
                handleMapTap(at: coordinate)
            },
            onCheckpointTap: { site in
                // 「全ての古地図を表示」中でも、チェックポイントの名称を押した時は
                // 単体表示に切り替えず（他のマーカーが消えてしまうため）、
                // そのまま詳細シートを開く。
                tappedCheckpoint = site
            },
            onPhotoPostTap: { post in
                tappedPhotoPost = post
            },
            onLongPress: { coordinate in
                requestCheckpointAdd(at: coordinate)
            },
            onUserPanned: {
                isFollowingCurrentLocation = false
            },
            onVisibleBoundsChange: { bounds in
                mapSession.visibleBounds = bounds
            }
        )
        .ignoresSafeArea()
        .modifier(CheckpointAddPrompt(request: $checkpointAddRequest, onAdd: addCheckpoint))
        // 管理者がクラウドで追加・非表示にしたチェックポイントを読み直した時に、地図の表示も作り直す。
        .onReceive(NotificationCenter.default.publisher(for: AdminCheckpointCloud.didChange)) { _ in
            recomputeActiveCheckpoints()
        }
        // 記録中、または保存・破棄を決めていない記録がある間は、アイコンのバッジに1件として数える。
        .onChange(of: activeWalkSessionID != nil || pendingWalkRoute != nil) { _, hasUnfinishedWalk in
            AppBadgeService.setUnfinishedWalk(hasUnfinishedWalk)
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            mapLayer

            VStack(spacing: 12) {
                actionButtonsRow
                OverlayControlPanel(
                    selectedOverlay: $mapSession.selectedOverlay,
                    overlayOpacity: $mapSession.overlayOpacity,
                    isShowingAllOverlays: $mapSession.isShowingAllOverlays,
                    onSelect: { overlay in
                        // カメラ移動は`GoogleMapRepresentable`側で、古地図の範囲と
                        // チェックポイントが収まるよう自動的に行う。
                        // 既に選択中と同じ古地図が選び直された場合だけ、歩行中に
                        // GPU不具合で消えてしまった古地図を復帰できるよう、
                        // オーバーレイの貼り直しをリクエストする（新しい古地図への
                        // 切り替えは`GoogleMapRepresentable`側の通常の作り直し処理で
                        // 十分なため、毎回リクエストして余計な再描画を増やさない）。
                        if overlay?.id == lastSelectedOverlayID {
                            mapSession.requestOverlayReattach()
                        }
                        lastSelectedOverlayID = overlay?.id
                    },
                    onRequestSearch: {
                        mapSession.isShowingOldMapSearch = true
                    }
                )
            }
            .padding(.bottom, 12)
            .onChange(of: mapSession.currentLocationSearchRequest) { _, request in
                guard request != nil else { return }
                mapSession.currentLocationSearchRequest = nil
                Task { await searchOldMapAtCurrentLocation() }
            }
            .alert(
                "現在地から古地図を探す",
                isPresented: Binding(
                    get: { currentLocationSearchMessage != nil },
                    set: { if !$0 { currentLocationSearchMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(currentLocationSearchMessage ?? "")
            }
        }
        .overlay(alignment: .top) {
            if let pointsToastMessage {
                Text(pointsToastMessage)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color(red: 0.72, green: 0.53, blue: 0.15), in: Capsule())
                    .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
                    .padding(.top, Self.toastTopPadding)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
            } else if let photoSyncErrorMessage {
                Text(photoSyncErrorMessage)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.red, in: Capsule())
                    .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
                    .padding(.top, Self.toastTopPadding)
                    .multilineTextAlignment(.center)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $mapSession.isShowingOldMapSearch) {
            OldMapSearchView(onAdd: { overlay in
                mapSession.isCurrentLocationMode = false
                mapSession.selectedOverlay = overlay
                mapSession.requestOverlayReattach()
            })
        }
        // 「動きがない時の自動一時停止」「最長記録時間の超過」の通知を、独立したViewの
        // `.alert`に切り出す。`CacheSyncObserver`と同じ理由（巨大な修飾子チェーンに
        // 直接`.alert`を足すと型検査がタイムアウトすることを確認したため）。
        .background(
            RecordingSafetyAlertsObserver(
                locationManager: locationManager,
                isShowingAutoPauseAlert: $isShowingAutoPauseAlert,
                isShowingMaxDurationAlert: $isShowingMaxDurationAlert,
                onResumeRecording: {
                    locationManager.resumeRecordingWalk()
                    locationManager.acknowledgeAutoPauseNotice()
                },
                onSaveAndStop: {
                    locationManager.acknowledgeAutoPauseNotice()
                    stopWalkRecording(autoSave: false)
                },
                onMaxDurationExceeded: {
                    stopWalkRecording(autoSave: true)
                }
            )
        )
        .sheet(item: $tappedCheckpoint) { site in
            CheckpointInfoSheet(
                site: site,
                overlayMap: OldMapCatalog.overlay(withID: site.overlayMapID),
                checkInPhoto: collectedStamps.first { $0.siteID == site.id }?.photo,
                isAlreadyCollected: cachedCollectedSiteIDs.contains(site.id),
                nearbyPastRouteID: nearbyPastRouteID(for: site),
                isCurrentlyNearby: isCurrentlyNearby(site),
                currentSessionID: currentSessionID,
                onManualCheckIn: { walkRouteID in
                    manuallyCheckIn(site, walkRouteID: walkRouteID)
                    tappedCheckpoint = nil
                },
                onDeleted: {
                    tappedCheckpoint = nil
                    recomputeActiveCheckpoints()
                }
            )
        }
        .sheet(item: $tappedPhotoPost) { post in
            PhotoPostPreviewSheet(post: post)
        }
        .sheet(isPresented: isCheckInSheetPresented) {
            if let newlyCollectedSite, let newlyCollectedStamp {
                StampCheckInSheet(site: newlyCollectedSite, stamp: newlyCollectedStamp)
            }
        }
        .onAppear {
            locationManager.requestPermissionIfNeeded()
            locationManager.isAutoPauseForInactivityEnabled = AppSettings.autoPauseWhenStationary
        locationManager.stationaryAutoPauseInterval = TimeInterval(AppSettings.stationaryAutoPauseMinutes * 60)
            syncWatchState()
            recomputeActiveCheckpoints()
            recomputeSavedWalkPaths()
            recomputeCollectedSiteIDs()
            mapSession.isWalking = locationManager.isRecordingWalk || isWatchTrackingActive
            // 今まさに記録中でなければ、前回落ちる等して残っていた一時保存がないか確認する。
            if activeWalkSessionID == nil, recoveredWalkDraft == nil {
                recoveredWalkDraft = InProgressWalkDraftStore.load()
            }
        }
        .confirmationDialog(
            "前回の記録が中断されています",
            isPresented: Binding(
                get: { recoveredWalkDraft != nil },
                set: { isPresented in if !isPresented { recoveredWalkDraft = nil } }
            ),
            titleVisibility: .visible,
            presenting: recoveredWalkDraft
        ) { draft in
            Button("続きから記録を再開する") { resumeRecordedWalk(draft) }
            Button("ここまでを保存する") { savePartialRecoveredWalk(draft) }
            Button("破棄する", role: .destructive) {
                InProgressWalkDraftStore.clear()
                recoveredWalkDraft = nil
            }
            Button("あとで決める", role: .cancel) {}
        } message: { draft in
            Text("前回の記録（\(draft.coordinates.count)地点）が、アプリの終了により保存されずに残っています。")
        }
        // ルートの追加・削除、および地図上の表示/非表示の切り替えを、それぞれ軽い
        // メタデータ（ID一覧・非表示フラグ一覧）の変化で検知する。座標配列そのもの
        // （件数が多く重い）を比較キーにはしない。
        //
        // - Important: この3つの`onChange`を直接この巨大な修飾子チェーンに繋げると、
        //   「The compiler is unable to type-check this expression in reasonable time」に
        //   なることを確認した。型検査を独立させるため、別View（`CacheSyncObserver`）の
        //   `body`側に切り出し、ここでは`.background`で1つだけ差し込む。
        .background(
            CacheSyncObserver(
                savedRouteIDs: savedRoutes.map(\.id),
                savedRouteHiddenFlags: savedRoutes.map(\.isHiddenOnMap),
                collectedStampIDs: collectedStamps.map(\.id),
                onSavedRoutesChanged: recomputeSavedWalkPaths,
                onCollectedStampsChanged: recomputeCollectedSiteIDs
            )
        )
        .onChange(of: mapSession.selectedOverlay?.id) { _, _ in
            recomputeActiveCheckpoints()
            // 「全ての古地図を表示」のオフなど、歩行記録中に古地図の選択が
            // 意図せず外れてしまうことがあるため、記録中は毎回すぐに立て直す
            // （そうしないと、歩き出した直後に古地図が消えて見えることがあった）。
            showOldMapForWalkingIfNeeded()
        }
        .onChange(of: mapSession.isShowingAllOverlays) { _, _ in
            recomputeActiveCheckpoints()
            showOldMapForWalkingIfNeeded()
        }
        .onChange(of: mapRegionRaw) { _, _ in
            recomputeActiveCheckpoints()
            syncWatchState()
        }
        .onChange(of: locationManager.walkPath.count) { _, _ in
            guard let latest = locationManager.walkPath.last else { return }
            checkForNewStamps(near: latest)
            saveInProgressWalkDraftIfNeeded()
        }
        .onChange(of: locationManager.locationUpdateTick) { _, _ in
            // 既定の「現在地」モードでは、最初に現在地が取れた時に現在地を含む古地図を選ぶ
            // （無ければ、これまでの既定の古地図のまま）。
            if !didAutoSelectCurrentLocationOverlay, mapSession.isCurrentLocationMode,
               let location = locationManager.currentLocation {
                didAutoSelectCurrentLocationOverlay = true
                selectOverlayContaining(location)
            }
            // 記録中でない時（古地図を切り替えて眺めているだけの時など）まで追従すると、
            // チェックポイントに合わせたカメラフィットを現在地追従が直後に上書きしてしまい、
            // マーカーが画面外へ出て「消えた」ように見えてしまう。歩行記録中だけ追従する。
            guard isFollowingCurrentLocation,
                  locationManager.isRecordingWalk || isWatchTrackingActive,
                  let coordinate = locationManager.currentLocation
            else { return }
            mapSession.moveCamera(to: coordinate)
        }
        .onChange(of: photoPostPickerItem) { _, newItem in
            loadAndPostPhoto(newItem)
        }
        .onChange(of: locationManager.isRecordingWalk) { _, isRecording in
            syncWatchState()
            mapSession.isWalking = isRecording || isWatchTrackingActive
            showOldMapForWalkingIfNeeded()
        }
        .onChange(of: isWatchTrackingActive) { _, isActive in
            mapSession.isWalking = locationManager.isRecordingWalk || isActive
            showOldMapForWalkingIfNeeded()
        }
        .onChange(of: locationManager.isWalkPaused) { _, _ in
            syncWatchState()
        }
        .onChange(of: mapSession.selectedOverlay) { _, _ in
            syncWatchState()
        }
        .onChange(of: watchConnectivity.isActivated) { _, isActivated in
            if isActivated {
                syncWatchState()
            }
        }
        .onChange(of: watchConnectivity.lastCommand) { _, command in
            handleWatchCommand(command)
        }
        .sheet(isPresented: isSaveConfirmationPresented) {
            WalkSaveDecisionSheet(
                onSave: confirmPendingWalkRoute,
                onDiscard: discardPendingWalkRoute,
                onResume: resumePendingWalkRoute
            )
            .presentationDetents([.height(300)])
            .presentationDragIndicator(.hidden)
        }
        .sheet(item: $plusPaywallReason) { reason in
            PlusComparisonView(reason: reason)
        }
    }

    private var isSaveConfirmationPresented: Binding<Bool> {
        Binding(
            get: { pendingWalkRoute != nil },
            set: { isPresented in
                // スワイプで閉じた時は、誤って記録を失わないよう「旅に戻る」と同じく記録を続ける。
                // 「保存」「旅に戻る」「破棄」では先に`pendingWalkRoute`を空にしてから閉じるので、ここでは何もしない。
                if !isPresented, pendingWalkRoute != nil { resumePendingWalkRoute() }
            }
        )
    }

    /// Google純正の現在地ボタンより小さい、自前の現在地ボタン。
    /// 押すと現在地へカメラを移動する（現在地の「青い点」自体は`GMSMapView`側のまま）。
    /// 「スタート」など他のアクションボタンと横一線に並ぶよう、`actionButtonsRow`の
    /// トレイリング側に置く。
    private var currentLocationButton: some View {
        Button {
            isFollowingCurrentLocation = true
            if let coordinate = locationManager.currentLocation {
                mapSession.moveCamera(to: coordinate)
            }
        } label: {
            Image(systemName: "location.fill")
                .font(.system(size: 16.8, weight: .semibold)) // 14の20%増し
                .foregroundStyle(.primary)
                .frame(width: 38.4, height: 38.4) // 32の20%増し
                .background(.regularMaterial, in: Circle())
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
        }
        .disabled(locationManager.currentLocation == nil)
        .padding(.trailing, 9) // ほんの少しだけ左に寄せる
    }

    /// 「スタート」などの操作ボタン群を画面幅の中央に、現在地ボタンを右端に配置する。
    /// 以前は同じ`HStack`に両方を並べていたため、右端の現在地ボタンの分だけ
    /// 操作ボタン群の見た目の中心が左へずれて見えていた。現在地ボタンを別レイヤーの
    /// `overlay`にして独立させることで、操作ボタン群を画面の真ん中に置けるようにした。
    private var actionButtonsRow: some View {
        HStack(spacing: 8) {
            if isWatchTrackingActive {
                watchTrackingIndicator
                photoPostButton
            } else {
                if locationManager.isRecordingWalk {
                    photoPostButton
                    pauseResumeButton
                }
                walkRecordButton
            }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .trailing) {
            currentLocationButton
        }
    }

    /// Watch自身のGPSで記録中の時に、iPhone側では操作ボタンの代わりに表示する状態表示。
    /// 一時停止・終了はWatch側でのみ行える。
    private var watchTrackingIndicator: some View {
        Label(
            isWatchTrackingPaused ? "Watchで一時停止中" : "Watchで記録中",
            systemImage: "applewatch"
        )
        .font(.subheadline.bold())
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .foregroundStyle(.white)
        .background(isWatchTrackingPaused ? AnyShapeStyle(Color.orange) : AnyShapeStyle(Color.blue), in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
    }

    private var walkRecordButton: some View {
        Button {
            toggleWalkRecording()
        } label: {
            Label(
                locationManager.isRecordingWalk ? "完了" : "スタート",
                systemImage: locationManager.isRecordingWalk ? "stop.circle.fill" : "play.circle.fill"
            )
            .font(.system(size: 18, weight: .bold)) // subheadline(15)の20%増し
            .padding(.horizontal, 16.8) // 14の20%増し
            .padding(.vertical, 12) // 10の20%増し
            .foregroundStyle(locationManager.isRecordingWalk ? .white : .primary)
            .background(
                locationManager.isRecordingWalk ? AnyShapeStyle(Color.red) : AnyShapeStyle(.regularMaterial),
                in: Capsule()
            )
            .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
        }
        .disabled(locationManager.currentLocation == nil && !locationManager.isRecordingWalk)
    }

    private var pauseResumeButton: some View {
        Button {
            toggleWalkPause()
        } label: {
            Label(
                locationManager.isWalkPaused ? "再開" : "一時停止",
                systemImage: locationManager.isWalkPaused ? "play.circle.fill" : "pause.circle.fill"
            )
            .font(.subheadline.bold())
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .foregroundStyle(.white)
            .background(
                locationManager.isWalkPaused ? AnyShapeStyle(Color.green) : AnyShapeStyle(Color.orange),
                in: Capsule()
            )
            .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
        }
    }

    private var photoPostButton: some View {
        Group {
            // 写真の追加は Komap Plus の機能。無料の間もボタンは出しておき、
            // 押したら比較ページを開く（写真を残したくなった瞬間に案内する）。
            // 連携カメラが設定されていない時は選ぶ余地がないため、メニューを
            // 挟まず直接「iPhoneで撮る」を立ち上げる。設定されている時だけ
            // 「連携カメラを使う」との選択メニューを見せる。
            if !plusStore.isPlus {
                Button {
                    plusPaywallReason = .photo
                } label: {
                    photoPostButtonLabel
                }
            } else if isCameraLinkConfigured {
                Menu {
                    Button {
                        isShowingPhotoPostCamera = true
                    } label: {
                        Label("iPhoneで撮る", systemImage: "camera.on.rectangle.fill")
                    }
                    Button {
                        Task { await postPhotoFromLinkedCamera() }
                    } label: {
                        Label("連携カメラを使う", systemImage: "network")
                    }
                } label: {
                    photoPostButtonLabel
                }
            } else {
                Button {
                    isShowingPhotoPostCamera = true
                } label: {
                    photoPostButtonLabel
                }
            }
        }
        .disabled(isPostingPhoto)
        .photosPicker(isPresented: $isShowingPhotoLibraryPicker, selection: $photoPostPickerItem, matching: .images)
        .fullScreenCover(isPresented: $isShowingPhotoPostCamera, onDismiss: {
            guard shouldShowPhotoLibraryAfterCameraDismiss else { return }
            shouldShowPhotoLibraryAfterCameraDismiss = false
            isShowingPhotoLibraryPicker = true
        }) {
            ZStack(alignment: .bottomLeading) {
                CameraCaptureView(
                    onCapture: { image in
                        isShowingPhotoPostCamera = false
                        postPhoto(image)
                    },
                    onCancel: { isShowingPhotoPostCamera = false }
                )
                .ignoresSafeArea()

                // 「iPhoneで撮る」を選ぶとまずカメラが立ち上がるが、その場で
                // ライブラリの写真を使いたい場合もあるため、標準カメラアプリの
                // ライブラリショートカットと同じ位置（左下）にボタンを重ねて置く。
                // カメラが閉じきってからライブラリを開く（`onDismiss`参照）。
                Button {
                    shouldShowPhotoLibraryAfterCameraDismiss = true
                    isShowingPhotoPostCamera = false
                } label: {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(.black.opacity(0.35), in: Circle())
                }
                .padding(.leading, 20)
                .padding(.bottom, 40)
            }
        }
    }

    /// 「写真投稿」ボタンの見た目（メニュー表示・直接ボタン表示の両方で共通）。
    private var photoPostButtonLabel: some View {
        Group {
            if isPostingPhoto {
                ProgressView()
            } else {
                Label("写真投稿", systemImage: "camera.fill")
            }
        }
        .font(.subheadline.bold())
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .foregroundStyle(.primary)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
    }

    /// 「スタート」で記録を開始し、もう一度押すと記録を終える。
    /// 2点以上歩いていれば、保存するかどうかを確認するダイアログを表示する。
    private func toggleWalkRecording() {
        if locationManager.isRecordingWalk {
            stopWalkRecording(autoSave: false)
        } else {
            startWalkRecording()
        }
    }

    private func startWalkRecording() {
        activeWalkSessionID = UUID()
        activeWalkStartedAt = Date()
        companionWatchPath = []
        stepCounter.start()
        Task { await healthKitStepReader.requestAuthorizationIfNeeded() }
        Task { await healthKitWorkoutSaver.requestAuthorizationIfNeeded() }
        locationManager.isAutoPauseForInactivityEnabled = AppSettings.autoPauseWhenStationary
        locationManager.stationaryAutoPauseInterval = TimeInterval(AppSettings.stationaryAutoPauseMinutes * 60)
        locationManager.startRecordingWalk()
        isFollowingCurrentLocation = true
        if let coordinate = locationManager.currentLocation {
            mapSession.moveCamera(to: coordinate, zoom: walkStartZoom)
        }
        showOldMapForWalkingIfNeeded()
    }

    /// 地図がタップされた時の処理。「全ての古地図を表示」中は、タップした場所を含む
    /// 古地図があれば、その古地図単体の表示に切り替える（複数の古地図が重なって
    /// 見にくい状態から、見たいものをすぐ選び直せるようにするため）。該当する古地図が
    /// 無ければ何もしない（ポイントの追加は、追加した古地図の編集画面でだけ行う）。
    private func handleMapTap(at coordinate: CLLocationCoordinate2D) {
        if mapSession.isShowingAllOverlays,
           let overlay = OldMapCatalog.visibleIncludingCustom.first(where: { $0.contains(coordinate) }) {
            mapSession.isShowingAllOverlays = false
            mapSession.selectedOverlay = overlay
            mapSession.moveCamera(to: overlay.center)
            return
        }
    }

    /// 歩いて記録中（iPhone本体・Apple Watchどちらでも）は、古地図の上を
    /// 歩いているように見えるよう、古地図が表示されていなければ表示し、
    /// 不透明度もある程度濃くする。ユーザーが既にそれ以上濃くしていれば触らない。
    private func showOldMapForWalkingIfNeeded() {
        guard locationManager.isRecordingWalk || isWatchTrackingActive else { return }
        mapSession.restoreOldMapForWalking()
    }

    /// 記録を終える。`autoSave`が`true`の時（Apple Watchからの「終了」など、
    /// 保存確認ダイアログを見せられない場面）は確認を挟まずそのまま保存する。
    private func stopWalkRecording(autoSave: Bool) {
        let iPhonePath = locationManager.stopRecordingWalk()
        // Watchが伴走していて、iPhone自身より多くの点を捉えられていれば
        // （＝より完全な軌跡を記録できていれば）、そちらを正式な記録として使う。
        let path = companionWatchPath.count > iPhonePath.count ? companionWatchPath : iPhonePath
        // Watchが伴走していた場合、Watch自身の`HKWorkoutSession`で既に
        // ヘルスケアへワークアウトが保存されているため、iPhone側では二重に保存しない。
        let hadWatchCompanion = !companionWatchPath.isEmpty
        companionWatchPath = []
        guard path.count >= 2, let sessionID = activeWalkSessionID, let startedAt = activeWalkStartedAt else {
            activeWalkSessionID = nil
            activeWalkStartedAt = nil
            InProgressWalkDraftStore.clear()
            return
        }
        let endedAt = Date()
        Task {
            // Apple Watchと連携していた場合、Apple Healthの歩数（Watch・iPhone双方の
            // センサー値がまとめて記録される）の方がiPhone単体の`CMPedometer`より
            // 実態に近いため、取得できればそちらを優先する。
            let pedometerStepCount = await stepCounter.finish()
            let healthStepCount = await healthKitStepReader.stepCount(from: startedAt, to: endedAt)
            let stepCount = healthStepCount ?? pedometerStepCount
            let pending = PendingWalkRoute(
                id: sessionID,
                coordinates: path,
                startedAt: startedAt,
                endedAt: endedAt,
                stepCount: stepCount,
                overlayMapID: mapSession.selectedOverlay?.id,
                overlayOpacity: mapSession.overlayOpacity,
                hadWatchCompanion: hadWatchCompanion
            )
            if autoSave {
                save(pending)
                activeWalkSessionID = nil
                activeWalkStartedAt = nil
                InProgressWalkDraftStore.clear()
            } else {
                pendingWalkRoute = pending
            }
        }
    }

    /// 記録中、GPSが更新されるたびに一時保存を書き出す（クラッシュ・強制終了対策）。
    /// 保存・破棄いずれかで記録が正式に終わったら`InProgressWalkDraftStore.clear()`で消す。
    private func saveInProgressWalkDraftIfNeeded() {
        guard let sessionID = activeWalkSessionID, let startedAt = activeWalkStartedAt else { return }
        InProgressWalkDraftStore.save(
            sessionID: sessionID,
            startedAt: startedAt,
            overlayMapID: mapSession.selectedOverlay?.id,
            overlayOpacity: mapSession.overlayOpacity,
            coordinates: locationManager.walkPath
        )
    }

    /// 一時保存されていた前回の記録に、続けてGPS記録を再開する。
    private func resumeRecordedWalk(_ draft: InProgressWalkDraftStore.Draft) {
        activeWalkSessionID = draft.sessionID
        activeWalkStartedAt = draft.startedAt
        companionWatchPath = []
        stepCounter.start()
        Task { await healthKitStepReader.requestAuthorizationIfNeeded() }
        Task { await healthKitWorkoutSaver.requestAuthorizationIfNeeded() }
        if let overlayMapID = draft.overlayMapID, let overlay = OldMapCatalog.resolve(id: overlayMapID) {
            mapSession.selectedOverlay = overlay
        }
        mapSession.overlayOpacity = draft.overlayOpacity
        locationManager.isAutoPauseForInactivityEnabled = AppSettings.autoPauseWhenStationary
        locationManager.stationaryAutoPauseInterval = TimeInterval(AppSettings.stationaryAutoPauseMinutes * 60)
        locationManager.resumeRecordingWalk(from: draft.coordinates, startedAt: draft.startedAt)
        isFollowingCurrentLocation = true
        showOldMapForWalkingIfNeeded()
        recoveredWalkDraft = nil
    }

    /// 一時保存されていた前回の記録を、そこまでの内容で保存するかどうかの
    /// 確認ダイアログ（既存の`WalkSaveDecisionSheet`）へそのまま渡す。
    private func savePartialRecoveredWalk(_ draft: InProgressWalkDraftStore.Draft) {
        recoveredWalkDraft = nil
        guard draft.coordinates.count >= 2 else {
            InProgressWalkDraftStore.clear()
            return
        }
        pendingWalkRoute = PendingWalkRoute(
            id: draft.sessionID,
            coordinates: draft.coordinates,
            startedAt: draft.startedAt,
            endedAt: Date(),
            stepCount: nil,
            overlayMapID: draft.overlayMapID,
            overlayOpacity: draft.overlayOpacity
        )
        InProgressWalkDraftStore.clear()
    }

    /// 記録中の一時停止・再開を切り替える。
    private func toggleWalkPause() {
        if locationManager.isWalkPaused {
            locationManager.resumeRecordingWalk()
        } else {
            locationManager.pauseRecordingWalk()
        }
    }

    /// Apple Watch側から届いたコマンドを、対応するアクションへ反映する。
    private func handleWatchCommand(_ command: WatchConnectivityManager.Command?) {
        guard let command else { return }
        switch command {
        case .start:
            if !locationManager.isRecordingWalk {
                toggleWalkRecording()
            }
        case .pause:
            if locationManager.isRecordingWalk && !locationManager.isWalkPaused {
                toggleWalkPause()
            }
        case .resume:
            if locationManager.isRecordingWalk && locationManager.isWalkPaused {
                toggleWalkPause()
            }
        case .stop:
            if locationManager.isRecordingWalk {
                // 保存するかどうかの確認はWatch側のシートで既に済んでいるため、そのまま保存する。
                stopWalkRecording(autoSave: true)
            }
        case .discard:
            if locationManager.isRecordingWalk {
                discardActiveWalkRecording()
            }
        case .selectMap(let id):
            guard let overlay = OldMapCatalog.overlay(withID: id) else { return }
            mapSession.selectedOverlay = overlay
            mapSession.moveCamera(to: overlay.center)
        case .watchTrackingStarted(let sessionID):
            isWatchTrackingActive = true
            isWatchTrackingPaused = false
            activeWatchSessionID = UUID(uuidString: sessionID)
            watchTrackedPath = []
        case .watchTrackingPaused:
            isWatchTrackingPaused = true
        case .watchTrackingResumed:
            isWatchTrackingPaused = false
        case .watchTrackingFinished(let route):
            isWatchTrackingActive = false
            isWatchTrackingPaused = false
            activeWatchSessionID = nil
            watchTrackedPath = []
            saveWatchTrackedRoute(route)
        case .watchTrackingDiscarded:
            isWatchTrackingActive = false
            isWatchTrackingPaused = false
            activeWatchSessionID = nil
            watchTrackedPath = []
        case .watchLocationUpdate(let coordinates):
            // Watch単体のGPSで記録中は、iPhone側の地図にもリアルタイムで軌跡を表示し、
            // iPhone側の位置情報だけでは気づけない御朱印チェックポイントの判定も行う。
            // Watchは数秒ごとにまとめて送ってくる。
            guard isWatchTrackingActive else { return }
            watchTrackedPath.append(contentsOf: coordinates)
            coordinates.forEach { checkForNewStamps(near: $0) }
        case .watchTrackingSnapshot(let sessionID, let coordinates):
            // iPhoneがロック中・バックグラウンドなどで`watchLocationUpdate`を取りこぼしていた間も、
            // ここで累積軌跡に追いつく。別セッションの古いスナップショットは無視し、
            // 既に持っている軌跡より短い（＝古い）ものでは上書きしない。
            guard let incomingSessionID = UUID(uuidString: sessionID) else { return }
            if let activeWatchSessionID, activeWatchSessionID != incomingSessionID { return }
            isWatchTrackingActive = true
            activeWatchSessionID = incomingSessionID
            if coordinates.count > watchTrackedPath.count {
                watchTrackedPath = coordinates
            }
        case .companionLocationUpdate(let sessionID, let coordinates):
            // iPhoneで記録中、Watchが伴走して（数秒ごとにまとめて）送ってきた現在地。
            // 別セッション（既に終わった記録など）からの取りこぼれは無視する。
            guard let activeWalkSessionID, sessionID == activeWalkSessionID.uuidString else { return }
            companionWatchPath.append(contentsOf: coordinates)
            coordinates.forEach { checkForNewStamps(near: $0) }
        case .companionTrackingSnapshot(let sessionID, let coordinates):
            // iPhoneがロック中などで`companionLocationUpdate`を取りこぼしていた間も、
            // ここで追いつく（`watchTrackingSnapshot`の伴走版）。
            guard let activeWalkSessionID, sessionID == activeWalkSessionID.uuidString else { return }
            if coordinates.count > companionWatchPath.count {
                companionWatchPath = coordinates
            }
        }
    }

    /// Watch単体のGPSで記録し終えた軌跡を、確認ダイアログを挟まずそのまま保存する
    /// （保存確認はWatch側で既に済んでいるため）。`WalkRoute`のIDはWatchのセッションIDと
    /// 揃え、記録中にiPhoneへ転送された御朱印・写真投稿がこの記録に正しく紐付くようにする。
    private func saveWatchTrackedRoute(_ route: WatchTrackedRoute) {
        guard route.coordinates.count >= 2 else { return }
        Task {
            // Watch自身の`CMPedometer`歩数（`route.stepCount`）より、Apple Healthの
            // 歩数の方がWatchのワークアウトセッション分も含めて正確なため、
            // 取得できればそちらを優先する。
            let healthStepCount = await healthKitStepReader.stepCount(from: route.startedAt, to: route.endedAt)
            let walkRoute = WalkRoute(
                id: UUID(uuidString: route.sessionID) ?? UUID(),
                coordinates: route.coordinates,
                startedAt: route.startedAt,
                endedAt: route.endedAt,
                stepCount: healthStepCount ?? route.stepCount,
                overlayMapID: mapSession.selectedOverlay?.id,
                overlayOpacity: mapSession.overlayOpacity
            )
            walkRoute.ownerUserID = authService.userID
            modelContext.insert(walkRoute)
            try? modelContext.save()

            if let userID = authService.userID {
                try? await syncService.upload(walkRoute, userID: userID)
            }
            TravelJournalAutoUpdater.shared.scheduleRefresh(
                context: modelContext,
                userID: authService.userID,
                isPlus: plusStore.isPlus,
                including: walkRoute.id
            )
        }
    }

    /// 現在の記録状態・選択中の古地図をWatchへ送る。iPhoneで記録中のセッションIDも
    /// 一緒に送ることで、Watchが接続していればそちらのGPSでも伴走してもらえるようにする
    /// （`companionWatchPath`参照）。
    private func syncWatchState() {
        watchConnectivity.updateState(
            isRecording: locationManager.isRecordingWalk,
            isPaused: locationManager.isWalkPaused,
            availableMaps: OldMapCatalog.visibleIncludingCustom,
            selectedMapID: mapSession.selectedOverlay?.id,
            activeSessionID: locationManager.isRecordingWalk ? activeWalkSessionID : nil
        )
    }

    /// 記録中に選んだ写真を読み込み、`postPhoto`で投稿する。
    private func loadAndPostPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        photoPostPickerItem = nil
        isPostingPhoto = true
        Task {
            defer { isPostingPhoto = false }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let uiImage = UIImage(data: data)
            else { return }
            postPhoto(uiImage)
        }
    }

    /// 連携カメラのURLに写真を撮ってもらい、そのまま投稿する。
    private func postPhotoFromLinkedCamera() async {
        isPostingPhoto = true
        defer { isPostingPhoto = false }
        do {
            let image = try await CameraLinkService().fetchLatestPhoto()
            postPhoto(image)
        } catch {
            withAnimation {
                photoSyncErrorMessage = error.localizedDescription
            }
        }
    }

    /// 撮影・選択した写真を保存し、ポイントを付与した`WalkPhotoPost`を作成する。
    /// 「設定」で選んだ加工を適用し、連携プリンターが設定されていればそちらへも転送する。
    /// Apple Watch側にもトーストで知らせる。
    ///
    /// - Important: 画像加工（CoreImageのGPUレンダリング）・リサイズ・JPEG圧縮・
    ///   ディスク書き込みは重く、以前はここで同期的にメインスレッド上で行っていた。
    ///   歩行中の連続したGPS処理と重なるとメインスレッドが長時間ブロックされ、
    ///   OSにアプリごと強制終了される（＝クラッシュしたように見える）ことがあった
    ///   ため、`Task.detached`でバックグラウンドへ逃がし、メインスレッドでは
    ///   SwiftDataへの保存とUI更新だけを行うようにしている。
    private func postPhoto(_ rawImage: UIImage) {
        guard let coordinate = locationManager.currentLocation ?? locationManager.walkPath.last ?? watchTrackedPath.last
        else { return }

        photoSyncErrorMessage = nil
        let filterStyle = AppSettings.photoFilterStyle
        let sessionID = currentSessionID

        Task.detached(priority: .userInitiated) {
            let uiImage = filterStyle.apply(to: rawImage)
            guard let filename = StampPhotoStore.save(uiImage) else { return }
            await self.finishPostingPhoto(uiImage: uiImage, filename: filename, coordinate: coordinate, sessionID: sessionID)
        }
    }

    /// `postPhoto`のバックグラウンド画像処理が終わった後、メインスレッドで行う
    /// 残りの処理（SwiftDataへの保存・クラウドアップロード・トースト表示）。
    @MainActor
    private func finishPostingPhoto(uiImage: UIImage, filename: String, coordinate: CLLocationCoordinate2D, sessionID: UUID?) {
        Task { await PrinterLinkService().printPhotoPostIfEnabled(uiImage) }
        let post = WalkPhotoPost(
            photoFileName: filename,
            coordinate: coordinate,
            walkRouteID: sessionID
        )
        post.ownerUserID = authService.userID
        modelContext.insert(post)
        watchConnectivity.notifyPhotoPosted(points: post.points)
        // 写真を開かなくても、この場所の名前・説明をAIで調べて保存しておく。
        PointStoryAutoGenerator.shared.photoPostChanged(
            post, regenerate: false, context: modelContext, userID: authService.userID, isPlus: plusStore.isPlus
        )

        if let userID = authService.userID {
            Task {
                do {
                    try await syncService.uploadPhotoPostImage(post, userID: userID)
                    try? modelContext.save()
                } catch {
                    // 端末には保存済みだが、Webでも見られるようにするアップロードには失敗した。
                    withAnimation {
                        photoSyncErrorMessage = "写真のクラウド保存に失敗しました: \(error.localizedDescription)"
                    }
                }
            }
        }

        Task {
            withAnimation {
                pointsToastMessage = "+\(post.points)pt 獲得！"
            }
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation {
                pointsToastMessage = nil
            }
            if photoSyncErrorMessage != nil {
                try? await Task.sleep(for: .seconds(4))
                withAnimation {
                    photoSyncErrorMessage = nil
                }
            }
        }
    }

    /// 確認ダイアログで「保存する」が選ばれた時、蓄積しておいた内容で`WalkRoute`を作成する。
    private func confirmPendingWalkRoute() {
        guard let pending = pendingWalkRoute else { return }
        save(pending)
        pendingWalkRoute = nil
        activeWalkSessionID = nil
        activeWalkStartedAt = nil
        InProgressWalkDraftStore.clear()
        showPlusAfterFirstTripIfNeeded()
    }

    /// 確認シートで「旅に戻る」が選ばれた時、保存も破棄もせず、同じ旅の記録を続きから再開する。
    private func resumePendingWalkRoute() {
        guard let pending = pendingWalkRoute else { return }
        pendingWalkRoute = nil
        activeWalkSessionID = pending.id
        activeWalkStartedAt = pending.startedAt
        stepCounter.start()
        locationManager.isAutoPauseForInactivityEnabled = AppSettings.autoPauseWhenStationary
        locationManager.stationaryAutoPauseInterval = TimeInterval(AppSettings.stationaryAutoPauseMinutes * 60)
        locationManager.resumeRecordingWalk(from: pending.coordinates, startedAt: pending.startedAt)
        isFollowingCurrentLocation = true
        showOldMapForWalkingIfNeeded()
    }

    /// 初めて旅を保存した時に一度だけ、Komap Plus の比較ページを見せる
    /// （保存確認のシートが閉じ終わってから開く）。
    private func showPlusAfterFirstTripIfNeeded() {
        let key = "plus.hasShownAfterFirstTrip"
        guard !plusStore.isPlus, !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            plusPaywallReason = .firstTrip
        }
    }

    /// 「保存しない」が選ばれた、またはダイアログが閉じられた時、記録を破棄する。
    /// 記録中に獲得した御朱印は「わたしの時間旅行」への記録とは切り離して、
    /// 御朱印帳の獲得実績としてはそのまま残す。
    private func discardPendingWalkRoute() {
        pendingWalkRoute = nil
        activeWalkSessionID = nil
        activeWalkStartedAt = nil
        InProgressWalkDraftStore.clear()
    }

    /// Watchの保存確認シートで「破棄」が選ばれた時、記録中のGPS計測を止めて何も保存しない。
    private func discardActiveWalkRecording() {
        _ = locationManager.stopRecordingWalk()
        companionWatchPath = []
        activeWalkSessionID = nil
        activeWalkStartedAt = nil
        InProgressWalkDraftStore.clear()
    }

    private func save(_ pending: PendingWalkRoute) {
        let route = WalkRoute(
            id: pending.id,
            coordinates: pending.coordinates,
            startedAt: pending.startedAt,
            endedAt: pending.endedAt,
            stepCount: pending.stepCount,
            overlayMapID: pending.overlayMapID,
            overlayOpacity: pending.overlayOpacity
        )
        route.ownerUserID = authService.userID
        modelContext.insert(route)
        try? modelContext.save()

        if let userID = authService.userID {
            Task { try? await syncService.upload(route, userID: userID) }
        }
        // 「旅日記を作成する」を押さなくても、旅日記を作ってWebの旅のページにも出す。
        TravelJournalAutoUpdater.shared.scheduleRefresh(
            context: modelContext,
            userID: authService.userID,
            isPlus: plusStore.isPlus,
            including: route.id
        )

        if !pending.hadWatchCompanion {
            Task {
                await healthKitWorkoutSaver.saveWalk(
                    coordinates: pending.coordinates,
                    startedAt: pending.startedAt,
                    endedAt: pending.endedAt
                )
            }
        }
    }

    /// 過去に保存した旅の軌跡のいずれかが、このチェックポイントの近くを通っていれば、
    /// その`WalkRoute`のIDを返す（チェックイン忘れの手動救済用）。複数該当する場合は
    /// 開始日時が新しい方を優先する（`savedRoutes`は降順ソート済みのため先頭を採用）。
    private func nearbyPastRouteID(for site: HistoricSite) -> UUID? {
        let siteLocation = CLLocation(latitude: site.coordinate.latitude, longitude: site.coordinate.longitude)
        return savedRoutes.first { route in
            route.coordinates.contains { coordinate in
                CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
                    .distance(from: siteLocation) <= stampCollectionRadiusMeters
            }
        }?.id
    }

    /// 現在地が、このチェックポイントから徒歩チェックイン圏内にあるかどうか。
    private func isCurrentlyNearby(_ site: HistoricSite) -> Bool {
        guard let coordinate = locationManager.currentLocation else { return false }
        let current = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let siteLocation = CLLocation(latitude: site.coordinate.latitude, longitude: site.coordinate.longitude)
        return current.distance(from: siteLocation) <= stampCollectionRadiusMeters
    }

    /// チェックポイント情報シートの「チェックインする」から呼ばれる、手動での御朱印獲得。
    /// 過去の旅の軌跡や、今の現在地が近くを通っていたのにチェックインし忘れていた場合の
    /// 救済用。ロジックは`checkForNewStamps`の自動チェックインとほぼ同じだが、
    /// `walkRouteID`は呼び出し元（過去の旅／今の記録セッション）から明示的に受け取る。
    private func manuallyCheckIn(_ site: HistoricSite, walkRouteID: UUID?) {
        guard !cachedCollectedSiteIDs.contains(site.id) else { return }

        let stamp = CollectedStamp(siteID: site.id, walkRouteID: walkRouteID)
        stamp.ownerUserID = authService.userID
        modelContext.insert(stamp)
        cachedCollectedSiteIDs.insert(site.id)
        newlyCollectedSite = site
        newlyCollectedStamp = stamp
        watchConnectivity.notifyStampCollected(siteName: site.name, siteSummary: site.summary)

        if let userID = authService.userID {
            Task { try? await syncService.upload(stamp, userID: userID) }
        }
        // ポイントを開かなくても、この場所の説明をAIで作って保存しておく。
        PointStoryAutoGenerator.shared.stampChanged(
            stamp, photoChanged: false, context: modelContext, userID: authService.userID, isPlus: plusStore.isPlus
        )
    }

    /// 記録中の現在地が、未獲得のチェックポイントに接近していれば御朱印を獲得する。
    private func checkForNewStamps(near coordinate: CLLocationCoordinate2D) {
        let current = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let alreadyCollected = cachedCollectedSiteIDs

        for site in cachedActiveCheckpoints where !alreadyCollected.contains(site.id) {
            let siteLocation = CLLocation(latitude: site.coordinate.latitude, longitude: site.coordinate.longitude)
            guard current.distance(from: siteLocation) <= stampCollectionRadiusMeters else { continue }

            let stamp = CollectedStamp(siteID: site.id, walkRouteID: currentSessionID)
            stamp.ownerUserID = authService.userID
            modelContext.insert(stamp)
            // `.onChange(of: collectedStamps.map(\.id))`によるキャッシュ更新は次回の
            // body再評価まで反映されない。GPS更新が短い間隔で連続すると、その反映より
            // 前に同じチェックポイントへ再度到達判定してしまう恐れがあるため、ここでも
            // 即座にキャッシュへ反映しておく。
            cachedCollectedSiteIDs.insert(site.id)
            newlyCollectedSite = site
            newlyCollectedStamp = stamp
            watchConnectivity.notifyStampCollected(siteName: site.name, siteSummary: site.summary)

            if let userID = authService.userID {
                Task { try? await syncService.upload(stamp, userID: userID) }
            }
            // ポイントを開かなくても、この場所の説明をAIで作って保存しておく。
            PointStoryAutoGenerator.shared.stampChanged(
                stamp, photoChanged: false, context: modelContext, userID: authService.userID, isPlus: plusStore.isPlus
            )
            // 1回の更新で複数箇所に同時到達することは想定しないため、1件見つけたら終える。
            break
        }
    }
}

/// `MapScreen`の保存済みルート・獲得済み御朱印キャッシュを、軽いメタデータ配列の変化で
/// 再計算させるための、見た目を持たない小さな監視用View。
///
/// - Important: `MapScreen.body`は既にとても長い修飾子チェーンのため、この3つの
///   `onChange`をそこへ直接追加すると、Swiftの型検査が
///   「unable to type-check this expression in reasonable time」で止まってしまう。
///   別Viewの`body`として型検査を独立させることで回避している。
private struct CacheSyncObserver: View {
    let savedRouteIDs: [UUID]
    let savedRouteHiddenFlags: [Bool]
    let collectedStampIDs: [UUID]
    let onSavedRoutesChanged: () -> Void
    let onCollectedStampsChanged: () -> Void

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .onChange(of: savedRouteIDs) { _, _ in onSavedRoutesChanged() }
            .onChange(of: savedRouteHiddenFlags) { _, _ in onSavedRoutesChanged() }
            .onChange(of: collectedStampIDs) { _, _ in onCollectedStampsChanged() }
    }
}

/// 「動きがない時の自動一時停止」「最長記録時間の超過」の通知用アラートを、
/// `CacheSyncObserver`と同じ理由で独立したViewに切り出したもの。
private struct RecordingSafetyAlertsObserver: View {
    @ObservedObject var locationManager: LocationManager
    @Binding var isShowingAutoPauseAlert: Bool
    @Binding var isShowingMaxDurationAlert: Bool
    let onResumeRecording: () -> Void
    let onSaveAndStop: () -> Void
    let onMaxDurationExceeded: () -> Void

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .onChange(of: locationManager.didAutoPauseForInactivity) { _, didAutoPause in
                if didAutoPause { isShowingAutoPauseAlert = true }
            }
            .onChange(of: locationManager.didExceedMaximumDuration) { _, didExceed in
                if didExceed {
                    onMaxDurationExceeded()
                    isShowingMaxDurationAlert = true
                }
            }
            .alert("しばらく動きがありません", isPresented: $isShowingAutoPauseAlert) {
                Button("記録を続ける", action: onResumeRecording)
                Button("ここまでを保存して終了する", action: onSaveAndStop)
            } message: {
                Text("20分以上動きがなかったため、記録を自動的に一時停止しました。まだ歩いていれば、動き出すと自動で再開します。")
            }
            .alert("記録を自動的に終了しました", isPresented: $isShowingMaxDurationAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("8時間以上記録が続いていたため、自動的に保存して終了しました。")
            }
    }
}

/// 「記録終了」を押した直後、保存確認ダイアログの結果待ちで保持しておく内容。
/// ここではまだ`WalkRoute`（SwiftDataモデル）にはせず、確認が取れてから
/// `modelContext.insert`する。
private struct PendingWalkRoute {
    let id: UUID
    let coordinates: [CLLocationCoordinate2D]
    let startedAt: Date
    let endedAt: Date
    let stepCount: Int?
    let overlayMapID: String?
    let overlayOpacity: Double
    /// Watchが伴走していたか。伴走時はWatch自身が既にヘルスケアへワークアウトを
    /// 保存しているため、`save(_:)`はこれが`false`の時だけiPhone側からも保存する。
    var hadWatchCompanion: Bool = false
}

/// 「完了」を押した直後に出す保存確認シート。
/// 誤って破棄しないよう、「保存」を大きく目立たせ、「破棄」はその下に小さく置く。
private struct WalkSaveDecisionSheet: View {
    let onSave: () -> Void
    let onDiscard: () -> Void
    /// 保存も破棄もせず、歩いている旅（記録）に戻る。
    let onResume: () -> Void

    @Environment(\.dismiss) private var dismiss
    /// 「破棄」を押した直後、誤操作を防ぐための小さな確認待ち状態。
    @State private var isConfirmingDiscard = false

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text("この時間旅を保存しますか？")
                    .font(.headline)
                Text("使った古地図・歩いたルート・通ったチェックポイントや御朱印を「My Trips」に記録します。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 24)

            Button {
                onSave()
                dismiss()
            } label: {
                Text("保存")
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            if isConfirmingDiscard {
                VStack(spacing: 6) {
                    Text("本当に破棄しますか？")
                        .font(.system(size: 12)) // .caption2相当
                        .foregroundStyle(.secondary)
                    HStack(spacing: 16) {
                        Button("キャンセル") { isConfirmingDiscard = false }
                            .font(.system(size: 14.4)) // .caption(12pt)の20%増し
                        Button("破棄する", role: .destructive) {
                            onDiscard()
                            dismiss()
                        }
                        .font(.system(size: 14.4, weight: .bold)) // .caption.bold()の20%増し
                        .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                HStack(spacing: 28) {
                    Button {
                        onResume()
                        dismiss()
                    } label: {
                        Text("キャンセル（旅に戻る）")
                            .font(.system(size: 15.6)) // .footnote(13pt)の20%増し
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)

                    Button(role: .destructive) {
                        isConfirmingDiscard = true
                    } label: {
                        Text("破棄")
                            .font(.system(size: 15.6)) // .footnote(13pt)の20%増し
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .animation(.easeInOut(duration: 0.15), value: isConfirmingDiscard)
    }
}

#Preview {
    MapScreen()
        .environmentObject(AuthService())
        .environmentObject(MapSessionState())
        .environmentObject(PlusStore())
        .modelContainer(for: [SavedPlace.self, WalkRoute.self, CollectedStamp.self, WalkPhotoPost.self], inMemory: true)
}

/// 地図の長押しで、チェックポイントを追加するか確認している地点。
struct CheckpointAddRequest: Identifiable {
    let id = UUID()
    let overlay: HistoricalOverlayMap
    let coordinate: CLLocationCoordinate2D
}

/// 地図の長押しで出す「チェックポイントを追加しますか？」の確認（名前・説明を入力する）。
/// `MapScreen`の長い修飾子の列に直接`.alert`を足すと型検査が終わらなくなるため、別の修飾子に分けている。
private struct CheckpointAddPrompt: ViewModifier {
    @Binding var request: CheckpointAddRequest?
    var onAdd: (CheckpointAddRequest, _ name: String, _ summary: String) -> Void
    @State private var name = ""
    @State private var summary = ""

    func body(content: Content) -> some View {
        content
            .alert(
                "チェックポイントを追加しますか？",
                isPresented: Binding(get: { request != nil }, set: { if !$0 { request = nil } }),
                presenting: request
            ) { request in
                TextField("名前", text: $name)
                TextField("説明（任意）", text: $summary)
                Button("追加") { onAdd(request, name, summary) }
                Button("キャンセル", role: .cancel) {}
            } message: { request in
                Text(String(
                    format: "「%@」の、長押しした地点（緯度%.5f・経度%.5f）に追加します。",
                    request.overlay.shortTitle, request.coordinate.latitude, request.coordinate.longitude
                ))
            }
            .onChange(of: request?.id) { _, _ in
                name = ""
                summary = ""
            }
    }
}
