// GV2-02 Báo cáo lớp (khung GV2-02_bao_cao_lop, R-GV-22 anh chốt 30/11): LÕI dựng nội dung báo cáo lớp gửi nhóm Zalo, hàm thuần, không đụng DB hay giao diện.
// Dữ liệu từ app.session_export_data (migration 748). Thứ tự: logo, thông tin buổi, nội dung buổi, sĩ số có mặt, TB 3 nhóm cả lớp, nhận xét chung (R-GV-21),
// từng em (tên, điểm danh, Điểm TB nhận xét, 3 mức nhóm, lời nhắn; em vắng chỉ ghi trạng thái, R-GV-04), BTVN mới và hạn. Không in mã nội bộ ngoài mã lớp.
import { GROUP_LABEL, GROUP_ORDER } from './review';

export type ExportCriterion = {
  criterion_id: string;
  name: string;
  group_code: string;
  levels: string[] | null;
};
export type ExportStudent = {
  student_id: string;
  full_name: string;
  is_trial: boolean;
  attendance_code: string | null;
  attendance_name: string | null;
  present: boolean;
  comment: string | null;
  improvement: string | null;
  scores: Record<string, number> | null;
  group_avg: Record<string, number> | null;
  review_avg: number | null;
  prev_avg: number | null;
  prev_group_avg: Record<string, number> | null;
  prev_count: number | null;
  prev_homework: { status_code: string; status_name: string | null; score: number | null } | null;
};
export type SessionExportData = {
  session: {
    session_id: string;
    status_code: string;
    type_code: string | null;
    session_no: number | null;
    session_date: string;
    start_time: string;
    end_time: string;
    class_code: string;
    subject_name: string | null;
    teacher_name: string | null;
    assistant_name: string | null;
    content_lines: string[];
    class_comment: string | null;
    homework_text: string | null;
    next_session: { session_no: number | null; session_date: string; start_time: string } | null;
  };
  attendance: { present: number; total: number };
  criteria: ExportCriterion[];
  class_review: { groups: { group_code: string; avg: number | null }[]; avg: number | null };
  prev_homework: {
    session_id: string;
    session_no: number | null;
    session_date: string;
    homework_text: string;
  } | null;
  report_exported: {
    exported_at: string;
    exported_by_name: string | null;
    export_count: number;
  } | null;
  trend_window: number;
  students: ExportStudent[];
};

export type ReportInfo = { label: string; value: string };
export type ReportGroup = { label: string; value: string };
export type ReportStudent = {
  no: number;
  name: string;
  attendance: string;
  /** Em có mặt (Có mặt, Đi muộn): có điểm và lời nhắn. Em vắng chỉ ghi trạng thái. */
  present: boolean;
  average: string | null;
  groups: ReportGroup[];
  message: string | null;
};
export type ClassReport = {
  heading: string;
  title: string;
  info: ReportInfo[];
  attendance: string;
  contentLines: string[];
  classGroups: ReportGroup[];
  classComment: string | null;
  students: ReportStudent[];
  homework: string | null;
  homeworkDue: string | null;
  footer: string;
};

const WEEKDAYS = ['Chủ Nhật', 'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy'];
const SCORE = new Intl.NumberFormat('vi-VN', {
  minimumFractionDigits: 1,
  maximumFractionDigits: 1,
});
/** Nhãn ngắn của nhóm trên dòng từng em (khung GV2-02_bao_cao_lop). */
const GROUP_SHORT: Record<string, string> = {
  THAI_DO: 'Thái độ',
  TIEP_THU: 'Tiếp thu',
  VAN_DUNG: 'Vận dụng',
};

/** «Thứ Hai 30/11/2026» từ yyyy-mm-dd (không đổi múi giờ: ngày học là kiểu date). */
export function vnDayDate(iso: string): string {
  const [y, m, d] = iso.slice(0, 10).split('-').map(Number); // allow-number: cắt chuỗi yyyy-mm-dd
  const weekday = WEEKDAYS[new Date(Date.UTC(y!, m! - 1, d)).getUTCDay()];
  return `${weekday} ${iso.slice(8, 10)}/${iso.slice(5, 7)}/${iso.slice(0, 4)}`; // allow-number: cắt chuỗi yyyy-mm-dd
}

function hhmm(time: string): string {
  return time.slice(0, 5); // allow-number: cắt hh:mm:ss
}

/** Điểm thang 1–5 hiện một chữ số thập phân, dấu phẩy («3,9»). Chưa có thì «—». */
export function formatScore(value: number | null | undefined): string {
  return value === null || value === undefined ? '—' : SCORE.format(value);
}

function clean(text: string | null | undefined): string | null {
  const t = (text ?? '').trim();
  return t === '' ? null : t;
}

