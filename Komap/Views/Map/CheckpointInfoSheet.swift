import SwiftData
import SwiftUI
import UIKit

/// チェックポイント（史跡・御朱印の場所）マーカー上の小さなアイコンボタンをタップした時に
/// 表示する、その地域にまつわる情報シート。
///
/// `StorySheetView`と異なり「自分のマップに保存する」操作は持たない。
/// チェックポイントは誰の地図上でも同じ位置に表示される共有のポイントなので、
/// ここではその場所にまつわる情報をさりげなく見せるだけにとどめる。
///
/// 一度AIが生成した物語は`CheckpointStory`として端末に保存し、次に同じ
/// チェックポイントを開いた時はそれを表示するだけにする（AIへ何度も
/// 問い合わせないようにするため）。ユーザーが「AIで更新する」を選んだ時だけ
/// 作り直し、「編集する」で手動で書き換えることもできる。
struct CheckpointInfoSheet: View {
    let site: HistoricSite
    let overlayMap: HistoricalOverlayMap?
    /// 御朱印のチェックイン時に撮った写真（獲得済みで、かつ写真があれば）。
    /// あれば、AIの物語生成時にその写真の内容も踏まえた説明にする。
    var checkInPhoto: UIImage? = nil
    /// 既にこのチェックポイントの御朱印を獲得済みかどうか。獲得済みなら
    /// 手動チェックインの項目は出さない。
    var isAlreadyCollected: Bool = false
    /// 過去に保存した旅の軌跡のいずれかがこのチェックポイントの近くを通っていた場合、
    /// その`WalkRoute`のID（手動チェックイン時に紐付ける先）。
    var nearbyPastRouteID: UUID? = nil
    /// 今の現在地が、このチェックポイントのチェックイン圏内にあるかどうか。
    var isCurrentlyNearby: Bool = false
    /// 今記録中の旅のセッションID（`isCurrentlyNearby`が`true`の時、手動チェックインを
    /// その旅に紐付けるために使う）。
    var currentSessionID: UUID? = nil
    /// 「チェックインする」が選ばれた時に呼ばれる。引数は紐付け先の`WalkRoute`のID
    /// （現在地チェックインなら`currentSessionID`、過去の旅からのチェックインなら
    /// `nearbyPastRouteID`）。
    var onManualCheckIn: (UUID?) -> Void = { _ in }
    /// 管理者がこのポイントを削除した時に呼ばれる（シートを閉じて地図を作り直すため）。
    var onDeleted: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var plusStore: PlusStore
    @EnvironmentObject private var authService: AuthService
    private let syncService = SyncService()
    /// 無料の3か所を使い切っていて、まだ詳細を作っていない場所を開いた時は`true`
    /// （AIには問い合わせず、Komap Plus の案内を出す）。
    @State private var isLockedByPlus = false
    @State private var isShowingPlus = false

    @State private var isLoading = true
    @State private var storyTitle: String = ""
    @State private var storyBody: String = ""
    @State private var isManuallyEdited = false
    @State private var errorMessage: String?
    @State private var isEditing = false
    @State private var isConfirmingDelete = false

    private let service = AIHistoryService()

    /// 手動チェックインを出せるかどうか。未獲得で、かつ「今近くにいる」か
    /// 「過去の旅がここを通っていた」のどちらかを満たす時だけ。
    private var canManuallyCheckIn: Bool {
        !isAlreadyCollected && (isCurrentlyNearby || nearbyPastRouteID != nil)
    }

    /// 手動チェックインを押した時に紐付ける旅のID。今近くにいればそれを優先する。
    private var manualCheckInRouteID: UUID? {
        isCurrentlyNearby ? currentSessionID : nearbyPastRouteID
    }

    /// 同梱の古地図は管理者だけ、自分で追加した古地図は誰でもポイントを削除できる。
    private var canDeleteCheckpoint: Bool {
        OverlayCheckpointEditing.canEditCheckpoints(overlayID: site.overlayMapID, isAdmin: authService.isAdmin)
    }

