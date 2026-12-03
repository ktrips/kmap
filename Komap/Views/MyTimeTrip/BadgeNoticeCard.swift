import SwiftUI

/// 「マイ時空旅」の「時空ポイント」の上に出す、アプリアイコンのバッジの内容カード。
///
/// アイコンの赤い数字が何を数えているか（未完了の記録・新しい古地図）を並べ、
/// 古地図を開いたり、記録を保存・破棄したりして解消すると、数字もこのカードも減っていく。
/// 数えるものが無い間は何も出さない。
struct BadgeNoticeCard: View {
    @ObservedObject private var badge = AppBadgeModel.shared
    @EnvironmentObject private var mapSession: MapSessionState

    /// 新しい古地図が多い時に、先頭の数件だけ出して残りを畳む。
    private static let collapsedRowCount = 3
    @State private var isShowingAllOverlays = false

    var body: some View {
        if badge.count > 0 {
            VStack(alignment: .leading, spacing: 12) {
                header
                Text("アプリのアイコンの赤い数字は、次の内容の合計です。見たり、解消したりすると数字が減ります。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if badge.hasUnfinishedWalk {
                    unfinishedWalkRow
                }
                if !badge.newOverlays.isEmpty {
                    newOverlaysSection
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.red.opacity(0.25), lineWidth: 1)
            )
        }
    }

    private var header: some View {
        HStack {
            Label("お知らせ", systemImage: "bell.badge.fill")
                .font(.headline)
                .foregroundStyle(.red)
            Spacer()
            Text("\(badge.count)")
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 2)
                .background(Color.red, in: Capsule())
                .accessibilityLabel("バッジの数 \(badge.count)")
        }
    }

    // MARK: - 未完了の記録

    private var unfinishedWalkRow: some View {
        Button {
            mapSession.selectedTab = .map
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "figure.walk")
                    .foregroundStyle(.red)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("未完了の記録（1件）")
                        .font(.subheadline.bold())
                    Text("記録中、または保存・破棄を決めていない旅があります。マップで保存か破棄を選ぶと数字が減ります。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 新しい古地図

    private var newOverlaysSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("新しい古地図（\(badge.newOverlays.count)件）", systemImage: "map.fill")
                    .font(.subheadline.bold())
                Spacer()
                Button("すべて確認済みにする") {
                    AppBadgeService.markAllNewOverlaysOpened()
                }
                .font(.caption)
            }
            Text("タップするとその古地図を地図に表示します。開いた古地図は数に入らなくなります。")
                .font(.caption)
                .foregroundStyle(.secondary)

            ForEach(visibleOverlays) { overlay in
                overlayRow(overlay)
            }

            if badge.newOverlays.count > Self.collapsedRowCount {
                Button {
                    withAnimation { isShowingAllOverlays.toggle() }
                } label: {
                    Text(isShowingAllOverlays
                        ? "たたむ"
                        : "ほか\(badge.newOverlays.count - Self.collapsedRowCount)件を表示")
                        .font(.caption.bold())
                }
            }
        }
    }

    private var visibleOverlays: [HistoricalOverlayMap] {
        isShowingAllOverlays ? badge.newOverlays : Array(badge.newOverlays.prefix(Self.collapsedRowCount))
    }

    private func overlayRow(_ overlay: HistoricalOverlayMap) -> some View {
        Button {
            open(overlay)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(.orange)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(overlay.title)
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                    if let category = OldMapCatalog.category(of: overlay) {
                        Text(category.rawValue)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 古地図を地図に表示してマップタブへ移る。選んだ時点で「開いた」ことになり、バッジの数が減る。
    private func open(_ overlay: HistoricalOverlayMap) {
        mapSession.isShowingAllOverlays = false
        mapSession.isCurrentLocationMode = false
        mapSession.selectedOverlay = overlay
        // すでに選ばれていた古地図でも確実に「開いた」ことにする。
        AppBadgeService.markOverlayOpened(overlay.id)
        mapSession.selectedTab = .map
    }
}
