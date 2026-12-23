// Logic thuần của thẻ tiến độ màn Buổi dạy (khung GV2-01, R-GV-19): mỗi việc một ô và việc còn thiếu.
// Ô «Báo cáo lớp» (R-GV-22) chưa có ở đây: chờ cờ buổi từ máy chủ.
import { formatDate, formatDateTime, formatTime } from '../../lib/format';
import type { SessionOverview } from './sessionContent';
import { buildSteps, type SessionStep } from './sessionSteps';

export type ProgressTone = 'success' | 'warning' | 'danger' | 'muted';

export type ProgressCard = {
  /** Biểu tượng riêng khi tông không có sẵn (đồng hồ của ô hạn chưa tới). */
  icon?: 'clock';
  key: SessionStep['key'] | 'deadline';
  label: string;
  value: string;
  note: string;
  tone: ProgressTone;
};

const LABEL: Record<SessionStep['key'], string> = {
  attendance: 'Điểm danh',
  content: 'Nội dung buổi',
  grading: 'Nhận xét',
  homework: 'BTVN buổi trước',
};

/** Số đã xong và tổng của một bước đếm theo em. */
function countOf(o: SessionOverview, key: 'attendance' | 'grading' | 'homework') {
  if (key === 'attendance') return [o.attendance_marked, o.attendance_total] as const;
  if (key === 'grading') return [o.grading_done, o.grading_present] as const;
  return [o.homework_done, o.homework_present] as const;
}

function stepCard(o: SessionOverview, step: SessionStep): ProgressCard {
  const label =
    step.key === 'grading' && step.title === 'Chấm điểm kiểm tra'
      ? 'Điểm kiểm tra'
      : LABEL[step.key];
  const base = { key: step.key, label };
  if (step.state === 'SKIP') {
    const note = step.key === 'content' ? 'Không bắt buộc' : 'Không áp dụng';
    return { ...base, value: '—', note, tone: 'muted' };
  }
  if (step.state === 'WAIT') return { ...base, value: '—', note: step.detail, tone: 'muted' };
  const done = step.state === 'DONE';
  if (step.key === 'content') {
    return done
      ? {
          ...base,
          value: o.content_lines > 0 ? `${o.content_lines} dòng` : 'Đã nhập',
          note: 'Đã nhập',
          tone: 'success',
        }
      : { ...base, value: 'Chưa nhập', note: 'Cần ít nhất 1 dòng', tone: 'warning' };
  }
  const [count, total] = countOf(o, step.key);
  // Buổi chưa có em nào trong danh sách: «0/0 · Còn 0 em» kèm cảnh báo là sai nghĩa.
  if (step.key === 'attendance' && total === 0)
    return { ...base, value: '—', note: 'Chưa có học sinh', tone: 'muted' };
  return {
    ...base,
    value: `${count}/${total}`,
    note: done ? 'Đã xong' : `Còn ${total - count} em`,
    tone: done ? 'success' : 'warning',
  };
}

/** Thời gian còn lại, làm tròn xuống tới phút: «7 giờ 50 phút», «45 phút». */
export function durationText(ms: number): string {
  const minutes = Math.floor(Math.abs(ms) / 60_000); // allow-number: số mili giây một phút
  const hours = Math.floor(minutes / 60); // allow-number: số phút một giờ
  const rest = minutes % 60; // allow-number: số phút một giờ
  return hours > 0 ? `${hours} giờ ${rest} phút` : `${rest} phút`;
}

function deadlineCard(o: SessionOverview, now: Date): ProgressCard {
  const base = { key: 'deadline' as const, label: 'Hạn hoàn tất' };
  const value = formatTime(o.deadline_at);
  if (o.status_code === 'DONE') {
    const stamp = o.completion;
    return {
      ...base,
      value,
      note: formatDateTime(o.deadline_at),
      tone: stamp ? (stamp.late ? 'danger' : 'success') : 'muted',
    };
  }
  const left = new Date(o.deadline_at).getTime() - now.getTime();
  if (left < 0) {
    return {
      ...base,
      value: 'Quá hạn',
      note: `Hạn ${value} · trễ ${durationText(left)}`,
      tone: 'danger',
    };
  }
  return {
    ...base,
    value,
    note: `${formatDate(o.deadline_at)} · còn ${durationText(left)}`,
    tone: 'muted',
    icon: 'clock',
  };
}

function isOverdue(o: SessionOverview, now: Date): boolean {
  return o.status_code === 'DA_CHOT' && now.getTime() > new Date(o.deadline_at).getTime();
}

