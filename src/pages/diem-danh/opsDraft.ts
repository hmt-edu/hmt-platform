// Nháp chung theo dòng cho hai ô «Lý do liên hệ» và «Ghi chú» (Ra soát RS-30-06, #921): hai ô nằm ở hai cột nhưng một lần Lưu
// gửi mọi ô đang sửa của dòng, để lý do cần ghi chú (vd «Khác», máy chủ báo HMT_CAN_GHI_CHU) lưu được cùng ghi chú vừa gõ ở ô bên cạnh.
// Mỗi dòng đăng ký riêng nên gõ một ô chỉ vẽ lại hai ô của dòng đó, không vẽ lại cả bảng.
import { useCallback, useSyncExternalStore } from 'react';

export type OpsDraft = { contact_reason_code?: string; note?: string };
type Field = keyof OpsDraft;

const drafts = new Map<string, OpsDraft>();
const listeners = new Map<string, Set<() => void>>();
const EMPTY: OpsDraft = {};

export const draftKey = (sessionId: string, studentId: string) => `${sessionId}:${studentId}`;

function notify(key: string) {
  listeners.get(key)?.forEach((fn) => fn());
}

export function setDraftField(key: string, field: Field, value: string | undefined) {
  const next = { ...(drafts.get(key) ?? EMPTY) };
  if (value === undefined) delete next[field];
  else next[field] = value;
  if (Object.keys(next).length === 0) drafts.delete(key);
  else drafts.set(key, next);
  notify(key);
}

export function clearDraft(key: string) {
  if (drafts.delete(key)) notify(key);
}

export function getDraft(key: string): OpsDraft {
  return drafts.get(key) ?? EMPTY;
}

export function useOpsDraft(key: string): OpsDraft {
  const subscribe = useCallback(
    (fn: () => void) => {
      let set = listeners.get(key);
      if (!set) listeners.set(key, (set = new Set()));
      set.add(fn);
      return () => {
        set.delete(fn);
        if (set.size === 0) listeners.delete(key);
      };
    },
    [key],
  );
  return useSyncExternalStore(subscribe, () => getDraft(key));
}

/**
 * Khoá cần gửi khi bấm Lưu ở bất kỳ ô nào của dòng: mọi ô có nháp khác giá trị đã lưu.
 * Ghi chú gửi đã cắt khoảng trắng; ô không đổi thì không gửi (máy chủ giữ nguyên).
 */
export function changedEntry(
  draft: OpsDraft,
  saved: { contact_reason_code: string | null; ops_note: string | null },
): { contact_reason_code?: string; note?: string } {
  const out: { contact_reason_code?: string; note?: string } = {};
  if (
    draft.contact_reason_code !== undefined &&
    draft.contact_reason_code !== (saved.contact_reason_code ?? '')
  )
    out.contact_reason_code = draft.contact_reason_code;
  if (draft.note !== undefined && draft.note !== (saved.ops_note ?? ''))
    out.note = draft.note.trim();
  return out;
}
