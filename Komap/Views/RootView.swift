import SwiftUI

struct RootView: View {
    @StateObject private var authService = AuthService()
    @StateObject private var mapSession = MapSessionState()
    @StateObject private var plusStore = PlusStore()
    private let syncService = SyncService()
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if SecretsConfig.isGoogleMapsAPIKeyConfigured {
                MainTabView()
            } else {
                GoogleMapsSetupNoticeView()
            }
        }
        .environmentObject(authService)
        .environmentObject(mapSession)
        .environmentObject(plusStore)
        .onAppear { plusStore.start() }
        // 起動直後は Plus の購入状況がまだ読めていないことがあるので、分かった時にも旅日記を確かめる。
        .onChange(of: plusStore.isPlus) { _, isPlus in
            if isPlus { refreshTravelJournals() }
        }
        // 管理者が追加・非表示にしたチェックポイントを、起動時とアプリに戻った時に読み直す。
        .onChange(of: scenePhase, initial: true) { _, phase in
            // アイコンのバッジ（未完了の記録・未開封の新しい古地図）を、起動時と背景に移る時に最新にする。
            AppBadgeService.refresh()
            guard phase == .active else { return }
            Task { await AdminCheckpointCloud.refresh() }
            refreshTravelJournals()
        }
        // サインインするたび、自分の検証済みメールアドレス宛に届いている友達招待が
        // あれば受け取れる状態にする（`friendRequests`の`toUID`を自分のuidで確定させる）。
        .task(id: authService.userID) {
            // Web版でも Plus の特典（Kindle本の全文）を使えるよう、サインインしたアカウントに購入を記録する。
            await plusStore.setSignedInUser(authService.userID, email: authService.email)
            // 以前は管理者の端末にだけ保存していたチェックポイントの追加・非表示を、全員に配るクラウドへ移す。
            if authService.isAdmin {
                AdminCheckpointCloud.migrateLocalOverrides()
            }
            // 同梱の古地図に置き換えた個人の古地図・チェックポイントのIDを、端末の記録で付け替える。
            await migrateReplacedCatalogIDs()
            // 端末の記録をクラウドと合わせる（別の端末・Webでの追加・変更・削除を取り込み、まだ上がっていないものは上げる）。
            if let userID = authService.userID {
                await CloudSync.sync(userID: userID, context: modelContext, syncService: syncService, force: true)
                // クラウドから取り込んだ記録に古いIDが残っていれば、それも付け替える。
                await migrateReplacedCatalogIDs()
            }
            refreshTravelJournals()
            guard let userID = authService.userID, let email = authService.email else { return }
            await syncService.claimFriendRequestsAddressedToMe(userID: userID, email: email)
        }
    }

    private func migrateReplacedCatalogIDs() async {
        await CatalogMigration.migrateReplacedIDs(context: modelContext, userID: authService.userID, syncService: syncService)
        // 選んでいた古地図が置き換えられていれば、置き換え先の古地図にする。
        if let selected = mapSession.selectedOverlay, let mergedID = OldMapCatalog.mergedIntoID[selected.id] {
            mapSession.selectedOverlay = OldMapCatalog.overlay(withID: mergedID)
        }
    }

    /// 旅日記が無い最近の旅・内容（Webで変えた名前も含む）が変わった旅の旅日記を、自動で作り直してWebにも反映する。
    private func refreshTravelJournals() {
        TravelJournalAutoUpdater.shared.scheduleRefresh(
            context: modelContext,
            userID: authService.userID,
            isPlus: plusStore.isPlus
        )
    }
}

/// Google Maps APIキーが未設定の場合に表示する案内画面。
/// キーが無いと `GMSMapView` はエラーになるため、地図タブそのものを出さずに案内する。
private struct GoogleMapsSetupNoticeView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "map.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.secondary)
                Text("Google Maps APIキーが未設定です")
                    .font(.title2.bold())
                Text("""
                このアプリを動かすには、Google Maps SDK for iOSのAPIキーが必要です。
                リポジトリ内の Config/Secrets.xcconfig を開き、
                GOOGLE_MAPS_API_KEY にご自身のAPIキーを設定してから、
                再ビルドしてください。
                """)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal)

                Link(destination: URL(string: "https://developers.google.com/maps/documentation/ios-sdk/get-api-key")!) {
                    Text("APIキーの取得方法を見る")
                }
                .padding(.top, 4)
            }
            .padding()
            .navigationTitle("セットアップが必要です")
        }
    }
}

/// 画面下部のタブバーを使わず、`mapSession.selectedTab`に応じて
/// マップ・My Trips・設定を切り替える。マップは全画面表示にし、左上に浮かせた
/// 「古地図選択」、右上に浮かせた「セットアップ」「マイ時空旅」のボタンから他画面へ移動する。
private struct MainTabView: View {
    @EnvironmentObject private var mapSession: MapSessionState

    var body: some View {
        ZStack {
            // マップタブは`switch`で条件分岐させず、常にマウントしたまま表示・非表示だけを
            // 切り替える。以前は他タブへ移動するたびに`MapScreen`（＝`GMSMapView`本体・
            // GPSのLocationManager・チェックポイントのマーカー・古地図オーバーレイの画像）が
            // 丸ごと作り直されており、マップタブに戻るたびに毎回同じ初期化コストを
            // 払っていたため「地図の表示が遅い」原因になっていた。
            ZStack(alignment: .topLeading) {
                MapScreen()
                MapTopLeftControls()
            }
            .overlay(alignment: .top) {
                MapTopCenterOverlayLabel()
            }
            .overlay(alignment: .topTrailing) {
                MapTopRightControls()
            }
            .opacity(mapSession.selectedTab == .map ? 1 : 0)
            .allowsHitTesting(mapSession.selectedTab == .map)

            if mapSession.selectedTab == .myTimeTrip {
                MyTimeTripView()
            } else if mapSession.selectedTab == .settings {
                SettingsView()
            }
        }
    }
}