export function progressCards(o: SessionOverview, now: Date): ProgressCard[] {
  const overdue = isOverdue(o, now);
  const steps = buildSteps(o).map((step) => {
    const card = stepCard(o, step);
    // Quá hạn (khung GV2-01_qua_han): việc còn thiếu chuyển sang đỏ.
    return overdue && card.tone === 'warning' ? { ...card, tone: 'danger' as const } : card;
  });
  return [...steps, deadlineCard(o, now)];
}

export type MissingNotice = {
  tone: 'warning' | 'danger';
  title: string;
  text: string;
  /** Em đầu tiên còn thiếu, để nút «Nhảy tới»; null khi chỉ thiếu việc chung của buổi. */
  jumpTo: string | null;
  /** Còn thiếu nội dung buổi (R-GIO-06), để nút «Nhập nội dung buổi». */
  needsContent: boolean;
};

/** Giờ kết thúc buổi (ngày học và giờ theo giờ Việt Nam). */
function endOf(o: SessionOverview): number {
  return new Date(`${o.session_date}T${o.end_time.slice(0, 5)}:00+07:00`).getTime();
}

/** Buổi đã hết giờ học. */
export function hasEnded(o: SessionOverview, now: Date): boolean {
  return now.getTime() >= endOf(o);
}

/** Dải «Còn thiếu» (R-GV-15, R-GV-19): chỉ buổi Đã chốt, đã hết giờ, còn thiếu việc. */
export function missingNotice(
  o: SessionOverview,
  now: Date,
  /** Tham số session_done_requires_review; chưa đọc được thì null (giữ câu chung). */
  requiresReview: boolean | null = null,
): MissingNotice | null {
  const missing = missingWork(o);
  if (o.status_code !== 'DA_CHOT' || !hasEnded(o, now) || missing.length === 0) return null;
  const jumpTo = o.grading_missing[0] ?? o.homework_missing[0] ?? null;
  const needsContent = buildSteps(o).some(
    (step) => step.key === 'content' && (step.state === 'TODO' || step.state === 'DOING'),
  );
  const list = `Còn thiếu: ${missing.join(', ')}.`;
  const rule = requiresReview === false ? doneWithoutReview(o) : null;
  if (isOverdue(o, now)) {
    const late = durationText(now.getTime() - new Date(o.deadline_at).getTime());
    const then = rule
      ? rule.text('Buổi vẫn tự hoàn tất và ghi Trễ hạn')
      : 'Làm đủ thì buổi vẫn tự hoàn tất và ghi Trễ hạn.';
    return {
      tone: 'danger',
      title: `Quá hạn hoàn tất ${late}.`,
      text: `${list} ${then}`,
      jumpTo,
      needsContent,
    };
  }
  return {
    tone: 'warning',
    title: list,
    text: rule
      ? `${rule.text('Buổi tự hoàn tất')} Hạn ${formatDateTime(o.deadline_at)}.`
      : `Buổi tự hoàn tất khi đủ việc, hạn ${formatDateTime(o.deadline_at)}.`,
    jumpTo,
    needsContent,
  };
}

/**
 * Tham số tắt (E-30-30): chỉ điểm danh và nội dung buổi chặn việc hoàn tất, nhận xét và BTVN không chặn; buổi Done thì
 * giáo viên không chấm thêm được. Câu phải nói đúng như vậy để không ai nhập nội dung trước khi chấm xong.
 */
function doneWithoutReview(o: SessionOverview) {
  const open = buildSteps(o).filter((step) => step.state === 'TODO' || step.state === 'DOING');
  const blocking = open.some((step) => step.key === 'attendance' || step.key === 'content');
  const optional = open.some((step) => step.key === 'grading' || step.key === 'homework');
  return {
    text(lead: string): string {
      // Đủ hai việc bắt buộc mà vẫn chưa Done: máy chủ biết lý do (ví dụ điểm danh chưa khớp vận hành).
      if (!blocking) return o.pending_reason ?? 'Nhận xét, BTVN không chặn việc hoàn tất buổi.';
      const first = `${lead} ngay khi đủ điểm danh (khớp vận hành) và nội dung buổi.`;
      return optional
        ? `${first} Chấm xong nhận xét, BTVN trước đó: buổi Hoàn thành rồi thì không chấm được nữa.`
        : first;
    },
  };
}

/** Việc còn thiếu để nối vào «Còn thiếu: …»; rỗng khi đã đủ hoặc chưa tới lúc làm. */
export function missingWork(o: SessionOverview): string[] {
  return buildSteps(o)
    .filter((step) => step.state === 'TODO' || step.state === 'DOING')
    .map((step) => {
      const name = LABEL[step.key].replace(/^./, (c) => c.toLowerCase());
      const label = step.key === 'homework' ? LABEL.homework : name;
      if (step.key === 'content') return label;
      const [count, total] = countOf(o, step.key);
      return `${label} ${total - count} em`;
    });
}
