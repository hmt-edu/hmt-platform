// Bản nháp nội dung buổi, BTVN giao mới và nhận xét chung cả lớp, dùng chung màn GV-06 và màn Buổi dạy.
// Bấm Lưu mới ghi (QĐ-Đ18); hai người cùng sửa thì máy chủ từ chối và cho chọn bên được ghi (Q-243). Luật: R-V2-35, R-GV-21.
import { useLayoutEffect, useRef, useState } from 'react';
import { errorOf } from '../../lib/db';
import { useToast } from '../../ui/toastContext';
import { isRetryableCode } from './useAutoSave';
import {
  cleanLines,
  CONFLICT_CODE,
  conflictCells,
  initialLines,
  isContentEditable,
  homeworkModeBlocker,
  isDirty,
  saveBlocker,
  type HomeworkMode,
  type SessionOverview,
} from './sessionContent';
import { useSaveSessionContent } from './useSessionContent';

function snapshotOf(o: SessionOverview) {
  return {
    lines: o.lines,
    homework: o.homework_text,
    comment: o.class_comment ?? '',
    mode: o.homework_mode ?? null,
  };
}

export function useContentDraft(overview: SessionOverview, reload: () => void) {
  const toast = useToast();
  const save = useSaveSessionContent(overview.session_id);
  const [lines, setLines] = useState(() => initialLines(overview.lines));
  const [homework, setHomework] = useState(overview.homework_text ?? '');
  const [comment, setComment] = useState(overview.class_comment ?? '');
  const [mode, setModeState] = useState<HomeworkMode | null>(overview.homework_mode ?? null);
  const [saveError, setSaveError] = useState<{ code: string; message: string } | null>(null);
  const [tried, setTried] = useState(false);
  // Bản đã lưu mà bạn đang sửa trên đó (snap) và số phiên bản của nó (base). Máy chủ có bản mới hơn (người khác sửa):
  // chưa sửa gì thì tự lấy bản mới; đã sửa thì giữ bản nháp, chờ bạn chọn ở hộp xung đột (GV06_xung_dot).
  const [snap, setSnap] = useState(() => snapshotOf(overview));
  const [base, setBaseState] = useState(overview.content_version);
  // Bản sao đồng bộ của phiên bản gốc: tự lưu có thể gọi lần lưu kế tiếp trước khi React vẽ lại.
  const baseRef = useRef(base);
  useLayoutEffect(() => {
    baseRef.current = base;
  }, [base]);
  /** Đặt phiên bản gốc sau khi lưu (ngoài lúc vẽ): ghi cả bản sao đồng bộ. */
  const setBase = (version: number) => {
    baseRef.current = version;
    setBaseState(version);
  };
  const [conflictOpen, setConflictOpen] = useState(false);
  // Vừa bấm «Làm lại»: màn trống có chủ đích, chưa báo đỏ «cần ít nhất một dòng» cho tới khi gõ lại (Ra soát 03:55 15/12).
  const [justReset, setJustReset] = useState(false);
  const commentDirty = comment.trim() !== snap.comment.trim();
  const dirty = isDirty(snap, { lines, homework, mode }) || commentDirty;

  function adopt() {
    setBaseState(overview.content_version);
    setSnap(snapshotOf(overview));
    setLines(initialLines(overview.lines));
    setHomework(overview.homework_text ?? '');
    setComment(overview.class_comment ?? '');
    setModeState(overview.homework_mode ?? null);
  }
  /**
   * Tự lấy bản mới hơn khi bạn không có gì chưa lưu. Ô nào trên màn đã khớp bản mới (chỉ khác dòng trống, khoảng trắng đầu cuối) thì giữ
   * nguyên: dòng vừa bấm «Thêm dòng» chưa gõ không biến mất khi tự lưu xong (e2e gv-noi-dung:79, 19/12).
   */
  function catchUp() {
    const next = snapshotOf(overview);
    setBaseState(overview.content_version);
    setSnap(next);
    if (cleanLines(next.lines).join('\n') !== cleanLines(lines).join('\n'))
      setLines(initialLines(next.lines));
    if ((next.homework ?? '').trim() !== homework.trim()) setHomework(next.homework ?? '');
    if (next.comment.trim() !== comment.trim()) setComment(next.comment);
    setModeState(next.mode);
  }
  // Chỉ lấy bản có phiên bản LỚN hơn: ngay sau khi lưu, `overview` có thể còn là bản cũ trong bộ nhớ, lấy lại là mất chữ vừa lưu.
  if (overview.content_version > base && !dirty && !conflictOpen) catchUp();

  const blocker = saveBlocker(lines, overview.review_form);
  // Không sửa ô nhận xét chung thì không gửi, máy chủ giữ giá trị đang có: đó cũng là giá trị «của bạn».
  const keptComment = commentDirty ? comment : (overview.class_comment ?? '');
  // Đã lấy được bản của người kia (phiên bản máy chủ khác bản bạn đang sửa trên đó).
  const theirsLoaded = overview.content_version !== base;
  const cells = theirsLoaded
    ? conflictCells(
        { lines, homework, comment: keptComment },
        {
          lines: overview.lines,
          homework: overview.homework_text,
          comment: overview.class_comment ?? '',
        },
      )
    : [];

  /** Trả true khi đã ghi xong; false khi bị chặn, hỏng hoặc xung đột. */
  async function submit(expected?: number, quiet = false): Promise<boolean> {
    const version = expected ?? baseRef.current;
    setTried(true);
    if (blocker) return false;
    setSaveError(null);
    try {
      await save.mutateAsync({
        lines: cleanLines(lines),
        homework,
        homeworkMode: mode,
        version,
        ...(commentDirty ? { classComment: comment.trim() } : {}),
      });
      setTried(false);
      setConflictOpen(false);
      // Chữ gõ thêm trong lúc đang lưu thì giữ nguyên.
      setComment((current) => (current === comment ? keptComment : current));
      setSnap({ lines: cleanLines(lines), homework, comment: keptComment, mode });
      // Hàm lưu trả số dòng, không trả phiên bản. Máy chủ chỉ ghi khi phiên bản khớp rồi tăng 1 (chưa có dòng thì tạo với phiên bản 1),
      // nên phiên bản mới suy ra được; trước đây dùng nhầm số dòng làm phiên bản, lần lưu liền sau tự xung đột với chính mình.
      setBase(version === 0 ? 1 : version + 1);
      if (!quiet) toast({ tone: 'success', title: 'Đã lưu nội dung buổi' });
      return true;
    } catch (error) {
      const { code, message } = errorOf(error);
      setSaveError({ code, message });
      // Tự lưu gặp lỗi mạng: ném tiếp để tự lưu thử lại một lần (useAutoSave).
      if (quiet && isRetryableCode(code)) throw error;
      if (code === CONFLICT_CODE) {
        setConflictOpen(true);
        reload(); // lấy bản của người kia để hiện trong hộp; bản nháp của bạn vẫn giữ
      }
      return false;
    }
  }

  return {
    editable: isContentEditable(overview.status_code),
    lines,
    homework,
    comment,
    dirty,
    blocker,
    mode,
    modeBlocker: homeworkModeBlocker(mode, homework, overview.review_form),
    tried,
    saving: save.isPending,
    saveError,
    conflict: saveError?.code === CONFLICT_CODE,
    conflictOpen,
    setConflictOpen,
    theirsLoaded,
    cells,
    setHomework,
    /** Chọn Giao hoặc Không giao; Không giao thì xoá chữ BTVN (máy chủ không cho cả hai, HMT_BTVN_MAU_THUAN). */
    setMode(next: HomeworkMode) {
      setModeState(next);
      if (next === 'KHONG_GIAO') setHomework('');
    },
    setComment,
    /**
     * «↺ Làm lại» (artifact S06, Chat 03:47 15/12): xoá trên màn nội dung đã dạy, BTVN và lựa chọn Giao/Không giao để nhập lại.
     * Giữ nhận xét chung. Máy chủ không cho lưu buổi không có dòng nào (HMT_THIEU_NOI_DUNG), nên bản đã lưu chỉ bị thay khi đã có dòng mới.
     */
    reset() {
      setLines(initialLines([]));
      setHomework('');
      setModeState(null);
      setJustReset(true);
    },
    justReset,
    /** Có gì để làm lại: một dòng nội dung, chữ BTVN hoặc đã chọn Giao/Không giao. */
    hasInput: lines.some((line) => line.trim() !== '') || homework.trim() !== '' || mode !== null,
    setLine(index: number, value: string) {
      setJustReset(false);
      setLines((current) => current.map((line, i) => (i === index ? value : line)));
    },
    addLine: () => setLines((current) => [...current, '']),
    removeLine: (index: number) => setLines((current) => current.filter((_, i) => i !== index)),
    submit,
    /** «Giữ của tôi»: ghi bản của bạn lên trên bản vừa lấy. */
    keepMine() {
      setConflictOpen(false);
      void submit(overview.content_version);
    },
    /** «Lấy của người kia»: bỏ bản nháp, dùng bản máy chủ. */
    takeTheirs() {
      adopt();
      setSaveError(null);
      setConflictOpen(false);
    },
  };
}

export type ContentDraft = ReturnType<typeof useContentDraft>;
