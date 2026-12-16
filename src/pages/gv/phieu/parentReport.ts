// Màn «Gửi phụ huynh» (bước 6 của buổi dạy, artifact PH00 anh Trường duyệt 15/12): LÕI dựng nội dung ba mẫu phiếu từ dữ liệu buổi, hàm thuần.
// Mẫu: Phiếu nhận xét học tập (buổi thường), Kết quả kiểm tra (buổi kiểm tra), Báo cáo buổi học của lớp (dùng chung).
// Luật: R-GV-04 (em vắng không có phiếu), R-GV-11 + mig 819 (ô chưa đánh giá là chip xám, không in 0; dữ liệu cũ CHUA_DU_CAN_CU in «Chưa đủ căn cứ»),
// R-GV-12 (BTVN «Không làm» in đúng trạng thái, không in 0), R-GV-21 (nhận xét chung cả lớp không bắt buộc: trống thì ẩn khối),
// R-V2-39 (lời nhắn là chữ giáo viên). Tiêu chí và câu mô tả mức lấy từ bộ đã chụp của buổi (session_review_criterion, mig 810), không lấy bản hiện hành.
// Số thập phân dấu phẩy (4,2). Không tính điểm ở đây: TB, cao nhất đều do máy chủ trả.
import { GROUP_LABEL, GROUP_ORDER, LEVELS, type CellState } from '../review';
import type { SessionExportData, ExportStudent } from '../classReport';

const TOP_LEVEL = LEVELS[LEVELS.length - 1] ?? 0;

export type ParentCell = { state: CellState; score: number | null };
export type ParentStudent = ExportStudent & {
  /** Mọi ô của em ở tiêu chí đang bật (đủ 4 trạng thái); em vắng null. Thiếu thì coi ô có trong `scores` là đã đánh giá. */
  cells?: Record<string, ParentCell> | null;
  /** Buổi kiểm tra: tổng điểm đã chấm; chưa chấm null. */
  exam_total?: number | null;
  /** Mig 886: nhãn xếp loại do máy chủ tính theo ngưỡng tham số (không tính ở trình duyệt); chưa có điểm thì null. */
  exam_label?: string | null;
  homework_label?: string | null;
};
export type ParentExam = {
  scope_text: string | null;
  /** Buổi kiểm tra chưa đặt cấu hình: null. */
  max_score: number | null;
  class_avg: number | null;
  class_max: number | null;
};
export type ParentReportData = Omit<SessionExportData, 'students' | 'session' | 'class_review'> & {
  session: SessionExportData['session'] & { branch_name?: string | null; review_form?: string };
  /** Mig 886: mỗi nhóm có thêm nhãn xếp loại TB (thang 1–5). */
  class_review: {
    groups: { group_code: string; avg: number | null; label?: string | null }[];
    avg: number | null;
  };
  students: ParentStudent[];
  exam?: ParentExam | null;
  exported_student_ids?: string[];
};

/** Phần đầu chung của ba mẫu: chip buổi, bốn thẻ thông tin, nội dung buổi. */
export type PhieuHead = {
  chip: string;
  classCode: string;
  branchName: string;
  teacherName: string;
  contentTitle: string;
  contentLines: string[];
};
export type PhieuRow = {
  criterionId: string;
  name: string;
  /** Câu mô tả đúng mức đã chọn (bộ đã chụp của buổi); ô chưa có mức thì null. */
  desc: string | null;
  score: number | null;
  /** Ô không có mức: chữ trên chip xám. */
  chip: string | null;
};
export type PhieuGroup = { code: string; label: string; rows: PhieuRow[] };
export type PrevHomework = {
  status: string;
  score: string | null;
  done: boolean;
  /** Nhãn xếp loại điểm BTVN («Tốt», «Khá»…), máy chủ tính (mig 886). */
  label: string | null;
};
export type PhieuNhanXetData = {
  kind: 'THUONG';
  head: PhieuHead;
  studentName: string;
  attendance: string;
  groups: PhieuGroup[];
  prevHomework: PrevHomework | null;
  nextHomework: string | null;
  message: string | null;
};
export type KetQuaKiemTraData = {
  kind: 'KIEM_TRA';
  head: PhieuHead;
  studentName: string;
  attendance: string;
  scopeTitle: string;
  scopeText: string | null;
  total: string | null;
  /** Thang điểm; chưa đặt cấu hình thì null (không in «/ thang»). */
  max: string | null;
  classAvg: string | null;
  classMax: string | null;
  /** Xếp loại của em (mig 886); chưa chấm, chưa đặt thang thì null. */
  rank: string | null;
  message: string | null;
};
export type PhieuEm = PhieuNhanXetData | KetQuaKiemTraData;
export type LopGroup = {
  code: string;
  label: string;
  avg: string;
  percent: number;
  /** Xếp loại TB của nhóm (mig 886). */
  rank: string | null;
};
export type BaoCaoLopData = {
  head: PhieuHead;
  attendance: string;
  groups: LopGroup[];
  nextHomework: string | null;
  classComment: string | null;
};

