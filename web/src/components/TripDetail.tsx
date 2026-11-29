import { useEffect, useMemo, useRef, useState } from "react";
import { marked } from "marked";
import { distanceLabel, tripDateFormatter as dateFormatter } from "../lib/format";
import { findOldMap } from "../lib/oldMapCatalog";
import { sitesForOverlay, useHistoricSiteCatalogVersion } from "../lib/historicSiteCatalog";
import { saveTripDetails } from "../lib/tripEditing";
import { uuidToShortId } from "../lib/tripShortId";
import { useTripComments } from "../lib/useTripComments";
import { useTripLikes } from "../lib/useTripLikes";
import { PhotoLightbox, type LightboxItem } from "./PhotoLightbox";
import { TripMapView } from "./TripMapView";
import type { UnifiedTrip } from "../types/unifiedTrip";

interface CurrentUser {
  uid: string;
  displayName: string | null;
}

interface Props {
  trip: UnifiedTrip | null;
  /** サインイン中のユーザー。いいね・コメントの投稿に使う（未サインインならnull）。 */
  currentUser?: CurrentUser | null;
  /** 未サインインの訪問者がいいね・コメントしようとした時に呼ぶ（サインイン画面への誘導用）。 */
  onRequestSignIn?: () => void;
}

const commentDateFormatter = new Intl.DateTimeFormat("ja-JP", {
  month: "numeric",
  day: "numeric",
  hour: "2-digit",
  minute: "2-digit",
});

function durationLabel(trip: UnifiedTrip): string | null {
  if (!trip.endedAt) return null;
  const totalMinutes = Math.round((trip.endedAt.getTime() - trip.startedAt.getTime()) / 60000);
  if (totalMinutes >= 60) return `${Math.floor(totalMinutes / 60)}時間${totalMinutes % 60}分`;
  return `${Math.max(totalMinutes, 1)}分`;
}

/** 旅の動画を、画面いっぱいのオーバーレイで大きく再生する。Escか背景・✕で閉じる。 */
function VideoOverlay({ url, onClose }: { url: string; onClose: () => void }) {
  useEffect(() => {
    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") onClose();
    };
    window.addEventListener("keydown", handleKeyDown);
    return () => window.removeEventListener("keydown", handleKeyDown);
  }, [onClose]);

  return (
    <div className="modal-overlay trip-video-overlay" onClick={onClose}>
      <button type="button" className="photo-lightbox-close" onClick={onClose} aria-label="閉じる">
        ✕
      </button>
      <video
        className="trip-video-overlay-player"
        src={url}
        controls
        autoPlay
        playsInline
        onClick={(event) => event.stopPropagation()}
      />
    </div>
  );
}

