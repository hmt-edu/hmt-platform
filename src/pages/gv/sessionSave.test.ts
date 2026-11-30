import { describe, expect, it, vi } from 'vitest';
import { contentGoesFirst, runSaves } from './sessionSave';

const state = (has_content: boolean, attendance_marked: number) => ({
  has_content,
  attendance_marked,
  attendance_total: 3,
});

describe('thứ tự ghi của nút Lưu (buổi tự Done ngay sau lần ghi làm đủ việc)', () => {
  it('đã có nội dung, điểm danh là việc cuối: ghi nội dung trước để không bị từ chối vì Done', () => {
    expect(contentGoesFirst(state(true, 2))).toBe(true);
    expect(contentGoesFirst(state(true, 3))).toBe(true);
  });

  it('điểm danh còn thiếu thì nội dung đi trước; đủ điểm danh mà chưa có nội dung thì điểm danh đi trước', () => {
    expect(contentGoesFirst(state(false, 2))).toBe(true);
    expect(contentGoesFirst(state(false, 3))).toBe(false);
  });

  it('việc trước không ghi được thì dừng, không ghi việc sau', async () => {
    const second = vi.fn(() => Promise.resolve(true));
    expect(await runSaves([() => Promise.resolve(false), second])).toBe(false);
    expect(second).not.toHaveBeenCalled();
    expect(await runSaves([() => Promise.resolve(true), second])).toBe(true);
    expect(second).toHaveBeenCalledOnce();
  });
});