/// マップ画面の左上に浮かせる「古地図選択」ボタン（押すとすぐ古地図選択シートを開く）。
/// 「マイ時空旅」のボタンは右上のセットアップ（ハンバーガー）の真下に移した。
private struct MapTopLeftControls: View {
    @EnvironmentObject private var mapSession: MapSessionState
    @ObservedObject private var badge = AppBadgeModel.shared
    @State private var isPresentingOldMapPicker = false

    var body: some View {
        VStack(spacing: 10) {
            Button {
                // 歩行記録中も、これまで通り選び直しシートを開く（`OverlayControlPanel`と
                // 同じ理由で、歩行中だけシートを開かない特別扱いをやめた）。
                isPresentingOldMapPicker = true
            } label: {
                Image(systemName: "map")
                    .roundControlButtonStyle()
                    .overlay(alignment: .topTrailing) {
                        // 新しい古地図が未開封の間だけ付ける。開くか「すべて確認済みにする」と消える。
                        if !badge.newOverlays.isEmpty {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 12, height: 12)
                                .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                                .offset(x: 2, y: -2)
                        }
                    }
            }
            .accessibilityLabel(badge.newOverlays.isEmpty ? "古地図選択" : "古地図選択（新しい古地図あり）")
        }
        .padding(.top, 8)
        .padding(.leading, 16)
        .sheet(isPresented: $isPresentingOldMapPicker) {
            OldMapPickerSheet(
                selectedOverlay: $mapSession.selectedOverlay,
                isShowingAllOverlays: $mapSession.isShowingAllOverlays,
                onRequestSearch: {
                    mapSession.isShowingOldMapSearch = true
                }
            )
        }
    }
}

/// マップ画面の右上に浮かせる、「セットアップ」への直接のショートカットボタンと、
/// その真下に並べた「マイ時空旅」ボタン
/// （以前はハンバーガーメニューだったが、押すとすぐセットアップ画面を開く形にした。
/// 「Komapの使い方」はセットアップ画面の下部に移した）。
private struct MapTopRightControls: View {
    @EnvironmentObject private var mapSession: MapSessionState
    @ObservedObject private var badge = AppBadgeModel.shared

    var body: some View {
        VStack(spacing: 10) {
            Button {
                mapSession.selectedTab = .settings
            } label: {
                Image(systemName: "line.3.horizontal")
                    .roundControlButtonStyle()
            }
            .accessibilityLabel("セットアップ")

            Button {
                mapSession.selectedTab = .myTimeTrip
            } label: {
                Image(systemName: "book.closed.fill")
                    .roundControlButtonStyle()
                    .overlay(alignment: .topTrailing) {
                        if badge.count > 0 {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 12, height: 12)
                                .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                                .offset(x: 2, y: -2)
                        }
                    }
            }
            .accessibilityLabel(badge.count > 0 ? "マイ時空旅（お知らせあり）" : "マイ時空旅")
        }
        .padding(.top, 8)
        .padding(.trailing, 16)
    }
}

/// マップ画面の上部中央に浮かせる、選択中の古地図名のラベル。
/// 押すと、その地域の簡単な説明とチェックポイント一覧をシートで表示する
/// （`OldMapAreaInfoSheet`）。「全ての古地図を表示」中や、古地図を表示していない間は出さない。
/// 歩行記録中も同じ説明シートを開く（GPU不具合で古地図が消えて見える時のための
/// 「古地図を再読み込み」ボタンは、歩行記録中だけシートの中に出す）。
private struct MapTopCenterOverlayLabel: View {
    @EnvironmentObject private var mapSession: MapSessionState
    @State private var isPresentingAreaInfo = false

    var body: some View {
        if let overlay = mapSession.selectedOverlay, !mapSession.isShowingAllOverlays {
            Button {
                isPresentingAreaInfo = true
            } label: {
                Text(overlay.shortTitle)
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
            }
            // 古地図名ラベルを最上部に表示する。`MapScreen`内の完了・失敗メッセージ
            // （`pointsToastMessage`/`photoSyncErrorMessage`）はこのラベルの下に
            // 来るよう、`MapScreen`側で余白を広げてある（`Self.toastTopPadding`参照）。
            .padding(.top, 8)
            .sheet(isPresented: $isPresentingAreaInfo) {
                OldMapAreaInfoSheet(
                    overlay: overlay,
                    checkpoints: HistoricSiteCatalog.sites(forOverlayID: overlay.id),
                    onReload: mapSession.isWalking ? {
                        mapSession.restoreOldMapForWalking()
                        mapSession.requestOverlayReattach()
                    } : nil
                )
            }
        }
    }
}

private extension Image {
    /// 地図の上に浮かせるボタンの共通の見た目（丸背景つきのアイコン）。
    func roundControlButtonStyle() -> some View {
        self
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.primary)
            .frame(width: 44, height: 44)
            .background(.regularMaterial, in: Circle())
            .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
    }
}

#Preview {
    RootView()
}
