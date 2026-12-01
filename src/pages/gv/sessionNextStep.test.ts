import { describe, expect, it } from 'vitest';
import { gradingNextStep } from './sessionNextStep';
import type { SessionStep, StepState } from './sessionSteps';

const steps = (state: StepState): SessionStep[] => [
  { key: 'grading', title: 'Chấm nhận xét từng em', state, detail: '6/8 em có mặt đã chấm đủ' },
];
const plain = { isExam: false, done: false, dirty: false };

describe('gradingNextStep', () => {
  it('chưa điểm danh thì chưa có nút', () => {
    expect(gradingNextStep(steps('WAIT'), plain).button).toBeNull();
  });
  it('còn em chưa chấm: nút chính «Tiếp: Nhận xét»', () => {
    expect(gradingNextStep(steps('DOING'), plain)).toEqual({
      text: 'Nhận xét: 6/8 em có mặt đã chấm đủ.',
      button: { label: 'Tiếp: Nhận xét →', primary: true },
    });
  });
  it('còn thay đổi chưa lưu: nhắc Lưu, nút không phải nút chính', () => {
    const next = gradingNextStep(steps('TODO'), { ...plain, dirty: true });
    expect(next.text).toContain('Bấm Lưu');
    expect(next.button?.primary).toBe(false);
  });
  it('đã đủ hoặc buổi Done: chỉ mời xem', () => {
    expect(gradingNextStep(steps('DONE'), plain).button).toEqual({
      label: 'Xem nhận xét →',
      primary: false,
    });
    expect(gradingNextStep(steps('DOING'), { ...plain, done: true }).button?.label).toBe(
      'Xem nhận xét →',
    );
  });
  it('buổi Kiểm tra ghi đúng tên việc chấm', () => {
    expect(gradingNextStep(steps('TODO'), { ...plain, isExam: true }).button?.label).toBe(
      'Tiếp: Chấm điểm kiểm tra →',
    );
  });
});
