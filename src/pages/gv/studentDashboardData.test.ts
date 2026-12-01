import { describe, expect, it } from 'vitest';
import {
  binLabel,
  diffTag,
  examNumber,
  examSummaryCard,
  exporterText,
  noScoreText,
  numbersText,
  partText,
  reviewChangeTag,
  type ExamRow,
} from './studentDashboardData';

describe('chữ của bảng số hồ sơ học sinh', () => {
  it('numbersText', () => {
    expect(numbersText([3, 11])).toBe('Buổi 3, 11');
    expect(numbersText([])).toBe('—');
  });
  it('reviewChangeTag: hướng theo máy chủ; chưa có đợt trước thì không có nhãn', () => {
    expect(reviewChangeTag({ window: 5, trend: 'TANG', diff: 0.2 })).toEqual({
      text: 'Tăng 0,2',
      tone: 'success',
    });
    expect(reviewChangeTag({ window: 5, trend: 'GIAM', diff: -1 })?.text).toBe('Giảm 1,0');
    // Chênh nhỏ hơn ngưỡng: máy chủ trả NGANG dù số khác 0.
    expect(reviewChangeTag({ window: 5, trend: 'NGANG', diff: 0.1 })?.text).toBe('Giữ nguyên');
    expect(reviewChangeTag({ window: 5, trend: null, diff: null })).toBeNull();
  });
  it('exporterText: ghi rõ xuất thay; không có người xuất thì để trống', () => {
    expect(exporterText({ exported_by_name: 'Người giả', is_substitute: false })).toBe(
      'Xuất bởi Người giả',
    );
    expect(exporterText({ exported_by_name: 'Người giả', is_substitute: true })).toBe(
      'Xuất bởi Người giả (xuất thay)',
    );
    expect(exporterText({ exported_by_name: null, is_substitute: false })).toBeNull();
  });
});

// Dữ liệu giả.
const row: ExamRow = {
  session_id: 's1',
  session_no: 4,
  session_date: '2026-11-05',
  scope_text: 'Bài giả',
  max_score: 10,
  entry_mode: 'NHOM',
  max_memory: 3,
  max_understand: 4,
  max_apply: 3,
  attendance_code: 'CO_MAT',
  score: { total: 7, memory: 2.5, understand: 3, apply: null },
  class_avg: 7.4,
  diff: -0.4,
  rank: 2,
  graded_count: 3,
  comment: null,
};

describe('chữ của tab Bài kiểm tra', () => {
  it('examNumber và diffTag', () => {
    expect([examNumber(7), examNumber(7.25), examNumber(null)]).toEqual(['7,0', '7,25', '—']);
    expect(diffTag(-0.4)).toEqual({ text: 'Thấp hơn 0,4', tone: 'warning' });
    expect(diffTag(0.3)?.text).toBe('Cao hơn 0,3');
    expect(diffTag(0)?.text).toBe('Bằng lớp');
    expect(diffTag(null)).toBeNull();
  });
  it('partText: theo 3 nhóm hoặc nhập điểm tổng; ô trống không phải 0', () => {
    expect(partText(row, 'memory')).toBe('2,5/3');
    expect(partText(row, 'apply')).toBe('—');
    expect(partText({ ...row, entry_mode: 'TONG' }, 'memory')).toBe('Nhập điểm tổng');
    expect(partText({ ...row, entry_mode: 'TONG' }, 'understand')).toBe('—');
    expect(partText({ ...row, entry_mode: 'TONG' }, 'apply')).toBe('—');
  });
  it('noScoreText: vắng khác chưa chấm', () => {
    expect(noScoreText({ attendance_code: 'VANG_CO_PHEP' })).toBe('Vắng, không có điểm');
    expect(noScoreText({ attendance_code: 'CO_MAT' })).toBe('Chưa chấm');
  });
  it('binLabel theo khung', () => {
    const bins = [
      { low: null, high: 5, count: 0 },
      { low: 5, high: 6.5, count: 0 },
      { low: 6.5, high: 8, count: 0 },
      { low: 9, high: null, count: 0 },
    ];
    expect(bins.map((b) => binLabel(b, 10))).toEqual(['Dưới 5', '5 – 6,4', '6,5 – 7,9', '9 – 10']);
  });
});

describe('examSummaryCard', () => {
  it('chưa có bài, khác thang, và bình thường', () => {
    expect(examSummaryCard({ count: 0, avg: null, class_avg: null, max_score: null }).value).toBe(
      '—',
    );
    expect(examSummaryCard({ count: 2, avg: null, class_avg: null, max_score: null }).note).toBe(
      '2 bài khác thang điểm, không tính trung bình',
    );
    expect(examSummaryCard({ count: 4, avg: 7.1, class_avg: 7.2, max_score: 10 })).toEqual({
      value: '7,1/10',
      note: '4 bài · lớp 7,2',
    });
  });
});
