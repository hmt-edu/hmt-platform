import { describe, expect, it } from 'vitest';
import { gradingNextStep } from './sessionNextStep';
import type { SessionStep, StepState } from './sessionSteps';

const steps = (state: StepState): SessionStep[] => [
  { key: 'grading', title: 'Chấm nhận xét từng em', state, detail: '6/8 em có mặt đã chấm đủ' },
];
const plain = { isExam: false, done: false, dirty: false, hasContent: true, allMarked: true };

describe('gradingNextStep: nút «Tiếp: Nhận xét» luôn hiện, chỉ bấm được khi đủ (anh Trường 08/12 23:21)', () => {
  it('chưa có dòng nội dung buổi: nút xám, không bấm được', () => {
    const next = gradingNextStep(steps('TODO'), { ...plain, hasContent: false });
    expect(next.button).toEqual({ label: 'Tiếp: Nhận xét →', primary: false, enabled: false });
    expect(next.text).toContain('nội dung buổi');
  });
  it('còn em chưa điểm danh: nút xám, không bấm được', () => {
    expect(gradingNextStep(steps('WAIT'), { ...plain, allMarked: false }).button.enabled).toBe(
      false,
    );
  });
  it('đủ nội dung và điểm danh: nút cam bấm được', () => {
    expect(gradingNextStep(steps('DOING'), plain)).toEqual({
      text: 'Nhận xét: 6/8 em có mặt đã chấm đủ.',
      button: { label: 'Tiếp: Nhận xét →', primary: true, enabled: true },
    });
  });
  it('còn thay đổi chưa lưu: nhắc Lưu, nút không phải nút chính', () => {
    const next = gradingNextStep(steps('TODO'), { ...plain, dirty: true });
    expect(next.text).toContain('Bấm Lưu');
    expect(next.button.primary).toBe(false);
  });
  it('đã đủ hoặc buổi Hoàn thành: chỉ mời xem, luôn bấm được', () => {
    expect(gradingNextStep(steps('DONE'), { ...plain, hasContent: false }).button).toEqual({
      label: 'Xem nhận xét →',
      primary: false,
      enabled: true,
    });
    expect(gradingNextStep(steps('DOING'), { ...plain, done: true }).button.label).toBe(
      'Xem nhận xét →',
    );
  });
  it('buổi Kiểm tra: không bắt buộc nội dung, chỉ cần điểm danh đủ', () => {
    const exam = { ...plain, isExam: true, hasContent: false };
    expect(gradingNextStep(steps('TODO'), exam).button).toMatchObject({
      label: 'Chấm điểm kiểm tra',
      enabled: true,
    });
    expect(gradingNextStep(steps('TODO'), { ...exam, allMarked: false }).button.enabled).toBe(
      false,
    );
  });
});
