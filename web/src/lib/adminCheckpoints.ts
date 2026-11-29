import { deleteDoc, doc, serverTimestamp, setDoc } from "firebase/firestore/lite";
import { db } from "./firebase";
import {
  applyAdminCheckpointAdded,
  applyAdminCheckpointRemoved,
  isAdminAddedCheckpoint,
  type HistoricSiteEntry,
} from "./historicSiteCatalog";

/**
 * 管理者が同梱の古地図に加えたチェックポイントの変更（iOSの`AdminCheckpointCloud`と同じ
 * `adminCheckpoints/{チェックポイントID}`）。読み取りは誰でも、書き込みは管理者だけ
 * （firestore.rules の`isAdmin()`）。
 */

export async function addAdminCheckpoint(
  overlayMapID: string,
  name: string,
  summary: string,
  coordinate: { lat: number; lng: number },
): Promise<HistoricSiteEntry> {
  if (!db) throw new Error("Firebaseが設定されていません。");
  const trimmedName = name.trim() || "新しいポイント";
  const trimmedSummary = summary.trim();
  const site: HistoricSiteEntry = {
    id: `${overlayMapID}-x-${crypto.randomUUID()}`,
    name: trimmedName,
    overlayMapID,
    coordinate,
    summary: trimmedSummary || undefined,
  };
  await setDoc(doc(db, "adminCheckpoints", site.id), {
    overlayMapID,
    hidden: false,
    name: trimmedName,
    summary: trimmedSummary,
    lat: coordinate.lat,
    lng: coordinate.lng,
    updatedAt: serverTimestamp(),
  });
  applyAdminCheckpointAdded(site);
  return site;
}

export async function removeAdminCheckpoint(site: HistoricSiteEntry): Promise<void> {
  if (!db) throw new Error("Firebaseが設定されていません。");
  if (isAdminAddedCheckpoint(site.id)) {
    await deleteDoc(doc(db, "adminCheckpoints", site.id));
  } else {
    await setDoc(doc(db, "adminCheckpoints", site.id), {
      overlayMapID: site.overlayMapID,
      hidden: true,
      updatedAt: serverTimestamp(),
    });
  }
  applyAdminCheckpointRemoved(site.id);
}