/** 選んだ時空旅の、使った古地図・歩いたルート・写真・御朱印をまとめて見せる詳細パネル。 */
export function TripDetail({ trip, currentUser = null, onRequestSignIn }: Props) {
  const [commentText, setCommentText] = useState("");
  const { likeCount, isLikedByMe, toggleLike, isToggling } = useTripLikes(trip?.id ?? null, currentUser?.uid ?? null);
  const { comments, postComment, deleteComment, isPosting } = useTripComments(trip?.id ?? null);

  const [isEditing, setIsEditing] = useState(false);
  const [editTitle, setEditTitle] = useState("");
  const [editDescription, setEditDescription] = useState("");
  const [isSaving, setIsSaving] = useState(false);
  /** 開いているポイントの、`lightboxItems`内の位置（閉じている間は`null`）。 */
  const [lightboxIndex, setLightboxIndex] = useState<number | null>(null);
  /** 旅の動画を、画面いっぱいの別ウィンドウ（オーバーレイ）で見ている間は`true`。 */
  const [isVideoExpanded, setIsVideoExpanded] = useState(false);
  /** 共有でURLをコピーした時などの、短いお知らせ。 */
  const [shareMessage, setShareMessage] = useState<string | null>(null);
  // 情報の行の「CP」「写真」「いいね」から飛ぶ先。
  const checkpointsRef = useRef<HTMLDivElement>(null);
  const photosRef = useRef<HTMLDivElement>(null);
  const engagementRef = useRef<HTMLDivElement>(null);

  // 選ぶ時空旅を切り替えたら、編集中だった内容は破棄する。
  useEffect(() => {
    setIsEditing(false);
    setLightboxIndex(null);
    setIsVideoExpanded(false);
    setShareMessage(null);
  }, [trip?.id]);

  // 旅日記に並べている順（チェックポイント → 投稿した写真）に、左右で送れるようにする。
  const lightboxItems = useMemo<LightboxItem[]>(
    () => [
      ...(trip?.stampPhotos ?? []).map((photo) => ({ ...photo, section: "チェックポイント" })),
      ...(trip?.postPhotos ?? []).map((photo) => ({ ...photo, section: "投稿した写真" })),
    ],
    [trip?.stampPhotos, trip?.postPhotos],
  );
  const stampCountForLightbox = trip?.stampPhotos.length ?? 0;

  const oldMap = trip ? findOldMap(trip.overlayMapID) : undefined;
  // `sitesForOverlay`は呼ぶたびに新しい配列を返すため、useMemoなしだと
  // いいね・コメントのリアルタイム更新でTripDetailが再描画されるたびに
  // 新しい配列参照になり、変わっていないTripMapView側の重い再描画
  // （古地図オーバーレイの再取得・マーカーの作り直し）を毎回引き起こしていた。
  const catalogVersion = useHistoricSiteCatalogVersion();
  // eslint-disable-next-line react-hooks/exhaustive-deps
  const checkpoints = useMemo(() => sitesForOverlay(oldMap?.id ?? null), [oldMap, catalogVersion]);
  // 動画は下の「旅の動画」でその場で再生できるため、iOSアプリが旅日記の末尾に
  // 付けている動画リンクの行は本文から外す（同じリンクが2か所に出ないように）。
  const journalHtml = useMemo(() => {
    if (!trip?.journalMarkdown) return null;
    const markdown = trip.tripVideoURL
      ? trip.journalMarkdown.replace(/\n*\[▶ 旅の動画を見る\]\([^)]*\)\s*$/, "")
      : trip.journalMarkdown;
    return marked.parse(markdown, { async: false }) as string;
  }, [trip?.journalMarkdown, trip?.tripVideoURL]);
  // いいね・コメントのリアルタイム更新のたびに、`trip`を渡している親（一覧全体を
  // Firestoreスナップショットのたびに丸ごと作り直している）経由で`trip.latitudes`/
  // `longitudes`も新しい配列参照になりがちで、内容は変わっていないのに
  // `TripMapView`側のマーカー・オーバーレイ再構築を毎回引き起こしていた。
  // 選んでいる時空旅の記録済みルートは作成後に変わらないため、`trip.id`と
  // 点数が変わらない限り、前回と同じ配列参照を使い回す。
  const routeCoordinates = useMemo(
    () => ({ latitudes: trip?.latitudes ?? [], longitudes: trip?.longitudes ?? [] }),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [trip?.id, trip?.latitudes.length, trip?.longitudes.length]
  );

  if (!trip) {
    return (
      <div className="trip-detail place-detail-empty">
        <p>リストから、時空旅を選んでください。</p>
      </div>
    );
  }

  const duration = durationLabel(trip);
  const canEdit = trip.kind === "own" && currentUser !== null;

  const startEditing = () => {
    setEditTitle(trip.title ?? "");
    setEditDescription(trip.description ?? "");
    setIsEditing(true);
  };

  const handleSaveEdits = async () => {
    if (!currentUser) return;
    setIsSaving(true);
    try {
      await saveTripDetails(currentUser.uid, trip.id, {
        title: editTitle.trim().length > 0 ? editTitle.trim() : null,
        description: editDescription.trim().length > 0 ? editDescription.trim() : null,
      });
      setIsEditing(false);
    } finally {
      setIsSaving(false);
    }
  };

  const handleLikeClick = () => {
    if (!currentUser) {
      onRequestSignIn?.();
      return;
    }
    void toggleLike();
  };

  /** 端末の共有（メモ・LINE・SNSなど）でこの旅のURLを送る。共有の機能が無いブラウザでは、URLをコピーする。 */
  const handleShare = async () => {
    const url = `${window.location.origin}/?t=${uuidToShortId(trip.id) ?? trip.id}`;
    const text = "Komapで古地図巡りしよう！旅日記はこちら";
    if (navigator.share) {
      try {
        await navigator.share({ title: trip.title ?? "Komapの時空旅", text, url });
      } catch {
        // 共有を取りやめた時は何もしない。
      }
      return;
    }
    try {
      await navigator.clipboard.writeText(url);
      setShareMessage("URLをコピーしました");
    } catch {
      setShareMessage(url);
    }
  };

  const scrollTo = (ref: React.RefObject<HTMLDivElement | null>) => {
    ref.current?.scrollIntoView({ behavior: "smooth", block: "start" });
  };

  const isPublic = trip.kind === "shared" || trip.isShared;
  const checkpointCount = trip.stampCount ?? trip.stampPhotos.length;

  const handleCommentSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!currentUser) {
      onRequestSignIn?.();
      return;
    }
    void postComment(commentText, currentUser).then(() => setCommentText(""));
  };

  return (
    <div className="trip-detail">
      {/* ヘッダー情報：題名（古地図）＋公開状況、説明、日付・距離・時間・歩数、件数 */}
      <div className="trip-header-info">
        {isEditing ? (
          <div className="trip-edit-form">
            <input
              type="text"
              className="trip-edit-title-input"
              placeholder="旅の名称"
              value={editTitle}
              onChange={(e) => setEditTitle(e.target.value)}
              maxLength={100}
            />
            <textarea
              className="trip-edit-description-input"
              placeholder="感想・説明を書く…"
              value={editDescription}
              onChange={(e) => setEditDescription(e.target.value)}
              maxLength={1000}
              rows={4}
            />
            <div className="trip-edit-actions">
              <button type="button" className="trip-edit-save" onClick={() => void handleSaveEdits()} disabled={isSaving}>
                {isSaving ? "保存中…" : "保存"}
              </button>
              <button type="button" className="trip-edit-cancel" onClick={() => setIsEditing(false)} disabled={isSaving}>
                キャンセル
              </button>
            </div>
          </div>
        ) : (
          <>
            {/* 旅の名前の右横から、アプリの旅の詳細と同じ並びで情報を続けて表示する（入りきらなければ折り返す）:
                公開状況・日付・距離・歩数・時間・CP・写真・いいね・動画・共有 */}
            <div className="trip-info-row">
              <h2 className="trip-info-title">
                {trip.title && trip.title.length > 0 ? trip.title : dateFormatter.format(trip.startedAt)}
              </h2>
              {canEdit && (
                <button type="button" className="trip-edit-button" onClick={startEditing} aria-label="名前・説明を編集">
                  ✏️
                </button>
              )}
              {isPublic ? (
                <span className="trip-visibility-badge" title="みんなの時空旅で公開中">🌐 公開中</span>
              ) : (
                <span className="trip-visibility-badge is-private">🔒 自分だけ</span>
              )}
              {trip.kind === "shared" && trip.ownerDisplayName && (
                <span className="trip-meta-owner">👤 {trip.ownerDisplayName}</span>
              )}
              <span>📅 {dateFormatter.format(trip.startedAt)}</span>
              <span>
                🚶 {distanceLabel(trip.totalDistanceMeters)}
                {duration && ` / ${duration}`}
              </span>
              {trip.stepCount !== null && <span>👣 {trip.stepCount}歩</span>}
              <button type="button" className="trip-info-link" onClick={() => scrollTo(checkpointsRef)}>
                📍 CP {checkpointCount}
              </button>
              <button type="button" className="trip-info-link" onClick={() => scrollTo(photosRef)}>
                📷 {trip.postPhotos.length}
              </button>
              {isPublic && (
                <button type="button" className="trip-info-link" onClick={() => scrollTo(engagementRef)}>
                  {isLikedByMe ? "❤️" : "🤍"} {likeCount}
                </button>
              )}
              {trip.tripVideoURL && (
                <button type="button" className="trip-info-button" onClick={() => setIsVideoExpanded(true)}>
                  ▶ 動画
                </button>
              )}
              <button type="button" className="trip-info-button" onClick={() => void handleShare()}>
                ↗ 共有
              </button>
            </div>
            {shareMessage && <p className="trip-share-message">{shareMessage}</p>}

            {trip.description && trip.description.length > 0 && (
              <p className="trip-description-text">{trip.description}</p>
            )}
          </>
        )}
      </div>

      {trip.tripVideoURL && isVideoExpanded && (
        <VideoOverlay url={trip.tripVideoURL} onClose={() => setIsVideoExpanded(false)} />
      )}

      {/* 地図 */}
      {trip.latitudes.length > 0 && (
        <TripMapView
          latitudes={routeCoordinates.latitudes}
          longitudes={routeCoordinates.longitudes}
          oldMap={oldMap}
          checkpoints={checkpoints}
        />
      )}

      {/* 旅のサマリー（AIが生成した旅日記の本文。未生成なら非表示） */}
      {journalHtml && (
        <div className="trip-journal-summary">
          <p className="trip-journal-summary-title">{oldMap ? `${oldMap.title}の時空旅` : "時空旅"}</p>
          <div className="trip-journal-body" dangerouslySetInnerHTML={{ __html: journalHtml }} />
        </div>
      )}

      {/* チェックポイント（CP） */}
      {trip.stampPhotos.length > 0 && (
        <div className="trip-journal-gallery" ref={checkpointsRef}>
          <p className="trip-journal-gallery-title">チェックポイント（CP {checkpointCount}）</p>
          {trip.stampPhotos.map((photo, index) => (
            <div
              key={photo.url}
              className="trip-journal-gallery-item is-clickable"
              role="button"
              tabIndex={0}
              onClick={() => setLightboxIndex(index)}
              onKeyDown={(event) => {
                if (event.key === "Enter" || event.key === " ") setLightboxIndex(index);
              }}
            >
              <img src={photo.url} alt={photo.label} className="trip-journal-gallery-photo" loading="lazy" />
              <div className="trip-journal-gallery-text">
                <p className="trip-journal-gallery-name">{photo.label}</p>
                {photo.detail && <p className="trip-journal-gallery-detail">{photo.detail}</p>}
              </div>
            </div>
          ))}
        </div>
      )}

      {/* 投稿した写真 */}
      {trip.postPhotos.length > 0 && (
        <div className="trip-journal-gallery" ref={photosRef}>
          <p className="trip-journal-gallery-title">写真（{trip.postPhotos.length}）</p>
          {trip.postPhotos.map((photo, index) => (
            <div
              key={photo.url}
              className="trip-journal-gallery-item is-clickable"
              role="button"
              tabIndex={0}
              onClick={() => setLightboxIndex(stampCountForLightbox + index)}
              onKeyDown={(event) => {
                if (event.key === "Enter" || event.key === " ") setLightboxIndex(stampCountForLightbox + index);
              }}
            >
              <img src={photo.url} alt={photo.label} className="trip-journal-gallery-photo" loading="lazy" />
              <div className="trip-journal-gallery-text">
                {photo.label && <p className="trip-journal-gallery-name">{photo.label}</p>}
                {photo.detail && <p className="trip-journal-gallery-detail">{photo.detail}</p>}
              </div>
            </div>
          ))}
        </div>
      )}

      <div className="trip-comments" ref={engagementRef}>
        {isPublic && (
          <button
            type="button"
            className={`trip-like-button ${isLikedByMe ? "is-liked" : ""}`}
            onClick={handleLikeClick}
            disabled={isToggling}
          >
            {isLikedByMe ? "❤️" : "🤍"} {likeCount}
          </button>
        )}
        <p className="shared-trip-photo-section-title">コメント{comments.length > 0 ? ` ${comments.length}件` : ""}</p>
        {comments.length > 0 && (
          <ul className="trip-comment-list">
            {comments.map((comment) => (
              <li key={comment.id} className="trip-comment-item">
                <div className="trip-comment-meta">
                  <span className="trip-comment-author">{comment.authorDisplayName}</span>
                  <span className="trip-comment-date">{commentDateFormatter.format(comment.createdAt)}</span>
                  {currentUser?.uid === comment.authorUserID && (
                    <button type="button" className="trip-comment-delete" onClick={() => void deleteComment(comment.id)}>
                      削除
                    </button>
                  )}
                </div>
                <p className="trip-comment-text">{comment.text}</p>
              </li>
            ))}
          </ul>
        )}
        <form className="trip-comment-form" onSubmit={handleCommentSubmit}>
          <input
            type="text"
            className="trip-comment-input"
            placeholder={currentUser ? "コメントを書く…" : "サインインするとコメントできます"}
            value={commentText}
            onChange={(e) => setCommentText(e.target.value)}
            onFocus={() => {
              if (!currentUser) onRequestSignIn?.();
            }}
            maxLength={500}
          />
          <button type="submit" className="trip-comment-submit" disabled={isPosting || commentText.trim().length === 0}>
            投稿
          </button>
        </form>
      </div>

      {lightboxIndex !== null && (
        <PhotoLightbox items={lightboxItems} startIndex={lightboxIndex} onClose={() => setLightboxIndex(null)} />
      )}
    </div>
  );
}
