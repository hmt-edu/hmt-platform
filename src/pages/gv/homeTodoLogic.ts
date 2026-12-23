// GV2-04 «Việc cần làm»: gom các buổi máy chủ trả theo loại việc. Hàm thuần; số và nhãn do máy chủ tính (app.session_labels).
// R-V2-37: KHÔNG có dòng quá hạn; buổi quá hạn không vào dòng nào, xem ở Lịch dạy «Việc còn nợ».
import { cardTitle, dayChip } from './scheduleLogic';
import { NOT_EXPORTED_LABEL } from './scheduleListLogic';
import { endsAt, formatDeadline, startsAt, type MySession } from './todayLogic';

export type TodoRow = {
  key: string;
  title: string;
  /** Một đoạn cho mỗi buổi, ví dụ «Toán · L1 · Buổi 2 (3 em)». */
  parts: string[];
  count: number;
  to: string;
};

const dayMonth = (key: string) => `${key.slice(8, 10)}/${key.slice(5, 7)}`; // allow-number: cắt chuỗi yyyy-mm-dd
const has = (s: MySession, code: string) => s.labels?.some((l) => l.code === code) ?? false;

export function isPastDeadline(s: MySession, now: Date): boolean {
  if (has(s, 'QUA_HAN')) return true;
  return s.status_code === 'DA_CHOT' && new Date(s.deadline_at).getTime() <= now.getTime();
}

type Kind = {
  key: string;
  title: string;
  scope?: 'chua_xuat';
  /** Phần chữ trong ngoặc của buổi cần làm; null là buổi không thuộc loại này. */
  match: (s: MySession, now: Date) => string | null;
  /** Số đếm của dòng tính theo việc trong buổi (mặc định mỗi buổi là 1). */
  units?: (s: MySession) => number;
};

const left = (done?: number, total?: number) =>
  done === undefined || total === undefined ? 0 : Math.max(0, total - done);

const KINDS: Kind[] = [
  {
    key: 'review',
    title: 'Nhận xét học sinh cần bổ sung',
    match: (s, now) => {
      const n = left(s.progress?.review_done, s.progress?.review_total);
      return s.status_code === 'DA_CHOT' && endsAt(s).getTime() <= now.getTime() && n > 0
        ? `${n} em`
        : null;
    },
  },
  {
    key: 'attendance',
    title: 'Điểm danh chưa xong',
    match: (s, now) => {
      const n = left(s.progress?.attendance_done, s.progress?.attendance_total);
      return s.status_code === 'DA_CHOT' && startsAt(s).getTime() <= now.getTime() && n > 0
        ? `${n} em`
        : null;
    },
  },
  {
    key: 'homework',
    title: 'BTVN buổi trước cần chấm',
    // Số trên dòng là số BÀI còn phải chấm (artifact S01; thay ô «Bài tập cần chấm» đã bỏ, Chat 23:24 15/12), không phải số buổi.
    units: (s) => left(s.progress?.homework_done, s.progress?.homework_total),
    match: (s, now) => {
      if (s.progress?.homework_state !== 'CAN_CHAM') return null;
      const n = left(s.progress.homework_done, s.progress.homework_total);
      return s.status_code === 'DA_CHOT' && startsAt(s).getTime() <= now.getTime() && n > 0
        ? `${n} em`
        : null;
    },
  },
  {
    key: 'late-homework',
    title: 'BTVN treo (Nộp sau)',
    match: (s) => (has(s, 'BTVN_TREO') ? '' : null),
  },
  {
    key: 'class-report',
    title: 'Chưa xuất báo cáo lớp',
    scope: 'chua_xuat',
    match: (s) => (has(s, NOT_EXPORTED_LABEL) ? '' : null),
  },
  {
    key: 'mismatch',
    title: 'Lệch điểm danh',
    match: (s) => (has(s, 'LECH_DIEM_DANH') ? '' : null),
  },
];

const SHOWN_REPORT_PARTS = 2; // allow-number: số buổi nêu tên trong một dòng (hiển thị)

/**
 * Dòng chữ nhỏ của một việc. Riêng «Chưa xuất báo cáo lớp» nêu hai buổi rồi «+n buổi»: bấm dòng mở đúng góc nhìn
 * cùng tên, có đủ các buổi. Việc khác giữ đủ tên vì danh sách đích có thể không chứa hết.
 */
export function todoSummary(row: Pick<TodoRow, 'key' | 'parts'>): string {
  const rest = row.parts.length - SHOWN_REPORT_PARTS;
  if (row.key !== 'class-report' || rest <= 0) return row.parts.join(' · ');
  return `${row.parts.slice(0, SHOWN_REPORT_PARTS).join(' · ')} · +${rest} buổi`;
}

/** Một buổi thì mở thẳng buổi; nhiều buổi thì mở Lịch dạy kiểu Danh sách đúng góc nhìn. */
function target(kind: Kind, found: MySession[], now: Date): string {
  if (found.length === 1) return `/gv/buoi/${found[0]!.session_id}`;
  const ended = found.every(
    (s) => s.status_code === 'DA_CHOT' && endsAt(s).getTime() <= now.getTime(),
  );
  return `/gv/lich?kieu=ds&goc=${kind.scope ?? (ended ? 'no' : 'tuan')}`;
}

