import { describe, expect, it } from 'vitest';
import {
  formatScore,
  homeworkRate,
  overallProgress,
  shortDate,
  type ResultClass,
} from './portalResults';

describe('Kết quả học tập cổng học sinh: định dạng (HT-07)', () => {
  it('điểm dùng dấu phẩy thập phân, chưa có điểm thì «–»', () => {
    expect(formatScore(4.2)).toBe('4,2');
    expect(formatScore(5)).toBe('5,0');
    expect(formatScore(null)).toBe('–');
  });

  it('tỉ lệ làm BTVN làm tròn phần trăm; chưa có buổi nào thì null', () => {
    expect(homeworkRate({ has: true, done: 5, total: 6, avg_score: 4 })).toBe(83);
    expect(homeworkRate({ has: false, done: 0, total: 0, avg_score: null })).toBeNull();
  });

  it('ngày ngắn dd/mm từ yyyy-mm-dd', () => {
    expect(shortDate('2026-11-19')).toBe('19/11');
  });
});

describe('Tiến độ gộp trang chủ học sinh (HT-01)', () => {
  const cls = (present: number, has: boolean, done: number, total: number): ResultClass => ({
    class_id: 'x',
    class_code: 'L',
    subject_name: null,
    attendance: { present, total: present },
    homework: { has, done, total, avg_score: null },
    sessions: [],
  });
  it('gộp BTVN và số buổi có mặt của mọi lớp', () => {
    const p = overallProgress([cls(3, true, 2, 4), cls(2, true, 1, 1)]);
    expect(p).toEqual({ homeworkDone: 3, homeworkTotal: 5, homeworkRate: 60, sessionsAttended: 5 });
  });
  it('lớp không giao BTVN không kéo tỉ lệ; chưa có bài nào thì null', () => {
    const p = overallProgress([cls(4, false, 0, 0)]);
    expect(p.homeworkRate).toBeNull();
    expect(p.sessionsAttended).toBe(4);
  });
  it('chưa có lớp nào', () => {
    expect(overallProgress([]).sessionsAttended).toBe(0);
  });
});