    private var manualCheckInLabel: String {
        isCurrentlyNearby ? "現在地でチェックインする" : "過去の旅からチェックインする"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header

                    if isLockedByPlus {
                        lockedView
                    } else if isLoading {
                        loadingView
                    } else if let errorMessage {
                        errorView(errorMessage)
                    } else {
                        storyView
                    }

                    if canDeleteCheckpoint {
                        Button("このポイントを削除", role: .destructive) {
                            isConfirmingDelete = true
                        }
                        .padding(.top, 8)
                    }
                }
                .padding()
            }
            .navigationTitle(site.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("閉じる") { dismiss() }
                }
                if canDeleteCheckpoint || canManuallyCheckIn || (!isLoading && errorMessage == nil && !isLockedByPlus) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if canManuallyCheckIn {
                                Button {
                                    onManualCheckIn(manualCheckInRouteID)
                                } label: {
                                    Label(manualCheckInLabel, systemImage: "checkmark.seal")
                                }
                            }
                            if !isLoading && errorMessage == nil && !isLockedByPlus {
                                Button {
                                    isEditing = true
                                } label: {
                                    Label("編集する", systemImage: "pencil")
                                }
                                Button {
                                    Task { await regenerate() }
                                } label: {
                                    Label("AIで更新する", systemImage: "arrow.clockwise")
                                }
                            }
                            if canDeleteCheckpoint {
                                Button(role: .destructive) {
                                    isConfirmingDelete = true
                                } label: {
                                    Label("このポイントを削除", systemImage: "trash")
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
            }
        }
        .task {
            await loadStory()
        }
        .sheet(isPresented: $isShowingPlus) {
            PlusComparisonView(reason: .placeDetail)
        }
        .onChange(of: plusStore.isPlus) { _, isPlus in
            if isPlus && isLockedByPlus { Task { await loadStory() } }
        }
        .sheet(isPresented: $isEditing) {
            CheckpointStoryEditView(title: storyTitle, bodyText: storyBody) { newTitle, newBody in
                save(title: newTitle, body: newBody, isManuallyEdited: true)
            }
        }
        .confirmationDialog(
            "このポイントを削除しますか？",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("「\(site.name)」を削除", role: .destructive) {
                OverlayCheckpointEditing.removeCheckpoint(siteID: site.id, overlayID: site.overlayMapID)
                onDeleted()
                dismiss()
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text(OldMapCatalog.isBundled(id: site.overlayMapID)
                 ? "全員の地図からこのチェックポイントが消えます。同梱のポイントは非表示になり、管理者が追加したものは取り除かれます。"
                 : "この古地図からチェックポイントを取り除きます。")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(overlayMap?.era ?? "江戸時代", systemImage: "clock.arrow.circlepath")
                .font(.subheadline.bold())
                .foregroundStyle(.brown)
            Text(site.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var lockedView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("場所の詳細は、無料で\(PlusFeature.placeDetail.freeLimit)か所まで読めます。Komap Plus なら、どの場所でも昔の出来事を読めます。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                isShowingPlus = true
            } label: {
                Label("Plus で詳しく見る", systemImage: "lock.open.fill")
            }
            .buttonStyle(.borderedProminent)
            .tint(.brown)
        }
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("AIが昔の出来事を紐解いています…")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func errorView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message)
                .foregroundStyle(.red)
            Button("もう一度試す") {
                Task { await loadStory() }
            }
        }
    }

    private var storyView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(storyTitle)
                .font(.title3.bold())
            Text(storyBody)
                .font(.body)
                .lineSpacing(4)
            if isManuallyEdited {
                Label("手動で編集済み", systemImage: "pencil.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// 保存済みの物語があればそれを使い、無ければAIに生成してもらってから保存する。
    private func loadStory() async {
        isLoading = true
        errorMessage = nil

        if let existing = fetchSavedStory() {
            storyTitle = existing.title
            storyBody = existing.body
            isManuallyEdited = existing.isManuallyEdited
            isLoading = false
            return
        }

        // 一度作った詳細（上の保存済みの物語）は無料でもいつでも読める。
        // 新しくAIに作ってもらうのは、無料では3か所まで。
        isLockedByPlus = !plusStore.canUse(.placeDetail, itemID: site.id)
        guard !isLockedByPlus else {
            isLoading = false
            return
        }

        do {
            // 御朱印を獲得済みでチェックイン写真があれば、その内容も踏まえた説明にする。
            let story = try await service.generateStory(
                for: site.coordinate,
                overlayMap: overlayMap,
                placeName: site.name,
                photo: checkInPhoto
            )
            save(title: story.title, body: story.body, isManuallyEdited: false)
            plusStore.recordFreeUse(.placeDetail, itemID: site.id)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    /// 「AIで更新する」が選ばれた時だけ、保存済みの内容があっても作り直す。
    private func regenerate() async {
        isLoading = true
        errorMessage = nil
        do {
            let story = try await service.generateStory(
                for: site.coordinate,
                overlayMap: overlayMap,
                placeName: site.name,
                photo: checkInPhoto
            )
            save(title: story.title, body: story.body, isManuallyEdited: false)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func fetchSavedStory() -> CheckpointStory? {
        let siteID = site.id
        let descriptor = FetchDescriptor<CheckpointStory>(
            predicate: #Predicate { $0.siteID == siteID }
        )
        return try? modelContext.fetch(descriptor).first
    }

    private func save(title newTitle: String, body newBody: String, isManuallyEdited manuallyEdited: Bool) {
        storyTitle = newTitle
        storyBody = newBody
        isManuallyEdited = manuallyEdited

        if let existing = fetchSavedStory() {
            existing.title = newTitle
            existing.body = newBody
            existing.isManuallyEdited = manuallyEdited
            existing.updatedAt = Date()
        } else {
            let story = CheckpointStory(
                siteID: site.id,
                title: newTitle,
                body: newBody,
                isManuallyEdited: manuallyEdited
            )
            modelContext.insert(story)
        }
        uploadDetailToStamps(newBody)
        // この史跡を巡った旅の旅日記も、新しい説明で作り直す。
        TravelJournalAutoUpdater.shared.scheduleRefresh(
            context: modelContext,
            userID: authService.userID,
            isPlus: plusStore.isPlus
        )
    }

    /// このチェックポイントで獲得した自分の御朱印に、説明文を添えてクラウドへ上げる
    /// （Webの旅日記・公開ページの御朱印にも、同じ説明が出るようにする）。
    private func uploadDetailToStamps(_ detail: String) {
        guard let userID = authService.userID else { return }
        let siteID = site.id
        let descriptor = FetchDescriptor<CollectedStamp>(predicate: #Predicate { $0.siteID == siteID && $0.ownerUserID == userID })
        let stamps = (try? modelContext.fetch(descriptor)) ?? []
        guard !stamps.isEmpty else { return }
        Task {
            for stamp in stamps {
                try? await syncService.upload(stamp, userID: userID, detail: detail)
            }
        }
    }
}

/// チェックポイントの物語を手動で書き換えるための、シンプルな編集フォーム。
private struct CheckpointStoryEditView: View {
    @State var title: String
    @State var bodyText: String
    var onSave: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("タイトル") {
                    TextField("タイトル", text: $title)
                }
                Section("本文") {
                    TextEditor(text: $bodyText)
                        .frame(minHeight: 200)
                }
            }
            .navigationTitle("編集する")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        onSave(title, bodyText)
                        dismiss()
                    }
                    .disabled(title.isEmpty || bodyText.isEmpty)
                }
            }
        }
    }
}

#Preview {
    CheckpointInfoSheet(
        site: HistoricSiteCatalog.all[0],
        overlayMap: OldMapCatalog.edoCastle
    )
    .modelContainer(for: [CheckpointStory.self, CollectedStamp.self], inMemory: true)
    .environmentObject(PlusStore())
    .environmentObject(AuthService())
}
