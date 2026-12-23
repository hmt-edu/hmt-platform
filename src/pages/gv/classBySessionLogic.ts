// GV11 tab Nhận xét và Bài tập về nhà lập bảng THEO BUỔI (mig 878): kiểu dữ liệu hai hàm máy chủ và chữ hiển thị.
// Máy chủ tính mọi số (điểm trung bình, đã nhận xét x / y, trạng thái BTVN); giao diện chỉ ghép chữ (R-GV-08).
// R-GV-12: «Không làm» là trạng thái riêng, không có điểm, không tính là đã chấm; máy chủ đã loại khỏi điểm trung bình.
import type { TagTone } from '../../ui/Data';
import { percentText, pointText } from './classStudentsLogic';

export type ReviewSessionRow = {
  session_id: string;
  session_no: number | null;
  session_date: string;
  type_code: string;
  is_exam: boolean;
  reviewed: number;
  total: number;
  THAI_DO: number | null;
  TIEP_THU: number | null;
  VAN_DUNG: number | null;
};

export type ReviewBySession = {
  summary: {
    review_avg: number | null;
    sessions_reviewed: number;
    sessions_total: number;
    students_declining: number;
  };
  total: number;
  rows: ReviewSessionRow[];
};

export type HomeworkState =
  'KHONG_GIAO' | 'CHUA_CHON' | 'DA_CHAM' | 'CHO_BUOI_SAU' | 'CHUA_CHAM_XONG';

export type HomeworkSessionRow = {
  session_id: string;
  session_no: number | null;
  session_date: string;
  type_code: string;
  homework_mode: string | null;
  homework_text: string | null;
  submitted: number;
  total: number;
  avg_score: number | null;
  state: HomeworkState;
};

export type HomeworkBySession = {
  summary: {
    completion_rate: number | null;
    avg_score: number | null;
    sessions_ungraded: number;
    max_score: number;
  };
  total: number;
  rows: HomeworkSessionRow[];
};

/** «09/12/2026» từ «2026-12-09». */
export function dmyText(dateKey: string): string {
  const [y, m, d] = dateKey.split('-');
  return `${d}/${m}/${y}`;
}

/** «Buổi 16»; buổi chưa đánh số thì «Buổi». */
export function sessionNoText(no: number | null): string {
  return no ? `Buổi ${no}` : 'Buổi';
}

/** «10 / 10»; buổi không có em cần nhận xét (total 0) thì «—». */
export function reviewedText(r: Pick<ReviewSessionRow, 'reviewed' | 'total'>): string {
  return r.total > 0 ? `${r.reviewed} / ${r.total}` : '—';
}

/** Chip «Đã nhận xét»: đủ thì xanh, còn thiếu thì vàng. */
export function reviewedTone(r: Pick<ReviewSessionRow, 'reviewed' | 'total'>): TagTone {
  return r.total > 0 && r.reviewed >= r.total ? 'success' : 'warning';
}

/** «9 / 10»; buổi không có bài nộp để đếm thì «—». */
export function submittedText(
  r: Pick<HomeworkSessionRow, 'submitted' | 'total' | 'state'>,
): string {
  const none = r.state === 'KHONG_GIAO' || r.state === 'CHUA_CHON' || r.total === 0;
  return none || r.state === 'CHO_BUOI_SAU' ? '—' : `${r.submitted} / ${r.total}`;
}

const HOMEWORK_STATES: Record<HomeworkState, { text: string; tone: TagTone }> = {
  CHO_BUOI_SAU: { text: 'Chờ buổi sau', tone: 'neutral' },
  CHUA_CHAM_XONG: { text: 'Chưa chấm xong', tone: 'warning' },
  DA_CHAM: { text: 'Đã chấm', tone: 'success' },
  KHONG_GIAO: { text: 'Không giao', tone: 'neutral' },
  CHUA_CHON: { text: 'Chưa chọn', tone: 'neutral' },
};

export function homeworkStateTag(state: HomeworkState): { text: string; tone: TagTone } {
  return HOMEWORK_STATES[state];
}

/** Chân bảng: «Hiển thị 5 buổi gần nhất» khi còn buổi cũ hơn, nếu không «Hiển thị N buổi». */
export function shownText(shown: number, total: number): string {
  return total > shown ? `Hiển thị ${shown} buổi gần nhất` : `Hiển thị ${shown} buổi`;
}

/** «Buổi 13 còn thiếu 1 em» cho buổi đầu tiên (mới nhất) chưa đủ; không có thì chuỗi rỗng. */
export function missingNote(rows: ReviewSessionRow[]): string {
  const r = rows.find((x) => x.total > 0 && x.reviewed < x.total);
  return r ? `${sessionNoText(r.session_no)} còn thiếu ${r.total - r.reviewed} em` : '';
}

export { percentText, pointText };
