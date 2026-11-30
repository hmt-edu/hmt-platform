// GV2-02 Phiếu từng em (khung GV2-02_phieu_em ảnh 1080px, GV2-02_phieu_a4_t1 A4 một trang): LÕI dựng nội dung phiếu cho phụ huynh một em, hàm thuần.
// Luật R-GV-22: logo HMT, tên, lớp, buổi, ngày, giáo viên, điểm danh, biểu đồ radar, các tiêu chí kèm mô tả mức, BTVN buổi trước, lời nhắn, BTVN mới.
// R-GV-22 KHÔNG liệt kê «TB nhóm», «Điểm TB» (khung có): mặc định không in (SHOW_AVERAGES), chờ anh chốt; bật thì chỉ đổi cờ này, không đổi DB.
// Dữ liệu từ app.session_export_data (migration 748). Em vắng không có phiếu (R-GV-04). Không in mã nội bộ ngoài mã lớp.
import { GROUP_LABEL } from './review';
import { formatScore, vnDayDate, type ExportStudent, type SessionExportData } from './classReport';

/** Cờ giao diện: in TB nhóm, Điểm TB trên phiếu em (R-GV-22 chưa có; Chat hỏi anh 30/11). */
export const SHOW_AVERAGES = false;
/** Thang điểm BTVN 1 đến 5 (ràng buộc cột homework_result.score, migration 121). */
const HOMEWORK_MAX = 5; // allow-number: thang điểm BTVN cố định 1–5 trong DB
const GROUP_SHORT: Record<string, string> = {
  THAI_DO: 'Thái độ',
  TIEP_THU: 'Tiếp thu',
  VAN_DUNG: 'Vận dụng',
};

export type CardCriterion = { name: string; level: string };
export type CardGroup = { label: string; average: string | null; criteria: CardCriterion[] };
export type CardRadar = {
  axes: string[];
  current: (number | null)[];
  previous: (number | null)[] | null;
  previousLabel: string;
};
export type StudentCard = {
  heading: string;
  name: string;
  info: { label: string; value: string }[];
  attendance: string;
  prevHomework: string | null;
  contentLines: string[];
  groups: CardGroup[];
  radar: CardRadar | null;
  compareTitle: string;
  average: string | null;
  previousAverage: string | null;
  message: string | null;
  homework: string | null;
  homeworkDue: string | null;
  footer: string;
};

function clean(text: string | null | undefined): string | null {
  const t = (text ?? '').trim();
  return t === '' ? null : t;
}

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

/** «BTVN buổi trước: Đã chấm, 5/5». Buổi trước không giao bài hoặc chưa có kết quả thì null. */
function prevHomeworkText(data: SessionExportData, st: ExportStudent): string | null {
  if (!data.prev_homework || !st.prev_homework) return null;
  const name = st.prev_homework.status_name ?? st.prev_homework.status_code;
  const score = st.prev_homework.score;
  return `BTVN buổi trước: ${name}${score !== null ? `, ${score}/${HOMEWORK_MAX}` : ''}`;
}

/** Nhóm theo thứ tự tiêu chí của buổi (đã sắp ở DB). */
function groupOrder(data: SessionExportData): string[] {
  const out: string[] = [];
  for (const c of data.criteria) if (!out.includes(c.group_code)) out.push(c.group_code);
  return out;
}

/** Phiếu của một em; em vắng hoặc không có trong buổi thì null (R-GV-04). */
export function buildStudentCard(
  data: SessionExportData,
  studentId: string,
  now: Date = new Date(),
  showAverages = SHOW_AVERAGES,
): StudentCard | null {
  const st = data.students.find((x) => x.student_id === studentId);
  if (!st || !st.present) return null;
  const s = data.session;
  const hhmm = (t: string) => t.slice(0, 5); // allow-number: cắt hh:mm:ss
  const order = groupOrder(data);
  const groups: CardGroup[] = order.map((g) => ({
    label: GROUP_LABEL[g] ?? g,
    average: showAverages ? formatScore(st.group_avg?.[g]) : null,
    criteria: data.criteria
      .filter((c) => c.group_code === g)
      .map((c) => {
        const score = st.scores?.[c.criterion_id];
        const desc = score ? clean(c.levels?.[score - 1]) : null;
        return { name: c.name, level: score ? `Mức ${score}${desc ? `: ${desc}` : ''}` : '—' };
      }),
  }));
  const current = order.map((g) => st.group_avg?.[g] ?? null);
  const hasPrev = (st.prev_count ?? 0) > 0;
  const radar: CardRadar | null =
    order.length >= 3 && current.some((v) => v !== null) // allow-number: radar cần ít nhất 3 trục
      ? {
          axes: order.map((g) => GROUP_SHORT[g] ?? GROUP_LABEL[g] ?? g),
          current,
          previous: hasPrev ? order.map((g) => st.prev_group_avg?.[g] ?? null) : null,
          previousLabel: `TB ${st.prev_count ?? 0} buổi trước`,
        }
      : null;
  return {
    heading: 'Phiếu nhận xét buổi học',
    name: st.full_name,
    info: [
      { label: 'Lớp', value: s.class_code },
      ...(s.session_no ? [{ label: 'Buổi', value: String(s.session_no) }] : []),
      {
        label: 'Ngày',
        value: `${vnDayDate(s.session_date)}, ${hhmm(s.start_time)}–${hhmm(s.end_time)}`,
      },
      ...(s.teacher_name ? [{ label: 'Giáo viên', value: s.teacher_name }] : []),
    ],
    attendance: st.attendance_name ?? '',
    prevHomework: prevHomeworkText(data, st),
    contentLines: s.content_lines.map((l) => l.trim()).filter((l) => l !== ''),
    groups,
    radar,
    compareTitle: `So với ${data.trend_window} buổi trước`,
    average: showAverages ? formatScore(st.review_avg) : null,
    previousAverage: showAverages && hasPrev ? formatScore(st.prev_avg) : null,
    message: clean(st.comment),
    homework: clean(s.homework_text),
    homeworkDue: s.next_session ? vnDayDate(s.next_session.session_date) : null,
    footer: `Phiếu xuất ngày ${stamp(now)}`,
  };
}

/** Điểm radar trên vòng tròn bán kính r: trục i trong n trục, bắt đầu từ đỉnh, theo chiều kim đồng hồ; giá trị 0..5 (thang nhận xét). */
export function radarPoint(
  i: number,
  n: number,
  value: number,
  r: number,
  scale: number,
): [number, number] {
  const angle = -Math.PI / 2 + (2 * Math.PI * i) / n;
  const k = (Math.max(0, Math.min(value, scale)) / scale) * r;
  return [Math.cos(angle) * k, Math.sin(angle) * k];
}
