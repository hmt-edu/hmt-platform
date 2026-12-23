// Logic thuần của hộp «Hoàn tất buổi» (GV-09): liệt kê việc còn thiếu của buổi, mỗi mục có đường đi tới; đủ hết thì có dấu Đúng hạn / Trễ hạn.
// Luật: R-GV-04, R-GV-05 (hạn hoàn tất), R-GIO-06. R-GV-08: việc Done do hệ thống, màn này KHÔNG đổi tình trạng buổi.
import type { AttendanceStudent } from './attendanceLogic';
import { EXAM_FORM, type SessionOverview } from './sessionContent';
import {
  barTitle,
  buildSteps,
  hoursLeft,
  STEP_NO,
  type SessionStep,
  type SessionStepNo,
} from './sessionSteps';

export type MissingItem = {
  key: SessionStep['key'] | 'other';
  title: string;
  /** Câu tóm tắt: «2 em chưa điểm danh». */
  summary: string;
  /** Tên em còn thiếu (tối đa như máy chủ trả; điểm danh lấy từ bảng điểm danh). */
  names: string[];
  /** Số em không hiện tên (khi tên bị cắt). */
  more: number;
  /** Đường dẫn bấm «Đi tới»; null = không có (lý do chung của máy chủ). */
  path: string | null;
};

const PATH: Record<SessionStep['key'], string> = {
  attendance: 'diem-danh',
  content: 'noi-dung',
  grading: 'cham-nhan-xet',
  homework: 'cham-btvn',
};

export function stepPathOf(sessionId: string, key: SessionStep['key']): string {
  return `/gv/buoi/${sessionId}/${PATH[key]}`;
}

function rest(total: number, names: string[] | undefined): number {
  return Math.max(0, total - (names?.length ?? 0));
}

/**
 * Bước không chặn việc hoàn tất khi tham số session_done_requires_review tắt (Q-198, như máy chủ app.session_missing).
 * Buổi Kiểm tra luôn đòi đủ điểm, không theo tham số (Q-59, mig 907).
 */
const isOptional = (o: SessionOverview, key: SessionStep['key'], requiresReview: boolean | null) =>
  requiresReview === false &&
  (key === 'homework' || (key === 'grading' && o.review_form !== EXAM_FORM));

/** Bước đang cần làm (Chưa làm / Đang làm); bước Chờ hoặc Bỏ qua không tính. */
function stepItems(o: SessionOverview, attendanceNames: string[] | null): MissingItem[] {
  const items: MissingItem[] = [];
  for (const step of buildSteps(o)) {
    if (step.state !== 'TODO' && step.state !== 'DOING') continue;
    const path = stepPathOf(o.session_id, step.key);
    if (step.key === 'attendance') {
      const left = o.attendance_total - o.attendance_marked;
      const names = attendanceNames ?? [];
      items.push({
        key: step.key,
        title: barTitle(step),
        summary: `${left} em chưa điểm danh`,
        names,
        more: attendanceNames ? rest(left, names) : 0,
        path,
      });
    } else if (step.key === 'grading') {
      items.push({
        key: step.key,
        title: barTitle(step),
        summary:
          o.review_form === EXAM_FORM
            ? `${o.grading_present - o.grading_done} em làm bài chưa có điểm`
            : `${o.grading_present - o.grading_done} em có mặt chưa chấm đủ`,
        names: o.grading_missing ?? [],
        more: rest(o.grading_present - o.grading_done, o.grading_missing),
        path,
      });
    } else if (step.key === 'homework') {
      items.push({
        key: step.key,
        title: barTitle(step),
        summary: `${o.homework_present - o.homework_done} em chưa có trạng thái BTVN`,
        names: o.homework_missing ?? [],
        more: rest(o.homework_present - o.homework_done, o.homework_missing),
        path,
      });
    } else {
      items.push({
        key: step.key,
        title: barTitle(step),
        summary: 'Chưa nhập nội dung buổi',
        names: [],
        more: 0,
        path,
      });
    }
  }
  return items;
}

/**
 * Việc còn thiếu CHẶN xuất phiếu gửi phụ huynh (anh Trường 00:34 16/12, Chat 00:36): điểm danh, nội dung buổi, nhận xét (chấm điểm), chấm BTVN cũ
 * phải đủ, KHÔNG theo tham số session_done_requires_review (xuất khi chưa đủ thì phiếu thiếu, TB lớp và cao nhất lớp sai). Bước Bỏ qua không chặn;
 * bước Chờ (chưa chốt danh sách, chưa điểm danh) là chưa đủ. «Đủ» ở bước BTVN: mỗi em đã có một trạng thái (kể cả Nộp sau, Không áp dụng).
 */
export function exportBlockers(o: SessionOverview): MissingItem[] {
  const doing = stepItems(o, null);
  return buildSteps(o).flatMap((step): MissingItem[] => {
    if (step.state === 'DONE' || step.state === 'SKIP') return [];
    const item = doing.find((x) => x.key === step.key);
    if (item) return [item];
    return [
      {
        key: step.key,
        title: barTitle(step),
        summary: step.detail,
        names: [],
        more: 0,
        path: stepPathOf(o.session_id, step.key),
      },
    ];
  });
}

/**
 * Luồng buổi dạy (anh Trường 00:17, 00:19 16/12; Chat 20:07): mở bước `target` bị chặn khi một bước PHÍA TRƯỚC `target` còn thiếu
 * (chỉ xét bước có số nhỏ hơn bước đích, tính từ bước đích, không từ bước đang mở). Bước Chấm BTVN cũ (4) mở tự do, không chặn. «Đủ» như exportBlockers: đã điền ô bắt buộc, không xét nội dung.
 */
