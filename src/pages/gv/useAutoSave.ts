// Tự lưu của cổng Giáo viên (Chat chốt 08/12 23:51, anh giao 23:49): bấm (điểm danh, mức tiêu chí, trạng thái và điểm BTVN) thì lưu ngay;
// ô chữ lưu khi rời ô và sau khoảng 1,5 giây ngừng gõ. Mỗi lúc chỉ một lần gọi; thay đổi trong lúc đang lưu được gửi ở lần kế tiếp.
// `signature` là chữ ký của phần chưa lưu ('' khi không còn gì): lần lưu chỉ chạy khi chữ ký khác lần vừa gửi thành công,
// nên trong lúc chờ tải lại dữ liệu sau khi lưu không gửi trùng.
import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import { errorOf } from '../../lib/db';

/** Chờ sau lần gõ cuối rồi mới lưu ô chữ (Chat 08/12 23:51: khoảng 1,5 giây; hiển thị, không phải số nghiệp vụ). */
export const TEXT_SAVE_DELAY_MS = 1500; // allow-number: thời gian chờ ngừng gõ trước khi tự lưu

export type AutoSaveStatus =
  | { state: 'idle' }
  | { state: 'saving' }
  | { state: 'saved'; at: Date }
  | { state: 'error'; message: string };

export function useAutoSave({
  signature,
  run,
  enabled = true,
}: {
  signature: string;
  run: () => Promise<void>;
  enabled?: boolean;
}) {
  const [status, setStatus] = useState<AutoSaveStatus>({ state: 'idle' });
  // Chữ ký vừa gửi thành công: state để tính «còn chưa lưu» khi vẽ, ref để vòng lưu đọc giá trị mới nhất.
  const [sentSig, setSentSig] = useState('');
  const latest = useRef({ signature, run, enabled });
  useLayoutEffect(() => {
    latest.current = { signature, run, enabled };
  });
  const sent = useRef('');
  const busy = useRef(false);
  const again = useRef(false);
  const timer = useRef<number | null>(null);

  /** Lưu ngay phần đang chờ. Trả true khi không còn gì chưa lưu (hoặc đã hẹn gửi tiếp sau lần đang lưu); false khi lưu lỗi. */
  const flush = useCallback(async (): Promise<boolean> => {
    if (timer.current !== null) {
      window.clearTimeout(timer.current);
      timer.current = null;
    }
    if (busy.current) {
      again.current = true;
      return true;
    }
    busy.current = true;
    let ok = true;
    // Lưu lần lượt tới khi không còn thay đổi mới trong lúc đang lưu.
    do {
      again.current = false;
      const { signature: sig, run: save, enabled: on } = latest.current;
      if (!on || sig === '' || sig === sent.current) break;
      setStatus({ state: 'saving' });
      try {
        await save();
        sent.current = sig;
        setSentSig(sig);
        setStatus({ state: 'saved', at: new Date() });
      } catch (error) {
        sent.current = '';
        setSentSig('');
        setStatus({ state: 'error', message: errorOf(error).message });
        ok = false;
        break;
      }
    } while (again.current);
    busy.current = false;
    return ok;
  }, []);

  /** Hẹn lưu sau `delayMs` (0: ngay sau lần vẽ lại kế tiếp); hẹn mới thay hẹn cũ. */
  const schedule = useCallback(
    (delayMs: number) => {
      if (timer.current !== null) window.clearTimeout(timer.current);
      timer.current = window.setTimeout(() => void flush(), delayMs);
    },
    [flush],
  );

  useEffect(
    () => () => {
      if (timer.current !== null) window.clearTimeout(timer.current);
    },
    [],
  );

  // Dữ liệu tải lại khớp bản nháp thì chữ ký về '': lần sau gửi lại cùng nội dung vẫn được.
  useEffect(() => {
    if (signature === '') sent.current = '';
  }, [signature]);

  return {
    status,
    /** Còn thay đổi chưa lưu (đang chờ hẹn, đang lưu hoặc lưu lỗi). */
    pending: signature !== '' && signature !== sentSig,
    flush,
    schedule,
  };
}
