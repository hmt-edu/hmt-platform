// GV2-07 «Xuất Excel»: tệp CSV (Excel mở được, có BOM tiếng Việt) của tab đang xem, tạo ngay trong trình duyệt từ đúng số máy chủ
// đã trả (không tính lại, không gửi đi đâu). «Xuất PDF» dùng hộp in của trình duyệt.
import { csvCell } from '../lead/csv';
import { hoursText } from './hoursLogic';
import {
  REPORT_TABS,
  STAGES,
  dayText,
  exportStatusText,
  lateAmountText,
  lateSessions,
  lateStagesText,
  pctText,
  scoreText,
  sessionText,
  slipsText,
  stageRatio,
  unexportedSessions,
  type ReportClass,
  type ReportSession,
  type ReportStudent,
  type ReportSummary,
  type ReportTab,
} from './reportLogic';

type Line = (string | number)[];

export type ExportData = {
  summary: ReportSummary;
  classes: ReportClass[];
  sessions: ReportSession[];
  students: ReportStudent[];
  /** Tổng số học sinh cần chú ý máy chủ đếm (có thể nhiều hơn số dòng đã tải). */
  studentTotal: number;
};

function hoursLines({ summary, classes }: ExportData): Line[] {
  const h = summary.hours;
  return [
    ['Lớp', 'Buổi Done', 'Giờ dạy', 'Dạy thay'],
    ...classes.map((c) => [c.class_code, c.sessions, hoursText(c.hours), c.substitute ?? '—']),
    ['Tổng', h.sessions, hoursText(h.hours), h.substitute ?? '—'],
  ];
}

function onTimeLines({ summary, sessions }: ExportData): Line[] {
  return [
    ['Khâu', 'Hạn', 'Đúng hạn', 'Tỷ lệ'],
    ...STAGES.map((st) => {
      const r = stageRatio(summary.on_time.stages[st.key]);
      return [st.label, st.due, r.total === 0 ? '—' : `${r.done}/${r.total}`, pctText(r.rate)];
    }),
    [],
    ['Buổi trễ hạn trong tháng'],
    ['Ngày', 'Buổi', 'Khâu trễ', 'Mức trễ'],
    ...lateSessions(sessions).map((s) => [
      dayText(s.session_date),
      sessionText(s),
      lateStagesText(s) || '—',
      lateAmountText(s.late_hours),
    ]),
  ];
}

function classLines({ classes }: ExportData): Line[] {
  return [
    ['Lớp', 'Chuyên cần', 'Làm BTVN', 'Điểm BTVN TB', 'Thái độ', 'Tiếp thu', 'Vận dụng'],
    ...classes.map((c) => [
      c.class_code,
      pctText(c.attendance.rate),
      pctText(c.homework.rate),
      scoreText(c.homework.avg_score),
      scoreText(c.review_avg.THAI_DO),
      scoreText(c.review_avg.TIEP_THU),
      scoreText(c.review_avg.VAN_DUNG),
    ]),
  ];
}

function studentLines({ students, studentTotal }: ExportData): Line[] {
  return [
    ['Học sinh', 'Lớp', 'Lý do'],
    ...students.map((s) => [s.full_name, s.class_code, s.attention.map((a) => a.text).join('; ')]),
    ...(studentTotal > students.length
      ? [[`Tệp chỉ gồm ${students.length}/${studentTotal} học sinh đang hiện`]]
      : []),
  ];
}

function reportLines({ classes, sessions }: ExportData): Line[] {
  return [
    ['Lớp', 'Báo cáo lớp đã xuất', 'Phiếu từng em đã xuất', 'Tình trạng'],
    ...classes.map((c) => [
      c.class_code,
      `${c.class_report.exported}/${c.class_report.sessions} buổi`,
      slipsText(c.class_report),
      exportStatusText(c.class_report),
    ]),
    [],
    ['Buổi chưa xuất báo cáo lớp'],
    ['Ngày', 'Buổi'],
    ...unexportedSessions(sessions).map((s) => [dayText(s.session_date), sessionText(s)]),
  ];
}

const BUILDERS: Record<ReportTab, (d: ExportData) => Line[]> = {
  'gio-day': hoursLines,
  'dung-han': onTimeLines,
  'lop-hoc': classLines,
  'hoc-sinh': studentLines,
  'xuat-bao-cao': reportLines,
};

/** Nội dung tệp: đầu tệp ghi tên tab, tháng, lớp, môn đang lọc; sau đó là các bảng của tab. */
export function reportCsv(tab: ReportTab, data: ExportData, filterNotes: string[]): string {
  const title = REPORT_TABS.find((t) => t.value === tab)?.label ?? '';
  const lines: Line[] = [
    [`Báo cáo: ${title}`],
    ...filterNotes.map((n) => [n]),
    [],
    ...BUILDERS[tab](data),
  ];
  // Ô «3/4» để nguyên thì Excel đổi thành ngày tháng: ghi thành chữ bằng dấu cách quanh dấu gạch chéo.
  const safe = (v: string | number) =>
    csvCell(typeof v === 'string' ? v.replace(/^(\d+)\/(\d+)$/, '$1 / $2') : v);
  return `\uFEFF${lines.map((l) => l.map(safe).join(',')).join('\r\n')}\r\n`;
}

export function reportFileName(tab: ReportTab, month: string): string {
  return `bao-cao-${tab}-${month.slice(0, 7)}.csv`; // allow-number: cắt chuỗi yyyy-mm
}

/** «Thứ Hai 30/11/2026 19:55» theo giờ Việt Nam (dòng «Dữ liệu đến» của khung). */
export function dataAsOfText(at: number): string {
  const parts = new Intl.DateTimeFormat('vi-VN', {
    timeZone: 'Asia/Ho_Chi_Minh',
    weekday: 'long',
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(new Date(at));
  const get = (type: Intl.DateTimeFormatPartTypes) =>
    parts.find((p) => p.type === type)?.value ?? '';
  return `${get('weekday')} ${get('day')}/${get('month')}/${get('year')} ${get('hour')}:${get('minute')}`;
}