/** Nhóm theo thứ tự cố định Thái độ → Tiếp thu → Vận dụng, chỉ nhóm có tiêu chí đang bật ở buổi. */
function groupCodes(data: SessionExportData): string[] {
  const present = new Set(data.criteria.map((c) => c.group_code));
  const known = GROUP_ORDER.filter((g) => present.has(g));
  const extra = [...present].filter((g) => !GROUP_ORDER.includes(g));
  return [...known, ...extra];
}

/** «2/12/2026 22:50» theo giờ Việt Nam. */
function stamp(now: Date): string {
  const f = new Intl.DateTimeFormat('vi-VN', {
    timeZone: 'Asia/Ho_Chi_Minh',
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).formatToParts(now);
  const part = (t: string) => f.find((p) => p.type === t)?.value ?? '';
  return `${part('day')}/${part('month')}/${part('year')} ${part('hour')}:${part('minute')}`;
}

export function buildClassReport(data: SessionExportData, now: Date = new Date()): ClassReport {
  const s = data.session;
  const subject = s.subject_name ?? s.class_code;
  const lesson = s.session_no ? `Buổi ${s.session_no}` : 'Buổi học';
  const codes = groupCodes(data);
  const classAvg = new Map(data.class_review.groups.map((g) => [g.group_code, g.avg]));
  const info: ReportInfo[] = [
    { label: 'Lớp', value: s.class_code },
    ...(s.session_no ? [{ label: 'Buổi', value: String(s.session_no) }] : []),
    {
      label: 'Ngày',
      value: `${vnDayDate(s.session_date)}, ${hhmm(s.start_time)}–${hhmm(s.end_time)}`,
    },
    ...(s.teacher_name ? [{ label: 'Giáo viên', value: s.teacher_name }] : []),
  ];
  return {
    heading: 'Báo cáo lớp',
    title: `${subject} · ${lesson}`,
    info,
    attendance: `Có mặt ${data.attendance.present}/${data.attendance.total} em`,
    contentLines: s.content_lines.map((l) => l.trim()).filter((l) => l !== ''),
    classGroups: codes.map((g) => ({
      label: GROUP_LABEL[g] ?? g,
      value: formatScore(classAvg.get(g)),
    })),
    classComment: clean(s.class_comment),
    students: data.students.map((st, i) => ({
      no: i + 1,
      name: st.full_name,
      attendance: st.attendance_name ?? 'Chưa điểm danh',
      present: st.present,
      average: st.present ? formatScore(st.review_avg) : null,
      groups: st.present
        ? codes.map((g) => ({
            label: GROUP_SHORT[g] ?? GROUP_LABEL[g] ?? g,
            value: formatScore(st.group_avg?.[g]),
          }))
        : [],
      message: st.present ? clean(st.comment) : null,
    })),
    homework: clean(s.homework_text),
    homeworkDue: s.next_session ? vnDayDate(s.next_session.session_date) : null,
    footer: `Báo cáo xuất ngày ${stamp(now)}`,
  };
}

/** Tên tệp: bao-cao-lop_<mã lớp>_<yyyy-mm-dd>.<đuôi> (mã lớp là mã duy nhất được in). */
export function reportFileName(classCode: string, sessionDate: string, ext: 'png' | 'pdf'): string {
  const safe = classCode.replace(/[^A-Za-z0-9-]+/g, '-');
  return `bao-cao-lop_${safe}_${sessionDate.slice(0, 10)}.${ext}`; // allow-number: cắt chuỗi yyyy-mm-dd
}

/** Xuất được khi buổi Đã chốt hoặc Done và đã tới giờ bắt đầu (cùng điều kiện mark_class_report_exported, migration 731). */
/** Khoá react-query của app.session_export_data: lưu điểm danh, nhận xét, nội dung buổi thì làm mới khoá này. */
export function sessionExportKey(sessionId: string) {
  return ['gv-session-export', sessionId] as const;
}

/**
 * Nút «Xuất» chỉ bật khi dữ liệu xuất là bản mới nhất (RS-30-42 (6)): đang tải lại hoặc tải lại lỗi thì bộ nhớ đệm
 * còn số cũ, xuất lúc đó sẽ gửi phụ huynh dữ liệu cũ mà cờ «Đã xuất» vẫn ghi.
 */
export function canSubmitExport(state: {
  ready: boolean;
  busy: boolean;
  isFetching: boolean;
  isError: boolean;
}): boolean {
  return state.ready && !state.busy && !state.isFetching && !state.isError;
}

export function canExportReport(
  session: Pick<SessionExportData['session'], 'status_code' | 'session_date' | 'start_time'>,
  now: Date = new Date(),
): boolean {
  if (session.status_code !== 'DA_CHOT' && session.status_code !== 'DONE') return false;
  const start = new Date(
    `${session.session_date.slice(0, 10)}T${hhmm(session.start_time)}:00+07:00`,
  ); // allow-number: cắt chuỗi; giờ Việt Nam
  return start.getTime() <= now.getTime();
}
