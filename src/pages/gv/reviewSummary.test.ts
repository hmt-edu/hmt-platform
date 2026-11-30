import { describe, expect, it } from 'vitest';
import type { ReviewStudent } from './review';
import { reviewSummary } from './reviewSummary';

const criteria = ['a', 'b'].map((id) => ({
  criterion_id: id,
  name: id,
  group_code: 'THAI_DO',
  enabled: true,
  hint: null,
  levels: null,
}));
const scored = { state: 'DA_DANH_GIA' as const, score: 4 };

function student(extra: Partial<ReviewStudent>): ReviewStudent {
  return {
    student_id: 's',
    full_name: 'Em giả',
    attendance_code: 'CO_MAT',
    attendance_name: 'Có mặt',
    scores: {},
    comment: null,
    improvement: null,
    average: null,
    ...extra,
  };
}

describe('reviewSummary', () => {
  it('chấm đủ thì ghi số tiêu chí, điểm trung bình máy chủ và nút Sửa', () => {
    const full = student({ scores: { a: scored, b: scored }, average: 4.05 });
    expect(reviewSummary(full, criteria, true)).toEqual({
      text: 'Đủ 2/2',
      note: 'Điểm TB nhận xét 4,1',
      tone: 'done',
      action: 'Sửa',
    });
    expect(reviewSummary(full, criteria, false).action).toBe('Xem');
  });

  it('chấm dở và chưa chấm', () => {
    expect(reviewSummary(student({ scores: { a: scored } }), criteria, true)).toMatchObject({
      text: 'Mới 1/2',
      tone: 'partial',
      action: 'Nhận xét',
    });
    expect(reviewSummary(student({}), criteria, true).text).toBe('Chưa nhận xét');
  });

  it('em vắng không cần chấm; chưa điểm danh thì chờ (R-GV-04)', () => {
    expect(
      reviewSummary(student({ attendance_code: 'VANG_CO_PHEP' }), criteria, true),
    ).toMatchObject({ text: 'Không cần', action: null });
    expect(reviewSummary(student({ attendance_code: null }), criteria, true)).toMatchObject({
      text: 'Chờ điểm danh',
      action: null,
    });
  });
});