const ONE_DECIMAL = new Intl.NumberFormat('vi-VN', {
  minimumFractionDigits: 1,
  maximumFractionDigits: 1,
});
const UP_TO_TWO = new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 2 });

/** «4,2», «9,0»: một chữ số thập phân, dấu phẩy. */
export function oneDecimal(value: number): string {
  return ONE_DECIMAL.format(value);
}

function clean(text: string | null | undefined): string | null {
  const t = (text ?? '').trim();
  return t === '' ? null : t;
}

function pad2(n: number): string {
  return String(n).padStart(2, '0');
}

/** yyyy-mm-dd → dd/mm/yyyy. */
export function vnDate(iso: string): string {
  return `${iso.slice(8, 10)}/${iso.slice(5, 7)}/${iso.slice(0, 4)}`; // allow-number: cắt chuỗi yyyy-mm-dd
}

export function isExamData(data: ParentReportData): boolean {
  return data.exam !== undefined && data.exam !== null;
}

export function buildHead(data: ParentReportData): PhieuHead {
  const s = data.session;
  const date = vnDate(s.session_date);
  const no = s.session_no !== null ? `Buổi ${pad2(s.session_no)}` : 'Buổi học';
  return {
    chip: `${no.toUpperCase()} · ${date}`,
    classCode: s.class_code,
    branchName: s.branch_name ?? '',
    teacherName: s.teacher_name ?? '',
    contentTitle: `Nội dung buổi học • ${no} (${date})`,
    contentLines: s.content_lines.map((l) => l.trim()).filter((l) => l !== ''),
  };
}

function cellOf(student: ParentStudent, criterionId: string): ParentCell {
  const cell = student.cells?.[criterionId];
  if (cell) return cell;
  const score = student.scores?.[criterionId];
  return score === undefined || score === null
    ? { state: 'CHUA_DANH_GIA', score: null }
    : { state: 'DA_DANH_GIA', score };
}

const CHIP: Record<CellState, string | null> = {
  DA_DANH_GIA: null,
  CHUA_DANH_GIA: 'Chưa đánh giá',
  CHUA_DU_CAN_CU: 'Chưa đủ căn cứ',
  KHONG_AP_DUNG: 'Không áp dụng',
};

/** Tiêu chí mà mọi em có mặt đều «Không áp dụng»: coi là không áp dụng cả buổi, ẩn dòng trên mọi phiếu. */
export function hiddenCriteria(data: ParentReportData): Set<string> {
  const present = data.students.filter((st) => st.present);
  const hidden = new Set<string>();
  if (present.length === 0) return hidden;
  for (const c of data.criteria) {
    if (present.every((st) => cellOf(st, c.criterion_id).state === 'KHONG_AP_DUNG'))
      hidden.add(c.criterion_id);
  }
  return hidden;
}

function rowOf(c: SessionExportData['criteria'][number], cell: ParentCell): PhieuRow {
  const rated = cell.state === 'DA_DANH_GIA' && cell.score !== null;
  return {
    criterionId: c.criterion_id,
    name: c.name,
    desc: rated && cell.score !== null ? (c.levels?.[cell.score - 1] ?? null) : null,
    score: rated ? cell.score : null,
    chip: rated ? null : (CHIP[cell.state] ?? CHIP.CHUA_DANH_GIA),
  };
}

function prevHomeworkOf(student: ParentStudent, maxScore: number | null): PrevHomework | null {
  const hw = student.prev_homework;
  if (!hw) return null;
  // R-GV-12: điểm chỉ in khi có điểm; «Không làm», «Không áp dụng» in đúng trạng thái, không in 0.
  const score =
    hw.score !== null && hw.score !== undefined
      ? maxScore !== null
        ? `${UP_TO_TWO.format(hw.score)}/${UP_TO_TWO.format(maxScore)}`
        : UP_TO_TWO.format(hw.score)
      : null;
  return {
    status: hw.status_name ?? hw.status_code,
    score,
    done: hw.status_code === 'DA_CHAM',
    label: score === null ? null : (student.homework_label ?? null),
  };
}