export function todoRows(sessions: MySession[], now: Date): TodoRow[] {
  const open = sessions.filter((s) => !isPastDeadline(s, now));
  return KINDS.flatMap((kind) => {
    const found = open.flatMap((s) => {
      const note = kind.match(s, now);
      return note === null ? [] : [{ s, note }];
    });
    if (found.length === 0) return [];
    return [
      {
        key: kind.key,
        title: kind.title,
        parts: found.map(({ s, note }) => {
          const due =
            kind.key === 'attendance' || kind.key === 'review'
              ? ` · ${formatDeadline(s.deadline_at, s.session_date)}`
              : '';
          return `${cardTitle(s)} · ${dayMonth(s.session_date)}${note ? ` (${note})` : ''}${due}`;
        }),
        count: kind.units
          ? found.reduce((sum, f) => sum + (kind.units?.(f.s) ?? 0), 0)
          : found.length,
        to: target(
          kind,
          found.map((f) => f.s),
          now,
        ),
      },
    ];
  });
}

export type TodoLeftover = { title: string; text: string; to: string };

/**
 * «Việc cần làm» không còn dòng nào: null là hết việc thật (khung GV2-04_xong_het_viec). Ngược lại trả câu đúng trạng thái,
 * vẫn không liệt kê buổi quá hạn (R-V2-37). `owed` là số buổi đã hết giờ chưa Done (chế độ CAN_LAM, không giới hạn số ngày).
 */
export function todoLeftover(
  sessions: MySession[],
  owed: { total: number; rows: MySession[] },
  now: Date,
): TodoLeftover | null {
  const late = sessions.filter(
    (s) => isPastDeadline(s, now) && KINDS.some((k) => k.match(s, now) !== null),
  );
  if (owed.total === 0 && late.length === 0) return null;
  const overdue = late.length > 0 || owed.rows.some((s) => isPastDeadline(s, now));
  const to =
    owed.total > 0
      ? '/gv/lich?kieu=ds&goc=no'
      : late.length === 1
        ? `/gv/buoi/${late[0]!.session_id}`
        : '/gv/lich?kieu=ds&goc=chua_xuat';
  return overdue
    ? { title: 'Còn việc quá hạn', text: 'Có buổi đã quá hạn mà việc chưa xong.', to }
    : { title: 'Còn buổi chưa hoàn tất', text: 'Có buổi đã hết giờ mà chưa Hoàn thành.', to };
}

/**
 * Banner «Hoàn tất buổi» (Gói 2, Chat duyệt 01/12): buổi của tôi (vai Giáo viên), Đã chốt, đã hết giờ, buổi thường (không
 * phải kiểm tra), điểm danh đã đủ mà chưa có nội dung buổi nên máy chủ chưa tự Done (R-GIO-06). Buổi quá hạn không nhắc ở
 * Trang chủ (R-V2-37). Chỉ để nhắc, luật Done vẫn ở máy chủ.
 */
export function needsContent(s: MySession, now: Date): boolean {
  const p = s.progress;
  if (!p || p.is_exam === true) return false;
  const marked =
    p.attendance_total !== undefined &&
    p.attendance_done !== undefined &&
    p.attendance_total > 0 &&
    p.attendance_done >= p.attendance_total;
  return (
    s.my_role === 'GIAO_VIEN' &&
    s.status_code === 'DA_CHOT' &&
    endsAt(s).getTime() <= now.getTime() &&
    marked &&
    !s.has_content &&
    !isPastDeadline(s, now)
  );
}

export type ContentReminder = {
  /** Câu đậm đầu banner; một buổi thì null, cả câu nằm ở `text`. */
  title: string | null;
  text: string;
  action: string;
  to: string;
};

/** «T2 30/11». */
const dayText = (key: string) => `${dayChip(key).weekday} ${dayMonth(key)}`;

export function contentReminder(
  sessions: MySession[],
  now: Date,
  todayKey: string,
): ContentReminder | null {
  const found = sessions.filter((s) => needsContent(s, now));
  const [first] = found;
  if (!first) return null;
  if (found.length === 1) {
    return {
      title: null,
      text:
        `${cardTitle(first)} · ${dayText(first.session_date)} đã điểm danh xong nhưng chưa có nội dung buổi ` +
        `nên chưa tự hoàn tất được, ${formatDeadline(first.deadline_at, todayKey)}.`,
      action: 'Nhập nội dung buổi',
      to: `/gv/buoi/${first.session_id}/noi-dung`,
    };
  }
  const names = found.map((s) => `${cardTitle(s)} · ${dayText(s.session_date)}`);
  const rest = names.length - SHOWN_REPORT_PARTS;
  return {
    title: `${found.length} buổi đã điểm danh xong nhưng chưa có nội dung buổi.`,
    text:
      rest > 0
        ? `${names.slice(0, SHOWN_REPORT_PARTS).join(' · ')} · +${rest} buổi`
        : names.join(' · '),
    action: 'Xem các buổi',
    to: '/gv/lich?kieu=ds&goc=no',
  };
}