export function stepGate(o: SessionOverview, target: SessionStepNo): MissingItem[] {
  if (target === 0 || target === STEP_NO.homework) return [];
  return exportBlockers(o).filter((item) => item.key !== 'other' && STEP_NO[item.key] < target);
}

/** Số việc còn thiếu của từng bước, hiện chấm đỏ trên thanh bước. Chỉ bước Chưa làm / Đang làm; bước Chờ, Bỏ qua, Xong không có số. */
export function missingCounts(o: SessionOverview): Partial<Record<SessionStepNo, number>> {
  const counts: Partial<Record<SessionStepNo, number>> = {};
  for (const step of buildSteps(o)) {
    if (step.state !== 'TODO' && step.state !== 'DOING') continue;
    const n =
      step.key === 'attendance'
        ? o.attendance_total - o.attendance_marked
        : step.key === 'grading'
          ? o.grading_present - o.grading_done
          : step.key === 'homework'
            ? o.homework_present - o.homework_done
            : 1;
    if (n > 0) counts[STEP_NO[step.key]] = n;
  }
  return counts;
}

/**
 * Các mục còn thiếu CHẶN việc hoàn tất. `attendanceNames`: tên em chưa điểm danh (null = chưa tải, chỉ hiện số).
 * `requiresReview`: tham số session_done_requires_review; chưa đọc được thì null và coi mọi việc là bắt buộc.
 */
export function buildMissing(
  o: SessionOverview,
  attendanceNames: string[] | null,
  requiresReview: boolean | null = null,
): MissingItem[] {
  const items = stepItems(o, attendanceNames).filter(
    (item) => item.key === 'other' || !isOptional(o, item.key, requiresReview),
  );
  // Máy chủ còn lý do khác mà các bước đều đủ: vẫn báo, không có nút Đi tới.
  if (items.length === 0 && o.pending_reason) {
    items.push({
      key: 'other',
      title: 'Việc khác',
      summary: o.pending_reason,
      names: [],
      more: 0,
      path: null,
    });
  }
  return items;
}

/** Việc còn làm dở nhưng không chặn hoàn tất. Buổi đã Done thì không chấm thêm được nên không liệt kê. */
export function buildOptional(o: SessionOverview, requiresReview: boolean | null): MissingItem[] {
  if (o.status_code === 'DONE') return [];
  return stepItems(o, null).filter(
    (item) => item.key !== 'other' && isOptional(o, item.key, requiresReview),
  );
}

/** Tên các em chưa điểm danh từ bảng điểm danh (chỉ em chưa có trạng thái). */
export function unmarkedNames(students: AttendanceStudent[]): string[] {
  return students.filter((s) => s.teacher_status_code === null).map((s) => s.full_name);
}

export type CompletionStamp = { kind: 'ON_TIME' | 'LATE'; text: string };

/**
 * Dấu hạn lúc đủ việc: so GIỜ HIỆN TẠI với hạn hoàn tất của máy chủ (`deadline_at`).
 * Không phải «dấu hệ thống» ghi lúc Done (DB chưa có cột này): buổi đã Done thì không đóng dấu (trả null).
 */
export function stampOf(o: SessionOverview, now: Date): CompletionStamp | null {
  if (o.status_code === 'DONE') return null;
  const left = hoursLeft(o.deadline_at, now);
  return left >= 0
    ? { kind: 'ON_TIME', text: 'Đúng hạn' }
    : { kind: 'LATE', text: `Trễ hạn ${-left} giờ` };
}

/** Kết quả app.session_item_deadlines (mig 832) dùng ở hộp Kiểm và hoàn tất buổi (GV09). */
export type ItemDeadlines = {
  deadline_at: string | null;
  items: {
    code: 'DIEM_DANH' | 'NOI_DUNG' | 'NHAN_XET' | 'BTVN';
    applicable: boolean;
    done: boolean;
    done_at: string | null;
    due_at: string | null;
    on_time: boolean | null;
  }[];
};

const DONE_TITLE: Record<ItemDeadlines['items'][number]['code'], string> = {
  DIEM_DANH: 'Điểm danh',
  NOI_DUNG: 'Nội dung buổi',
  NHAN_XET: 'Nhận xét',
  BTVN: 'Bài tập về nhà buổi trước',
};

/**
 * Mục ĐÃ XONG kèm dấu Đúng hạn / Trễ hạn của riêng mục (canvas GV09). Chỉ mục áp dụng và đã xong; mục không rõ hạn (on_time null)
 * không có dấu. Buổi Kiểm tra ghi «Điểm kiểm tra» thay «Nhận xét». Dấu CẢ BUỔI vẫn là dấu chính thức (R-GV-05), dấu từng mục chỉ để tham khảo.
 */
export function doneItems(
  deadlines: ItemDeadlines | undefined,
  exam = false,
): { code: string; title: string; onTime: boolean | null }[] {
  return (deadlines?.items ?? [])
    .filter((i) => i.applicable && i.done)
    .map((i) => ({
      code: i.code,
      // Buổi Kiểm tra: việc chấm là điểm kiểm tra, không phải nhận xét (Ra soát 09:20 21/12).
      title: exam && i.code === 'NHAN_XET' ? 'Điểm kiểm tra' : DONE_TITLE[i.code],
      onTime: i.on_time,
    }));
}
