// Tự lưu của cổng Giáo viên (Chat chốt 08/12 23:51, anh giao 23:49): bấm (điểm danh, mức tiêu chí, trạng thái và điểm BTVN) thì lưu ngay;
// ô chữ lưu khi rời ô và sau khoảng 1,5 giây ngừng gõ. Mỗi lúc chỉ một lần gọi; thay đổi trong lúc đang lưu được gửi ở lần kế tiếp.
// `signature` là chữ ký của phần chưa lưu ('' khi không còn gì): lần lưu chỉ chạy khi chữ ký khác lần vừa gửi thành công,
// nên trong lúc chờ tải lại dữ liệu sau khi lưu không gửi trùng.
import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import { errorOf } from '../../lib/db';

/** Chờ sau lần gõ cuối rồi mới lưu ô chữ (Chat 08/12 23:51: khoảng 1,5 giây; hiển thị, không phải số nghiệp vụ). */
export const TEXT_SAVE_DELAY_MS = 1500; // allow-number: thời gian chờ ngừng gõ trước khi tự lưu

/** Lỗi mạng hoặc lỗi chung (không phải lỗi nghiệp vụ có mã riêng): tự thử lại một lần sau khoảng này (Chat 09/12 02:48; hiển thị, không phải số nghiệp vụ). */
export const AUTO_SAVE_RETRY_MS = 3000; // allow-number: chờ trước khi tự thử lại một lần khi lỗi mạng

/** Mã lỗi không mang nghĩa nghiệp vụ (mạng rớt, lỗi chung): đáng tự thử lại. Lỗi nghiệp vụ (xung đột, buổi đã Hoàn thành…) thì không. */
const RETRYABLE_CODES = new Set(['HMT_MANG', 'HMT_LOI']);
export function isRetryableCode(code: string): boolean {
  return RETRYABLE_CODES.has(code);
}

/** Phần lưu đã báo lỗi ngay trên màn (xung đột, thiếu dòng…): lỗi nghiệp vụ, không tự thử lại. */
export const SHOWN_ON_SCREEN_CODE = 'HMT_XEM_TREN_MAN';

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
  // Chữ ký đang gửi: rời trang lúc đang lưu mà không có gì mới thì không hỏi; có phần gõ thêm (chờ lần kế) thì vẫn hỏi.
  const [inFlightSig, setInFlightSig] = useState<string | null>(null);
  const retried = useRef(false);
  const latest = useRef({ signature, run, enabled });
  useLayoutEffect(() => {
    latest.current = { signature, run, enabled };
  });
  const sent = useRef('');
  const busy = useRef(false);
  // Lần lưu đang chạy: settle() chờ nó xong (flush khi đang lưu chỉ hẹn lần sau rồi trả true ngay).
  const inflight = useRef<Promise<boolean> | null>(null);
  const again = useRef(false);
  const timer = useRef<number | null>(null);

  // Có thay đổi mới trong lúc đang lưu: KHÔNG gửi tiếp ngay trong cùng vòng (hàm lưu, bản nháp, số phiên bản còn là của lần vẽ cũ,
  // ví dụ nội dung buổi gửi lại phiên bản cũ thành xung đột với chính mình). Tăng `rerun` để React vẽ lại xong rồi effect mới lưu tiếp.
  const [rerun, setRerun] = useState(0);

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
    const { signature: sig, run: save, enabled: on } = latest.current;
    if (!on || sig === '' || sig === sent.current) return true;
    busy.current = true;
    again.current = false;
    setInFlightSig(sig);
    setStatus({ state: 'saving' });
    const running = (async (): Promise<boolean> => {
      try {
        await save();
        sent.current = sig;
        setSentSig(sig);
        retried.current = false;
        setStatus({ state: 'saved', at: new Date() });
        return true;
      } catch (error) {
        sent.current = '';
        setSentSig('');
        const { code, message } = errorOf(error);
        setStatus({ state: 'error', message });
        // Lỗi mạng: tự thử lại MỘT lần; vẫn lỗi thì để người dùng bấm «Thử lại» (dữ liệu vẫn trên màn).
        if (isRetryableCode(code) && !retried.current) {
          retried.current = true;
          if (timer.current !== null) window.clearTimeout(timer.current);
          // Hẹn qua `rerun` để lần thử lại dùng hàm lưu của lần vẽ mới nhất.
          timer.current = window.setTimeout(() => setRerun((n) => n + 1), AUTO_SAVE_RETRY_MS);
        }
        return false;
      } finally {
        busy.current = false;
        inflight.current = null;
        setInFlightSig(null);
        if (again.current) {
          again.current = false;
          setRerun((n) => n + 1);
        }
      }
    })();
    inflight.current = running;
    return running;
  }, []);

  /**
   * Lưu XONG mọi thứ rồi mới trả về: chờ lần đang lưu (nếu có), đợi React vẽ lại (hàm lưu, số phiên bản mới), rồi lưu nốt phần còn lại.
   * Dùng trước khi chốt buổi: flush() lúc đang lưu trả true ngay, nên chốt buổi có thể chạy trước khi phần vừa đổi
   * (chọn «Không giao BTVN» rồi bấm ngay «Tiếp theo») vào DB, buổi không thành Hoàn thành (e2e gv-hoan-tat:288 trượt ở #1393, 15/12).
   */
  const settle = useCallback(async (): Promise<boolean> => {
    for (let round = 0; round < SETTLE_ROUNDS; round += 1) {
      const running = inflight.current;
      if (running) {
        if (!(await running)) return false;
        await nextRender();
        continue;
      }
      const { signature: sig, enabled: on } = latest.current;
      if (!on || sig === '' || sig === sent.current) return true;
      if (!(await flush())) return false;
    }
    return false;
  }, [flush]);

  useEffect(() => {
    if (rerun > 0) void flush();
  }, [rerun, flush]);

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
    /** Đang lưu đúng bản trên màn, không có gì gõ thêm: rời trang lúc này không mất gì (khỏi hỏi). */
    onlySaving: inFlightSig !== null && signature === inFlightSig,
    flush,
    settle,
    schedule,
  };
}

/** Số vòng tối đa của settle(): mỗi vòng một lần lưu; không ai đổi gì thêm thì xong trong một, hai vòng. */
const SETTLE_ROUNDS = 5; // allow-number: giới hạn vòng lặp kỹ thuật, không phải số nghiệp vụ

/** Nhường một nhịp để React vẽ lại sau lần lưu (hàm lưu và bản nháp mới nhất vào `latest`). */
function nextRender(): Promise<void> {
  return new Promise((resolve) => window.setTimeout(resolve, 0));
}
