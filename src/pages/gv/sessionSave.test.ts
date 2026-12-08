import { describe, expect, it, vi } from 'vitest';
import { contentGoesFirst, runSaves } from './sessionSave';

const state = (has_content: boolean, attendance_marked: number, review_form = 'TIEU_CHI') => ({
  has_content,
  review_form,
  attendance_marked,
  attendance_total: 3,
});

describe('thứ tự ghi của nút Lưu (buổi tự Hoàn thành ngay sau lần ghi làm đủ việc)', () => {
  it('đã có nội dung, điểm danh là việc cuối: ghi nội dung trước để không bị từ chối vì Hoàn thành', () => {
    expect(contentGoesFirst(state(true, 2))).toBe(true);
    expect(contentGoesFirst(state(true, 3))).toBe(true);
  });

  it('điểm danh còn thiếu thì nội dung đi trước; đủ điểm danh mà chưa có nội dung thì điểm danh đi trước', () => {
    expect(contentGoesFirst(state(false, 2))).toBe(true);
    expect(contentGoesFirst(state(false, 3))).toBe(false);
  });

  it('buổi Kiểm tra không đòi nội dung nên điểm danh có thể làm Hoàn thành: luôn ghi nội dung trước', () => {
    expect(contentGoesFirst(state(false, 3, 'DIEM'))).toBe(true);
  });

  it('chưa có nội dung và bản nháp bị chặn thì điểm danh vẫn được ghi trước', () => {
    expect(contentGoesFirst(state(false, 2), true)).toBe(false);
    expect(contentGoesFirst(state(true, 2), true)).toBe(true);
  });

  it('việc trước không ghi được thì dừng, không ghi việc sau', async () => {
    const second = vi.fn(() => Promise.resolve(true));
    expect(await runSaves([() => Promise.resolve(false), second])).toBe(false);
    expect(second).not.toHaveBeenCalled();
    expect(await runSaves([() => Promise.resolve(true), second])).toBe(true);
    expect(second).toHaveBeenCalledOnce();
  });
});
