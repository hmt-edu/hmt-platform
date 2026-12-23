import { describe, expect, it } from 'vitest';
import { bulkDoneMessage } from './bulkDone';

describe('Toast kết quả Done hàng loạt (Soi UX BUOI-01 dòng 46)', () => {
  it('không bỏ qua buổi nào: một câu ngắn', () => {
    expect(bulkDoneMessage({ done: ['a', 'b'], skipped: [] })).toBe(
      'Đã chuyển 2 buổi sang Hoàn thành, bỏ qua 0.',
    );
  });
  it('có buổi bị bỏ qua: kèm lý do từng buổi', () => {
    const msg = bulkDoneMessage({
      done: [],
      skipped: [
        {
          session_id: 's',
          class_code: 'CS9-TOAN-A',
          session_no: 3,
          reason: 'Giáo viên chưa điểm danh 3 em.',
        },
      ],
    });
    expect(msg).toContain('bỏ qua 1');
    expect(msg).toContain('CS9-TOAN-A');
    expect(msg).toContain('Giáo viên chưa điểm danh 3 em.');
  });
});
