import { useState, type FormEvent } from "react";
import { addAdminCheckpoint, removeAdminCheckpoint } from "../lib/adminCheckpoints";
import { sitesForOverlay, useHistoricSiteCatalogVersion } from "../lib/historicSiteCatalog";
import type { HistoricSiteEntry } from "../lib/historicSiteCatalog";
import type { OldMapEntry } from "../lib/oldMapCatalog";
import { oldMapRegion, REGION_LABEL } from "../lib/tripRegion";
import { TripMapView } from "./TripMapView";

interface Props {
  map: OldMapEntry | null;
  /** 管理者だけ、同梱の古地図のチェックポイントを追加・削除できる。 */
  isAdmin?: boolean;
}

/** 古地図1枚の詳細。今の地図に重ねた表示・古地図の画像・チェックポイントの一覧を見せる。 */
export function OldMapDetail({ map, isAdmin = false }: Props) {
  // 管理者が追加したチェックポイントを読み込んだら描き直す。
  useHistoricSiteCatalogVersion();
  const [pendingCoordinate, setPendingCoordinate] = useState<{ lat: number; lng: number } | null>(null);
  const [newName, setNewName] = useState("");
  const [newSummary, setNewSummary] = useState("");
  const [isBusy, setIsBusy] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  if (!map || !map.southWest || !map.northEast) {
    return (
      <div className="trip-detail place-detail-empty">
        <p>リストから、古地図を選んでください。</p>
      </div>
    );
  }
  // 個人が作った古地図は`checkpoints`を文書に持っている。同梱の古地図だけ管理者編集の対象。
  const isBundled = map.checkpoints === undefined;
  const canEdit = isAdmin && isBundled;
  const checkpoints = map.checkpoints ?? sitesForOverlay(map.id);
  const center = {
    lat: (map.southWest.lat + map.northEast.lat) / 2,
    lng: (map.southWest.lng + map.northEast.lng) / 2,
  };

  const handleMapClick = (coordinate: { lat: number; lng: number }) => {
    if (!canEdit) return;
    setErrorMessage(null);
    setNewName("");
    setNewSummary("");
    setPendingCoordinate(coordinate);
  };

  const handleAdd = async (event: FormEvent) => {
    event.preventDefault();
    if (!pendingCoordinate) return;
    setIsBusy(true);
    try {
      await addAdminCheckpoint(map.id, newName, newSummary, pendingCoordinate);
      setPendingCoordinate(null);
      setNewName("");
      setNewSummary("");
      setErrorMessage(null);
    } catch (err) {
      setErrorMessage(`追加できませんでした: ${err instanceof Error ? err.message : String(err)}`);
    } finally {
      setIsBusy(false);
    }
  };

  const handleDelete = async (site: HistoricSiteEntry) => {
    if (!canEdit) return;
    if (!window.confirm(`「${site.name}」を削除しますか？全員の地図からこのチェックポイントが消えます。`)) {
      return;
    }
    setIsBusy(true);
    try {
      await removeAdminCheckpoint(site);
      setErrorMessage(null);
    } catch (err) {
      setErrorMessage(`削除できませんでした: ${err instanceof Error ? err.message : String(err)}`);
    } finally {
      setIsBusy(false);
    }
  };

  return (
    <div className="trip-detail">
      <div className="trip-header-info">
        <div className="trip-title-row">
          <h2>{map.title}</h2>
        </div>
        <p className="trip-meta-row">
          <span>🌍 {REGION_LABEL[oldMapRegion(map)]}</span>
          {map.era && <span>🕰 {map.era}</span>}
          {map.checkpoints && <span>✏️ {map.ownerDisplayName ?? "ユーザー"}が作成</span>}
          <span>📍 チェックポイント{checkpoints.length}か所</span>
        </p>
        {map.summary && <p className="trip-description-text">{map.summary}</p>}
      </div>

      {canEdit && (
        <p className="admin-checkpoint-hint">
          管理者：地図をタップしてポイントを追加、ピンまたは一覧の削除でポイントを消せます。変更は全員のアプリ・Webに反映されます。
        </p>
      )}
      {errorMessage && <p className="admin-report-error">{errorMessage}</p>}

      {/* 今の地図に古地図を重ねて表示（チェックポイントも） */}
      <TripMapView
        key={map.id}
        latitudes={[center.lat]}
        longitudes={[center.lng]}
        oldMap={map}
        checkpoints={checkpoints}
        onMapClick={canEdit ? handleMapClick : undefined}
        onCheckpointClick={canEdit ? (site) => void handleDelete(site) : undefined}
      />

      {canEdit && pendingCoordinate && (
        <form className="admin-checkpoint-form" onSubmit={(event) => void handleAdd(event)}>
          <p>
            追加する位置：緯度 {pendingCoordinate.lat.toFixed(5)}・経度 {pendingCoordinate.lng.toFixed(5)}
          </p>
          <input
            type="text"
            value={newName}
            onChange={(event) => setNewName(event.target.value)}
            placeholder="名前"
            autoFocus
          />
          <input
            type="text"
            value={newSummary}
            onChange={(event) => setNewSummary(event.target.value)}
            placeholder="説明（任意）"
          />
          <div className="admin-checkpoint-form-actions">
            <button type="submit" disabled={isBusy}>
              {isBusy ? "追加中…" : "追加する"}
            </button>
            <button type="button" onClick={() => setPendingCoordinate(null)} disabled={isBusy}>
              キャンセル
            </button>
          </div>
        </form>
      )}

      <div className="trip-journal-gallery">
        <p className="trip-journal-gallery-title">チェックポイント</p>
        {checkpoints.length === 0 ? (
          <p className="muted">この古地図にはチェックポイントがありません。</p>
        ) : (
          <ol className="old-map-checkpoints">
            {checkpoints.map((site) => (
              <li key={site.id}>
                <span>{site.name}</span>
                {canEdit && (
                  <button
                    type="button"
                    className="admin-checkpoint-remove"
                    onClick={() => void handleDelete(site)}
                    disabled={isBusy}
                  >
                    削除
                  </button>
                )}
              </li>
            ))}
          </ol>
        )}
      </div>

      <div className="trip-journal-gallery">
        <p className="trip-journal-gallery-title">古地図</p>
        <img className="old-map-full-image" src={map.imageUrl} alt={map.title} loading="lazy" />
        <p className="muted old-map-note">
          iOSアプリ「Komap」で、この古地図を今の地図に重ねて歩き、チェックポイントで御朱印を集められます。
        </p>
      </div>
    </div>
  );
}
