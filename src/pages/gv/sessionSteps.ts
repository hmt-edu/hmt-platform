// Logic thuần của màn GV-04 (Buổi dạy): các bước của buổi, tiến độ, hạn hoàn tất.
// Luật: R-GIO-06, R-GV-04, R-GV-05 (hạn hoàn tất = `teacher_session_complete_hours` sau khi buổi kết thúc), R-V2-35 (bước BTVN buổi trước bỏ qua khi
// buổi đầu của lớp hoặc buổi trước không giao BTVN), R-GIO-08 (chưa chốt danh sách thì chưa điểm danh, chưa chấm).
import { EXAM_FORM, type SessionOverview } from './sessionContent';

export type StepState = 'DONE' | 'DOING' | 'TODO' | 'WAIT' | 'SKIP';

export type SessionStep = {
  key: 'attendance' | 'content' | 'grading' | 'homework';
  title: string;
  state: StepState;
  detail: string;
};

export const STATE_LABEL: Record<StepState, string> = {
  DONE: 'Xong',
  DOING: 'Đang làm',
  TODO: 'Chưa làm',
  WAIT: 'Chờ',
  SKIP: 'Bỏ qua',
};

/**
 * Tên bước như trên thanh bước (SessionStepBar): hộp báo chặn, hộp Hoàn tất buổi và chỗ nêu bước thiếu đều dùng đúng tên này
 * (Chat 20:21 17/12, Ra soát mục 1), không dùng tên dài của thẻ ở màn Buổi dạy.
 */
export function barTitle(step: Pick<SessionStep, 'key' | 'title'>): string {
  if (step.key === 'attendance') return 'Điểm danh';
  if (step.key === 'content') return 'Nội dung buổi';
  if (step.key === 'homework') return 'Chấm BTVN cũ';
  return step.title.includes('kiểm tra') ? 'Chấm điểm' : 'Nhận xét HS';
}

export function buildSteps(o: SessionOverview): SessionStep[] {
  const listed = o.status_code === 'DA_CHOT' || o.status_code === 'DONE';
  const isExam = o.review_form === EXAM_FORM;

  const attendance: SessionStep = !listed
    ? { key: 'attendance', title: 'Điểm danh', state: 'WAIT', detail: 'Chờ chốt lịch' }
    : {
        key: 'attendance',
        title: 'Điểm danh',
        state:
          o.attendance_total > 0 && o.attendance_marked === o.attendance_total
            ? 'DONE'
            : o.attendance_marked > 0
              ? 'DOING'
              : 'TODO',
        detail: `${o.attendance_marked}/${o.attendance_total} em đã điểm danh`,
      };

  const hasHomework = Boolean(o.homework_text);
  // Buổi Kiểm tra không đòi dòng nội dung (Q-231, Q-252, Q-59): có nội dung hoặc BTVN thì xong, chưa có thì bỏ qua, không chặn bước sau.
  const contentDone = o.has_content || (isExam && hasHomework);
  const content: SessionStep = {
    key: 'content',
    title: 'Nội dung buổi và BTVN',
    state: contentDone ? 'DONE' : isExam ? 'SKIP' : 'TODO',
    detail: !listed && !contentDone ? 'Nhập được trước' : contentDetail(o, isExam),
  };

  const grading: SessionStep =
    !listed || attendance.state === 'TODO' || attendance.state === 'WAIT'
      ? {
          key: 'grading',
          title: isExam ? 'Chấm điểm kiểm tra' : 'Chấm nhận xét từng em',
          state: 'WAIT',
          detail: 'Chờ điểm danh',
        }
      : {
          key: 'grading',
          title: isExam ? 'Chấm điểm kiểm tra' : 'Chấm nhận xét từng em',
          state:
            // Buổi Kiểm tra cả lớp Kiểm tra bù hoặc Vắng: điểm danh đủ rồi thì không còn gì để chấm.
            (o.grading_present > 0 || (isExam && attendance.state === 'DONE')) &&
            o.grading_done === o.grading_present
              ? 'DONE'
              : o.grading_done > 0
                ? 'DOING'
                : 'TODO',
          detail: `${o.grading_done}/${o.grading_present} em có mặt đã chấm đủ`,
        };

  const homework: SessionStep =
    o.prev_homework_state === 'DAU_LOP'
      ? {
          key: 'homework',
          title: 'Chấm BTVN buổi trước',
          state: 'SKIP',
          detail: 'Buổi đầu của lớp, chưa có buổi trước. Không đòi, không chặn',
        }
      : o.prev_homework_state === 'KHONG_GIAO'
        ? {
            key: 'homework',
            title: 'Chấm BTVN buổi trước',
            state: 'SKIP',
            detail: 'Buổi trước không giao BTVN. Không đòi, không chặn',
          }
        : !listed
          ? {
              key: 'homework',
              title: 'Chấm BTVN buổi trước',
              state: 'WAIT',
              detail: 'Chờ điểm danh',
            }
          : // Bước chấm BTVN buổi trước (GV-08, mig 888, anh Trường 00:17 16/12): mở tự do, không chờ điểm danh; danh sách là CẢ LỚP theo buổi
            // giao bài. «Đủ» = mỗi em có một trong 5 trạng thái (em vắng buổi giao bài đặt sẵn Không áp dụng, vắng hôm nay đặt sẵn Nộp sau).
            {
              key: 'homework',
              title: 'Chấm BTVN buổi trước',
              state:
                o.homework_done === o.homework_present
                  ? 'DONE'
                  : o.homework_done > 0
                    ? 'DOING'
                    : 'TODO',
              detail:
                o.homework_present === 0
                  ? 'Chưa có danh sách lớp để chấm'
                  : `${o.homework_done}/${o.homework_present} em đã có trạng thái`,
            };

  return [attendance, content, grading, homework];
}