/** Phiếu một em; em vắng (R-GV-04) không có phiếu. `homeworkMax`: thang BTVN (tham số mig 875), chưa đọc được thì null. */
export function buildStudentCard(
  data: ParentReportData,
  student: ParentStudent,
  homeworkMax: number | null,
): PhieuEm | null {
  if (!student.present) return null;
  const head = buildHead(data);
  const attendance = student.attendance_name ?? '';
  const message = clean(student.comment);
  if (data.exam) {
    const max = data.exam.max_score;
    const total = student.exam_total ?? null;
    const maxText = max === null ? null : UP_TO_TWO.format(max);
    return {
      kind: 'KIEM_TRA',
      head,
      studentName: student.full_name,
      attendance,
      scopeTitle: maxText ? `Kiểm tra • Thang điểm ${maxText}` : 'Kiểm tra',
      scopeText: clean(data.exam.scope_text),
      total: total === null ? null : oneDecimal(total),
      max: maxText,
      classAvg: data.exam.class_avg === null ? null : oneDecimal(data.exam.class_avg),
      classMax: data.exam.class_max === null ? null : oneDecimal(data.exam.class_max),
      rank: total === null ? null : (student.exam_label ?? null),
      message,
    };
  }
  const hidden = hiddenCriteria(data);
  const groups: PhieuGroup[] = [];
  for (const code of GROUP_ORDER) {
    const rows = data.criteria
      .filter((c) => c.group_code === code && !hidden.has(c.criterion_id))
      .map((c) => rowOf(c, cellOf(student, c.criterion_id)));
    if (rows.length > 0) groups.push({ code, label: GROUP_LABEL[code] ?? code, rows });
  }
  return {
    kind: 'THUONG',
    head,
    studentName: student.full_name,
    attendance,
    groups,
    prevHomework: prevHomeworkOf(student, homeworkMax),
    nextHomework: clean(data.session.homework_text),
    message,
  };
}

/** Báo cáo buổi học của lớp: TB 3 nhóm (thang 1–5, máy chủ tính), Có mặt x/y, BTVN buổi tới, nhận xét chung (trống thì ẩn). */
export function buildClassCard(data: ParentReportData): BaoCaoLopData {
  const groups: LopGroup[] = [];
  for (const code of GROUP_ORDER) {
    const g = data.class_review.groups.find((x) => x.group_code === code);
    if (!g || g.avg === null) continue;
    const percent = TOP_LEVEL > 0 ? Math.round((g.avg / TOP_LEVEL) * 100) : 0; // allow-number: đổi ra phần trăm
    groups.push({
      code,
      label: GROUP_LABEL[code] ?? code,
      avg: oneDecimal(g.avg),
      percent,
      rank: g.label ?? null,
    });
  }
  return {
    head: buildHead(data),
    attendance: `Có mặt ${data.attendance.present}/${data.attendance.total}`,
    groups,
    nextHomework: clean(data.session.homework_text),
    classComment: clean(data.session.class_comment),
  };
}

/** Bỏ dấu tiếng Việt, khoảng trắng thành gạch nối: «Phan Bảo Ngọc» → «Phan-Bao-Ngoc». */
export function fold(text: string): string {
  return text
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'D')
    .replace(/[^A-Za-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
}

function dashDate(iso: string): string {
  return `${iso.slice(8, 10)}-${iso.slice(5, 7)}-${iso.slice(0, 4)}`; // allow-number: cắt chuỗi yyyy-mm-dd
}

/** Tên tệp không dấu (Chat 15:25): Nhan-xet-<Ten-hoc-sinh>-<dd-mm-yyyy>.png. */
export function studentFileName(name: string, sessionDate: string, ext: 'png' | 'pdf'): string {
  return `Nhan-xet-${fold(name)}-${dashDate(sessionDate)}.${ext}`;
}

/** Bao-cao-lop-<ma-lop>-<dd-mm-yyyy>.pdf. */
export function classFileName(classCode: string, sessionDate: string, ext: 'png' | 'pdf'): string {
  return `Bao-cao-lop-${fold(classCode)}-${dashDate(sessionDate)}.${ext}`;
}

/** Tệp gộp «Tải tất cả»: Nhan-xet-<ma-lop>-<dd-mm-yyyy>.zip / .pdf. */
export function bundleFileName(classCode: string, sessionDate: string, ext: 'zip' | 'pdf'): string {
  return `Nhan-xet-${fold(classCode)}-${dashDate(sessionDate)}.${ext}`;
}
