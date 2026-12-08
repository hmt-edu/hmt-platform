// Chân khối «Học sinh» của màn Buổi dạy: một bước tiếp theo rõ ràng sau điểm danh. Chỉ đặt chữ từ các bước đã tính (buildSteps).
// Anh Trường 08/12 23:21: nút «Tiếp: Nhận xét» LUÔN hiện; xám, không bấm được cho tới khi có ít nhất 1 dòng nội dung buổi
// và mọi em đã được điểm danh; đủ thì thành nút cam bấm được.
import type { SessionStep } from './sessionSteps';

export type NextStep = {
  /** Câu nói đang ở đâu. */
  text: string;
  /** Nút sang màn chấm: luôn có; `enabled` false thì xám, không bấm được. */
  button: { label: string; primary: boolean; enabled: boolean };
};

export function gradingNextStep(
  steps: SessionStep[],
  {
    isExam,
    done,
    dirty,
    hasContent,
    allMarked,
  }: {
    isExam: boolean;
    done: boolean;
    dirty: boolean;
    /** Có ít nhất một dòng nội dung buổi (buổi Kiểm tra không bắt buộc nội dung). */
    hasContent: boolean;
    /** Mọi em trong danh sách đã có trạng thái điểm danh. */
    allMarked: boolean;
  },
): NextStep {
  const grading = steps.find((s) => s.key === 'grading');
  const name = isExam ? 'Điểm kiểm tra' : 'Nhận xét';
  const finished = done || grading?.state === 'DONE';
  // Buổi kiểm tra giữ nguyên tên nút cũ; chữ «Tiếp: …», «Xem …» chỉ duyệt cho nhận xét.
  const label = isExam ? 'Chấm điểm kiểm tra' : finished ? 'Xem nhận xét →' : 'Tiếp: Nhận xét →';
  const ready = finished || ((isExam || hasContent) && allMarked);
  if (!ready)
    return {
      text: isExam
        ? `Điểm danh đủ mọi em để chấm ${name.toLowerCase()}.`
        : `Nhập ít nhất 1 dòng nội dung buổi và điểm danh đủ mọi em để sang ${name.toLowerCase()}.`,
      button: { label, primary: false, enabled: false },
    };
  if (dirty && !done)
    return {
      text: `Còn thay đổi chưa lưu. Bấm Lưu trước khi sang ${name.toLowerCase()}.`,
      button: { label, primary: false, enabled: true },
    };
  return {
    text:
      grading && grading.state !== 'WAIT'
        ? `${name}: ${grading.detail}.`
        : `Sang ${name.toLowerCase()}.`,
    button: { label, primary: !finished, enabled: true },
  };
}