function contentDetail(o: SessionOverview, isExam: boolean): string {
  const lines =
    o.content_lines > 0
      ? `${o.content_lines} dòng nội dung`
      : isExam
        ? 'Phạm vi kiểm tra'
        : 'Chưa có dòng nội dung';
  return `${lines} · ${o.homework_text ? 'BTVN đã nhập' : 'Không giao BTVN'}`;
}

/** Tiến độ "x/y bước": bước Bỏ qua không tính vào y. */
export function progressOf(steps: SessionStep[]): { done: number; total: number } {
  const counted = steps.filter((step) => step.state !== 'SKIP');
  return { done: counted.filter((step) => step.state === 'DONE').length, total: counted.length };
}

/** Giờ còn lại tới hạn (làm tròn xuống, nhỏ hơn 0 là quá hạn). */
export function hoursLeft(deadlineIso: string, now: Date): number {
  return Math.floor((new Date(deadlineIso).getTime() - now.getTime()) / 3_600_000); // allow-number: số mili giây một giờ
}

export function deadlineText(deadlineIso: string, now: Date): string {
  const hours = hoursLeft(deadlineIso, now);
  return hours >= 0 ? `còn ${hours} giờ` : `quá hạn ${-hours} giờ`;
}

/** Việc cần làm tiếp theo: bước đầu tiên chưa xong và không phải Bỏ qua/Chờ. */
export function nextStep(steps: SessionStep[]): SessionStep | null {
  return steps.find((step) => step.state === 'TODO' || step.state === 'DOING') ?? null;
}

/** Số bước viết bằng chữ như canvas GV-04 («ba bước», «bốn bước»); số khác giữ chữ số. */
export function stepCountWord(n: number): string {
  const words: Record<number, string> = { 3: 'ba', 4: 'bốn' };
  return words[n] ?? String(n);
}

/** 0 = Buổi dạy (tổng quan), 1 đến 4 = bốn việc của buổi, 5 = Gửi phụ huynh (xuất phiếu, không phải việc bắt buộc để hoàn tất). */
export type SessionStepNo = 0 | 1 | 2 | 3 | 4 | 5;

export const STEP_NO: Record<SessionStep['key'], SessionStepNo> = {
  attendance: 1,
  content: 2,
  grading: 3,
  homework: 4,
};

/** Các bước đã xong theo MỘT nguồn: chi tiết buổi từ máy chủ (cùng hàm buildSteps với màn Buổi dạy và hộp Hoàn tất). */
export function doneStepNumbers(steps: SessionStep[]): SessionStepNo[] {
  return steps.filter((st) => st.state === 'DONE').map((st) => STEP_NO[st.key]);
}
