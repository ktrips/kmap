import SwiftData
import SwiftUI

/// 自分が歩いた地図・アップした写真・御朱印・保存した物語を、
/// それぞれカードでまとめて表示する「My TimeTrip」タブ。
struct MyTimeTripView: View {
    @EnvironmentObject private var mapSession: MapSessionState
    @EnvironmentObject private var authService: AuthService
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SavedPlace.createdAt, order: .reverse) private var allPlaces: [SavedPlace]
    /// 今サインインしているアカウントで保存したものだけ（`AccountOwned`）。
    private var places: [SavedPlace] { allPlaces.owned(by: authService.userID) }
    @Query(sort: \WalkRoute.startedAt, order: .reverse) private var allWalkRoutes: [WalkRoute]
    @Query(sort: \CollectedStamp.collectedAt, order: .reverse) private var allCollectedStamps: [CollectedStamp]
    @Query(sort: \WalkPhotoPost.postedAt, order: .reverse) private var allPhotoPosts: [WalkPhotoPost]
    /// 今サインインしているアカウントで保存したものだけ（`AccountOwned`）。
    private var walkRoutes: [WalkRoute] { allWalkRoutes.owned(by: authService.userID) }
    /// 今サインインしているアカウントで保存したものだけ（`AccountOwned`）。
    private var collectedStamps: [CollectedStamp] { allCollectedStamps.owned(by: authService.userID) }
    /// 今サインインしているアカウントで保存したものだけ（`AccountOwned`）。
    private var photoPosts: [WalkPhotoPost] { allPhotoPosts.owned(by: authService.userID) }

    private enum ContentTab: String, CaseIterable, Identifiable {
        case mine = "マイ時空旅"
        case stamps = "マイ御朱印"
        case everyone = "みんなの旅"
        var id: String { rawValue }
    }
    @State private var contentTab: ContentTab = .mine
    @State private var isPresentingInviteFriend = false
    @State private var isPresentingGPXImport = false
    @State private var shareImage: UIImage?
    @State private var isPreparingShare = false
    @State private var selectedStamp: StampSelection?
    @State private var selectedPhotoPost: WalkPhotoPost?
    /// 「御朱印チェックポイント」「投稿した写真」それぞれ、直近8枚を超える分を
    /// 「前の写真を見る」を押すまで畳んでおくためのフラグ。
    @State private var isShowingAllStampPhotos = false
    @State private var isShowingAllPostedPhotos = false

    private let cardColumns = [GridItem(.adaptive(minimum: 140), spacing: 12)]
    private let syncService = SyncService()

    /// 「アップした写真」の各グリッドに最初から表示する枚数。それを超える分は
    /// 「前の写真を見る」を押すまで畳んでおく。
    private static let collapsedPhotoCount = 8

    private var collectedSiteIDs: Set<String> {
        Set(collectedStamps.map(\.siteID))
    }

    /// 「アップした写真」の「チェックポイント」列用に、写真が添えられている御朱印だけを抽出したもの。
    /// `collectedStamps`が新しい順のクエリのため、こちらも新しい順のまま保たれる。
    private var stampsWithPhoto: [CollectedStamp] {
        collectedStamps.filter { $0.photoFileName != nil }
    }

    /// 「御朱印チェックポイント」グリッドに表示する分（直近8枚、または展開後は全件）。
    private var visibleStampsWithPhoto: [CollectedStamp] {
        isShowingAllStampPhotos ? stampsWithPhoto : Array(stampsWithPhoto.prefix(Self.collapsedPhotoCount))
    }

    /// 「投稿した写真」グリッドに表示する分（直近8枚、または展開後は全件）。
    private var visiblePhotoPosts: [WalkPhotoPost] {
        isShowingAllPostedPhotos ? photoPosts : Array(photoPosts.prefix(Self.collapsedPhotoCount))
    }

    private var totalPoints: Int {
        photoPosts.reduce(0) { $0 + $1.points }
            + walkRoutes.reduce(0) { $0 + $1.distancePoints }
            + collectedStamps.count * CollectedStamp.pointsPerStamp
    }

    private var todayPoints: Int {
        let photoPoints = photoPosts
            .filter { Calendar.current.isDateInToday($0.postedAt) }
            .reduce(0) { $0 + $1.points }
        let walkPoints = walkRoutes
            .filter { Calendar.current.isDateInToday($0.startedAt) }
            .reduce(0) { $0 + $1.distancePoints }
        let stampPoints = collectedStamps
            .filter { Calendar.current.isDateInToday($0.collectedAt) }
            .count * CollectedStamp.pointsPerStamp
        return photoPoints + walkPoints + stampPoints
    }

    private var thisWeekPoints: Int {
        let calendar = Calendar.current
        let photoPoints = photoPosts
            .filter { calendar.isDate($0.postedAt, equalTo: Date(), toGranularity: .weekOfYear) }
            .reduce(0) { $0 + $1.points }
        let walkPoints = walkRoutes
            .filter { calendar.isDate($0.startedAt, equalTo: Date(), toGranularity: .weekOfYear) }
            .reduce(0) { $0 + $1.distancePoints }
        let stampPoints = collectedStamps
            .filter { calendar.isDate($0.collectedAt, equalTo: Date(), toGranularity: .weekOfYear) }
            .count * CollectedStamp.pointsPerStamp
        return photoPoints + walkPoints + stampPoints
    }

    /// 4枚横並びのグリッド（アップした写真セクション用）。
    private let photoGridColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    /// 「私の時空旅」を古地図ごとにまとめたグループ。`walkRoutes`が新しい順のため、
    /// 各グループ内の時間旅も新しい順のまま保たれる。「みんなの時空旅」に公開中のものも、
    /// ここから消さず同じように表示し、公開中であることは行の小さなフラグで示す。
    private var walkRouteGroups: [WalkRouteGroup] {
        var order: [String] = []
        var routesByKey: [String: [WalkRoute]] = [:]
        for route in walkRoutes {
            let key = OldMapCatalog.resolve(id: route.overlayMapID)?.id ?? ""
            if routesByKey[key] == nil {
                order.append(key)
            }
            routesByKey[key, default: []].append(route)
        }
        return order.map { key in
            let routes = routesByKey[key] ?? []
            return WalkRouteGroup(map: routes.first?.overlayMap, routes: routes)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                contentTabPicker
                    .padding(.horizontal)
                    .padding(.top, 8)

                switch contentTab {
                case .everyone:
                    EveryoneTimeTripView()
                case .stamps:
                    StampListView()
                case .mine:
                    Group {
                        if places.isEmpty && walkRoutes.isEmpty && collectedStamps.isEmpty && photoPosts.isEmpty {
                            VStack(spacing: 0) {
                                BadgeNoticeCard()
                                    .padding([.horizontal, .top])
                                emptyState
                            }
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 28) {
                                    // アイコンのバッジに数えている内容（数えるものが無い間は何も出ない）。
                                    BadgeNoticeCard()
                                    pointsSection
                                    addPastTripButton
                                    if !walkRoutes.isEmpty {
                                        walkRoutesSection
                                    }
                                    if !stampsWithPhoto.isEmpty || !photoPosts.isEmpty {
                                        photosSection
                                    }
                                    if !places.isEmpty {
                                        storiesSection
                                    }
                                }
                                .padding()
                            }
                        }
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        mapSession.selectedTab = .map
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "map")
                            Text("マップに戻る")
                        }
                    }
                }
                if contentTab == .mine {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            prepareAndShowShareSheet()
                        } label: {
                            if isPreparingShare {
                                ProgressView()
                            } else {
                                Label("共有", systemImage: "square.and.arrow.up")
                            }
                        }
                        .disabled(collectedStamps.isEmpty || isPreparingShare)
                    }
                }
                if contentTab == .everyone {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isPresentingInviteFriend = true
                        } label: {
                            Label("友達を招待", systemImage: "person.badge.plus")
                        }
                    }
                }
            }
            .navigationDestination(for: SavedPlace.self) { place in
                SavedPlaceDetailView(place: place)
            }
            .navigationDestination(for: WalkRoute.self) { route in
                WalkRouteDetailView(route: route)
            }
            .sheet(item: $selectedStamp) { selection in
                StampCheckInGallerySheet(initialStamp: selection.stamp, stamps: stampsWithPhoto)
            }
            .sheet(item: $selectedPhotoPost) { post in
                PhotoPostGallerySheet(initialPost: post, posts: photoPosts)
            }
            .sheet(item: shareImageBinding) { holder in
                ActivityView(items: [holder.image])
            }
            .sheet(isPresented: $isPresentingInviteFriend) {
                InviteFriendSheet()
            }
            .sheet(isPresented: $isPresentingGPXImport) {
                GPXImportSheet()
            }
            // 開くたびに、端末の記録をクラウドと合わせる（別の端末・Webでの追加・変更・削除を取り込む）。
            .task(id: authService.userID) {
                guard let userID = authService.userID else { return }
                await CloudSync.sync(userID: userID, context: modelContext, syncService: syncService)
            }
            .task(id: pointsSnapshot) {
                guard let userID = authService.userID else { return }
                let displayName = authService.displayName ?? "ユーザー"
                await syncService.updateMyPublicStats(
                    userID: userID,
                    displayName: displayName,
                    weeklyPoints: pointsSnapshot.weekly,
                    totalPoints: pointsSnapshot.total
                )
            }
        }
    }

    /// ランキング（`userPublicStats`）へ反映する今週/通算ポイントのスナップショット。
    /// `.task(id:)`で変化を検知し、変わった時だけFirestoreへ書き込む。
    private struct PointsSnapshot: Equatable {
        let weekly: Int
        let total: Int
    }

    private var pointsSnapshot: PointsSnapshot {
        PointsSnapshot(weekly: thisWeekPoints, total: totalPoints)
    }

    // MARK: - 「マイ時空旅」「みんなの時空旅」の切り替え

    /// 標準の`Picker(.segmented)`だと文字が小さいため、選択中のタブだけ太字にできる
    /// 独自のセグメントUIにしている。
    private var contentTabPicker: some View {
        HStack(spacing: 4) {
            ForEach(ContentTab.allCases) { tab in
                Button {
                    contentTab = tab
                } label: {
                    Text(tab.rawValue)
                        .font(.body)
                        .fontWeight(contentTab == tab ? .bold : .regular)
                        .foregroundStyle(contentTab == tab ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            contentTab == tab ? Color(.tertiarySystemFill) : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Color(.secondarySystemBackground), in: Capsule())
    }

    // MARK: - 自分がスタート〜終了した地図

    private var walkRoutesSection: some View {
        // 行ごとに御朱印全件を数え直さないよう、時空旅ごとの件数を一度だけ数えておく。
        let stampCounts = stampCountsByRouteID
        return TimeTripSection {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(walkRouteGroups) { group in
                    WalkRouteGroupCard(
                        group: group,
                        stampCount: { stampCounts[$0.id] ?? 0 },
                        onResume: resume,
                        onDelete: delete
                    )
                }
            }
        }
    }

    // MARK: - アップした写真

    private var photosSection: some View {
        TimeTripSection(title: "アップした写真", systemImage: "photo.on.rectangle.angled") {
            VStack(alignment: .leading, spacing: 20) {
                if !stampsWithPhoto.isEmpty {
                    photoSubsection(title: "御朱印チェックポイント") {
                        ForEach(visibleStampsWithPhoto) { stamp in
                            if let site = stamp.site, let photo = stamp.thumbnail {
                                PhotoThumbnail(image: photo, name: site.name)
                                    .onTapGesture {
                                        selectedStamp = StampSelection(site: site, stamp: stamp)
                                    }
                            }
                        }
                    }
                    if !isShowingAllStampPhotos && stampsWithPhoto.count > Self.collapsedPhotoCount {
                        showPreviousPhotosButton {
                            isShowingAllStampPhotos = true
                        }
                    }
                }
                if !photoPosts.isEmpty {
                    photoSubsection(title: "投稿した写真") {
                        ForEach(visiblePhotoPosts) { post in
                            if let photo = post.thumbnail {
                                PhotoThumbnail(image: photo, name: post.displayTitle)
                                    .onTapGesture {
                                        selectedPhotoPost = post
                                    }
                            }
                        }
                    }
                    if !isShowingAllPostedPhotos && photoPosts.count > Self.collapsedPhotoCount {
                        showPreviousPhotosButton {
                            isShowingAllPostedPhotos = true
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func photoSubsection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)
            LazyVGrid(columns: photoGridColumns, spacing: 8) {
                content()
            }
        }
    }

    /// 直近8枚に畳んでいる写真グリッドの下に出す、それより前の写真も表示するボタン。
    private func showPreviousPhotosButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("前の写真を見る")
                .font(.caption.bold())
                .foregroundStyle(.brown)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 写真をタップした時のページ送りシート

    /// 「御朱印チェックポイント」のサムネイルをタップした時に開く。一覧に並んでいる
    /// （複数の時空旅をまたいだ）写真つき御朱印を、そのままの並び順で左右にフリックして
    /// 前後の写真の詳細を見られるようにする。
    private struct StampCheckInGallerySheet: View {
        @State private var stamps: [CollectedStamp]
        @State private var selectedStampID: UUID

        init(initialStamp: CollectedStamp, stamps: [CollectedStamp]) {
            _stamps = State(initialValue: stamps)
            _selectedStampID = State(initialValue: initialStamp.id)
        }

        var body: some View {
            TabView(selection: $selectedStampID) {
                ForEach(stamps) { stamp in
                    if let site = stamp.site {
                        StampCheckInSheet(site: site, stamp: stamp)
                            .tag(stamp.id)
                    }
                }
            }
            .tabViewStyle(.page(indexDisplayMode: stamps.count > 1 ? .always : .never))
        }
    }

    /// 「投稿した写真」のサムネイルをタップした時に開く。`PhotoPostPreviewSheet`（地図上の
    /// 写真ピンから開いた時用）は同じ時空旅の投稿だけをクエリしてページ送りするが、
    /// こちらは一覧に並んでいる（複数の時空旅をまたいだ）配列をそのままページ送りする。
    private struct PhotoPostGallerySheet: View {
        @State private var posts: [WalkPhotoPost]
        @State private var selectedPostID: UUID
        @Environment(\.dismiss) private var dismiss

        init(initialPost: WalkPhotoPost, posts: [WalkPhotoPost]) {
            _posts = State(initialValue: posts)
            _selectedPostID = State(initialValue: initialPost.id)
        }

        var body: some View {
            NavigationStack {
                TabView(selection: $selectedPostID) {
                    ForEach(posts) { post in
                        PhotoPostPageView(post: post) {
                            handleDeleted(post.id)
                        }
                        .tag(post.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: posts.count > 1 ? .always : .never))
                .navigationTitle("投稿した写真")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("閉じる") { dismiss() }
                    }
                }
            }
        }

        private func handleDeleted(_ postID: UUID) {
            posts.removeAll { $0.id == postID }
            if posts.isEmpty {
                dismiss()
            } else if selectedPostID == postID, let first = posts.first {
                selectedPostID = first.id
            }
        }
    }

    // MARK: - ポイント

    private var pointsSection: some View {
        TimeTripSection(title: "時空ポイント", systemImage: "star.fill") {
            NavigationLink {
                PointHistoryView()
            } label: {
                PointsSummaryCard(
                    todayPoints: todayPoints,
                    thisWeekPoints: thisWeekPoints,
                    totalPoints: totalPoints
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 保存した物語

    private var storiesSection: some View {
        TimeTripSection(title: "保存した物語", systemImage: "book.closed.fill") {
            LazyVGrid(columns: cardColumns, spacing: 12) {
                ForEach(places) { place in
                    NavigationLink(value: place) {
                        StoryCard(place: place)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("削除", role: .destructive) { delete(place) }
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "map")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("まだ記録がありません")
                .font(.headline)
            Text("マップで気になる場所をタップして昔の物語を保存したり、\n「スタート」でウォーキングを記録してみましょう。")
                .multilineTextAlignment(.center)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            addPastTripButton
                .padding(.top, 8)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// GPXファイルから軌跡を取り込み、選んだ古地図と組み合わせて時空旅として
    /// 後から追加できるようにするボタン（`GPXImportSheet`を開く）。
    private var addPastTripButton: some View {
        Button {
            isPresentingGPXImport = true
        } label: {
            Label("後から旅を追加", systemImage: "square.and.arrow.down.on.square")
                .font(.subheadline.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.bordered)
    }

    private var stampCountsByRouteID: [UUID: Int] {
        collectedStamps.reduce(into: [:]) { counts, stamp in
            if let routeID = stamp.walkRouteID { counts[routeID, default: 0] += 1 }
        }
    }

    /// その時に使っていた古地図・不透明度・位置を復元してマップタブへ切り替える。
    private func resume(_ route: WalkRoute) {
        mapSession.resume(
            overlayMapID: route.overlayMapID,
            overlayOpacity: route.overlayOpacity,
            cameraTarget: route.coordinates.first
        )
    }

    /// 時間旅を削除する。クラウドの旅（`users/{uid}/walkRoutes/{id}`）も消すので、
    /// 公開中だった場合も「みんなの時空旅」から見えなくなる。
    private func delete(_ route: WalkRoute) {
        let routeID = route.id
        let userID = authService.userID
        modelContext.delete(route)
        Task { try? await syncService.delete(walkRouteID: routeID, userID: userID) }
    }

    private func delete(_ place: SavedPlace) {
        let placeID = place.id
        let userID = authService.userID
        modelContext.delete(place)
        Task { try? await syncService.delete(placeID: placeID, userID: userID) }
    }

    /// `.sheet(item:)` に渡すための、UIImageをIdentifiableでラップした値。
    private var shareImageBinding: Binding<IdentifiableImage?> {
        Binding(
            get: { shareImage.map(IdentifiableImage.init) },
            set: { shareImage = $0?.image }
        )
    }

    private func prepareAndShowShareSheet() {
        isPreparingShare = true
        // 設定で選んでいるリージョンの外にある古地図の御朱印は、件数・名前とも数えない。
        let sites = HistoricSiteCatalog.visibleIncludingCustom
        let hiddenSiteIDs = Set(HistoricSiteCatalog.allIncludingCustom.map(\.id)).subtracting(sites.map(\.id))
        let renderer = ImageRenderer(
            content: StampShareCardView(
                collectedCount: collectedStamps.filter { !hiddenSiteIDs.contains($0.siteID) }.count,
                totalCount: sites.count,
                collectedSiteNames: sites
                    .filter { collectedSiteIDs.contains($0.id) }
                    .map(\.name)
            )
        )
        renderer.scale = UIScreen.main.scale
        shareImage = renderer.uiImage
        isPreparingShare = false
    }
}

/// カードのグリッドをタイトル・アイコン付きの見出しでまとめる共通コンテナ。
private struct TimeTripSection<Content: View>: View {
    /// `nil`にすると、見出し（タイトル・アイコン）を出さずに`content`だけ表示する。
    var title: String?
    var systemImage: String?
    var footer: String?
    @ViewBuilder let content: Content

    init(
        title: String? = nil,
        systemImage: String? = nil,
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title, let systemImage {
                Label(title, systemImage: systemImage)
                    .font(.headline)
                    .foregroundStyle(.brown)
            }
            content
            if let footer {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// 同じ古地図を使った時間旅（`WalkRoute`）をまとめたグループ。
private struct WalkRouteGroup: Identifiable {
    let map: HistoricalOverlayMap?
    let routes: [WalkRoute]
    var id: UUID { routes.first!.id }
}

/// 「歩いた地図」カード。古地図を1枚だけ大きく見せ、その下に同じ古地図を使った
/// 時間旅（Trip）を新しい順に一覧表示する。
private struct WalkRouteGroupCard: View {
    let group: WalkRouteGroup
    let stampCount: (WalkRoute) -> Int
    let onResume: (WalkRoute) -> Void
    let onDelete: (WalkRoute) -> Void

    /// 古地図ごとに直近3件だけ最初から表示し、それより古いものは
    /// 「それ以前を表示」を押すまで畳んでおく。
    private static let collapsedCount = 3
    @State private var isShowingAll = false

    private var visibleRoutes: [WalkRoute] {
        isShowingAll ? group.routes : Array(group.routes.prefix(Self.collapsedCount))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            mapHeader
            VStack(spacing: 8) {
                ForEach(visibleRoutes) { route in
                    NavigationLink(value: route) {
                        TripRow(route: route, stampCount: stampCount(route))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("この古地図で再スタート") { onResume(route) }
                        Button("削除", role: .destructive) { onDelete(route) }
                    }
                }
            }
            if !isShowingAll && group.routes.count > Self.collapsedCount {
                Button {
                    isShowingAll = true
                } label: {
                    Text("それ以前を表示（あと\(group.routes.count - Self.collapsedCount)件）")
                        .font(.caption.bold())
                        .foregroundStyle(.brown)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var mapHeader: some View {
        HStack(spacing: 12) {
            thumbnail
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(group.map?.title ?? "古地図なし")
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text("\(group.routes.count)回の時間旅")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()

            if let map = group.map {
                NavigationLink {
                    StampListView(overlayMapID: map.id, title: map.title)
                } label: {
                    Label("御朱印", systemImage: "seal.fill")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .foregroundStyle(Color(red: 0.72, green: 0.53, blue: 0.15))
                        .background(
                            Color(red: 0.72, green: 0.53, blue: 0.15).opacity(0.12),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let uiImage = group.map?.image {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
        } else {
            Rectangle()
                .fill(Color.brown.opacity(0.25))
                .overlay(Image(systemName: "map").foregroundStyle(.brown))
        }
    }
}

/// 古地図グループ内に並べる、1回分の時間旅（Trip）の詳細行。
private struct TripRow: View {
    let route: WalkRoute
    let stampCount: Int

    /// 「YYYY/M/D HH:MI」形式の日時表記（時間旅の記録画面と統一）。
    private static let dateFormatter: DateFormatter = TripFormat.dateTimeFormatter

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(route.title?.isEmpty == false ? route.title! : Self.dateFormatter.string(from: route.startedAt))
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    // 名称がある場合、そのままだと日付が消えてしまうため、名称の横に添える。
                    if route.title?.isEmpty == false {
                        Text(Self.dateFormatter.string(from: route.startedAt))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    if route.isSharedPublicly {
                        Label("公開中", systemImage: "person.2.fill")
                            .font(.caption2.bold())
                            .foregroundStyle(.blue)
                            .labelStyle(.titleAndIcon)
                    } else if route.isHiddenOnMap {
                        Label("マップ非表示", systemImage: "eye.slash.fill")
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                            .labelStyle(.titleAndIcon)
                    }
                }

                HStack(spacing: 10) {
                    Label(distanceText, systemImage: "figure.walk")
                    if let durationText {
                        Label(durationText, systemImage: "clock")
                    }
                    if let stepCount = route.stepCount {
                        Label("\(stepCount)歩", systemImage: "shoeprints.fill")
                    }
                    if stampCount > 0 {
                        Label("\(stampCount)", systemImage: "seal.fill")
                            .foregroundStyle(Color(red: 0.72, green: 0.53, blue: 0.15))
                    }
                    if route.travelJournalMarkdown != nil {
                        Image(systemName: "book.closed.fill")
                            .foregroundStyle(.brown)
                            .accessibilityLabel("旅日記あり")
                    }
                    if route.isSharedPublicly {
                        EngagementCountsView(tripID: route.id.uuidString)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var distanceText: String {
        TripFormat.distance(route.totalDistanceMeters)
    }

    private var durationText: String? {
        TripFormat.duration(route.durationSeconds)
    }
}

/// 一覧の1行に添える、いいね・コメントの件数だけの軽量表示。
/// Webアプリと同じ`sharedTrips/{tripId}`のいいね・コメントを見るため、
/// Webで付いた分もここに反映される（0件の間は場所を取らないよう非表示）。
private struct EngagementCountsView: View {
    let tripID: String

    @State private var likeCount = 0
    @State private var commentCount = 0

    private let syncService = SyncService()

    var body: some View {
        Group {
            if likeCount > 0 {
                Label("\(likeCount)", systemImage: "heart.fill")
                    .foregroundStyle(.pink)
            }
            if commentCount > 0 {
                Label("\(commentCount)", systemImage: "bubble.right.fill")
            }
        }
        .task {
            guard let counts = try? await syncService.fetchEngagementCounts(tripID: tripID) else { return }
            likeCount = counts.likeCount
            commentCount = counts.commentCount
        }
    }
}

/// 「アップした写真」セクションで、1行4枚に並べる正方形のサムネイル。
private struct PhotoThumbnail: View {
    let image: UIImage
    var name: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .aspectRatio(1, contentMode: .fill)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            if let name, !name.isEmpty {
                Text(name)
                    .font(.system(size: 10).bold())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// 「保存した物語」カード。
private struct StoryCard: View {
    let place: SavedPlace

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "book.closed.fill")
                .font(.system(size: 20))
                .foregroundStyle(.brown)

            Text(place.title)
                .font(.subheadline.bold())
                .lineLimit(2)
                .foregroundStyle(.primary)

            Text(place.era)
                .font(.caption2)
                .foregroundStyle(.brown)

            Text(place.storyText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct IdentifiableImage: Identifiable {
    let image: UIImage
    var id: ObjectIdentifier { ObjectIdentifier(image) }
}

/// タップされたセルを御朱印チェックインシートへ渡すための値。
struct StampSelection: Identifiable {
    let site: HistoricSite
    let stamp: CollectedStamp
    var id: String { site.id }
}

/// 「御朱印」カードのサマリー表示。集めた数と、タップで一覧へ進めることを示す。
/// 「時空ポイント」カードのサマリー表示。今日・今週・通算の3つの獲得ポイントを示す。
private struct PointsSummaryCard: View {
    let todayPoints: Int
    let thisWeekPoints: Int
    let totalPoints: Int

    var body: some View {
        HStack(spacing: 0) {
            pointColumn(title: "今日", points: todayPoints)
            Divider().frame(height: 32)
            pointColumn(title: "今週", points: thisWeekPoints)
            Divider().frame(height: 32)
            pointColumn(title: "通算", points: totalPoints)

            Image(systemName: "chevron.right")
                .font(.footnote.bold())
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func pointColumn(title: String, points: Int) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("\(points) pt")
                .font(.headline)
                .foregroundStyle(Color(red: 0.86, green: 0.63, blue: 0.24))
        }
        .frame(maxWidth: .infinity)
    }
}

struct StampCell: View {
    let site: HistoricSite
    let stamp: CollectedStamp?

    private var isCollected: Bool { stamp != nil }

    var body: some View {
        VStack(spacing: 8) {
            if let photo = stamp?.thumbnail {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else if let crest = CrestBadgeCatalog.badge(for: site.id) {
                Image(systemName: isCollected ? crest.symbolName : "shield")
                    .font(.system(size: 36))
                    .foregroundStyle(isCollected ? crest.tint : .secondary.opacity(0.4))
            } else {
                Image(systemName: isCollected ? "seal.fill" : "seal")
                    .font(.system(size: 36))
                    .foregroundStyle(isCollected ? Color(red: 0.72, green: 0.53, blue: 0.15) : .secondary.opacity(0.4))
            }

            Text(site.name)
                .font(.subheadline.bold())
                .multilineTextAlignment(.center)
                .foregroundStyle(isCollected ? .primary : .secondary)

            if let collectedAt = stamp?.collectedAt {
                Text(collectedAt, format: .dateTime.year().month().day())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("未獲得")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// 御朱印帳の共有用サマリーカード（`ImageRenderer` で画像化する）。
private struct StampShareCardView: View {
    let collectedCount: Int
    let totalCount: Int
    let collectedSiteNames: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "seal.fill")
                    .foregroundStyle(Color(red: 0.72, green: 0.53, blue: 0.15))
                Text("わたしの御朱印帳")
                    .font(.title2.bold())
            }
            Text("Komap 古地図巡り")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("\(collectedCount) / \(totalCount) 集めました")
                .font(.headline)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(collectedSiteNames, id: \.self) { name in
                    Label(name, systemImage: "seal.fill")
                        .font(.subheadline)
                        .foregroundStyle(Color(red: 0.72, green: 0.53, blue: 0.15))
                }
            }
        }
        .padding(24)
        .frame(width: 360, alignment: .leading)
        .background(Color(red: 0.973, green: 0.945, blue: 0.894))
    }
}

/// `UIActivityViewController` をSwiftUIから使うための薄いラッパー。
private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview {
    MyTimeTripView()
        .environmentObject(MapSessionState())
        .modelContainer(for: [SavedPlace.self, WalkRoute.self, CollectedStamp.self, WalkPhotoPost.self], inMemory: true)
}
