// Chân khối «Học sinh» của màn Buổi dạy: một bước tiếp theo rõ ràng sau điểm danh. Chỉ đặt chữ từ các bước đã tính (buildSteps).
import type { SessionStep } from './sessionSteps';

export type NextStep = {
  /** Câu nói đang ở đâu. */
  text: string;
  /** Nút sang màn chấm; null khi chưa tới lúc chấm. */
  button: { label: string; primary: boolean } | null;
};

export function gradingNextStep(
  steps: SessionStep[],
  { isExam, done, dirty }: { isExam: boolean; done: boolean; dirty: boolean },
): NextStep {
  const grading = steps.find((s) => s.key === 'grading');
  const name = isExam ? 'Điểm kiểm tra' : 'Nhận xét';
  if (!grading || grading.state === 'WAIT')
    return { text: `Điểm danh rồi bấm Lưu để chấm ${name.toLowerCase()}.`, button: null };
  const finished = done || grading.state === 'DONE';
  const label = finished
    ? `Xem ${name.toLowerCase()} →`
    : `Tiếp: ${isExam ? 'Chấm điểm kiểm tra' : 'Nhận xét'} →`;
  if (dirty && !done)
    return {
      text: `Còn thay đổi chưa lưu. Bấm Lưu trước khi sang ${name.toLowerCase()}.`,
      button: { label, primary: false },
    };
  return { text: `${name}: ${grading.detail}.`, button: { label, primary: !finished } };
}
