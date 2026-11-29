// Logic thuần của thẻ tiến độ màn Buổi dạy (khung GV2-01, R-GV-19): mỗi việc một ô và việc còn thiếu.
// Ô «Báo cáo lớp» (R-GV-22) chưa có ở đây: chờ cờ buổi từ máy chủ.
import { formatDate, formatDateTime, formatTime } from '../../lib/format';
import type { SessionOverview } from './sessionContent';
import { buildSteps, type SessionStep } from './sessionSteps';

export type ProgressTone = 'success' | 'warning' | 'danger' | 'muted';

export type ProgressCard = {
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
  if (step.state === 'SKIP') return { ...base, value: '—', note: 'Không áp dụng', tone: 'muted' };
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
  return {
    ...base,
    value,
    note: `${formatDate(o.deadline_at)} · ${left >= 0 ? 'còn' : 'quá hạn'} ${durationText(left)}`,
    tone: left >= 0 ? 'muted' : 'danger',
  };
}

export function progressCards(o: SessionOverview, now: Date): ProgressCard[] {
  return [...buildSteps(o).map((step) => stepCard(o, step)), deadlineCard(o, now)];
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
