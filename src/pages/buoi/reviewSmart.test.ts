import { describe, expect, it, vi } from 'vitest';
import type { ReviewSheet } from '../gv/review';
import { reviewSmartItem } from './reviewSmart';

const sheet = (form: 'TIEU_CHI' | 'DIEM'): ReviewSheet => ({
  session: {
    session_id: 's',
    status_code: 'DA_CHOT',
    type_code: 'CHINH',
    review_form: form,
    session_no: 1,
    session_date: '2026-11-29',
    start_time: '18:00',
    end_time: '19:30',
    class_code: 'L',
    subject_name: null,
  },
  criteria: [
    {
      criterion_id: 'c',
      name: 'c',
      group_code: 'THAI_DO',
      enabled: true,
      hint: null,
      levels: null,
    },
  ],
  students: [
    ['a', 'CO_MAT', { c: { state: 'DA_DANH_GIA', score: 4 } }] as const,
    ['b', 'CO_MAT', {}] as const,
    ['v', 'VANG_CO_PHEP', {}] as const,
  ].map(([id, attendance, scores]) => ({
    student_id: id,
    full_name: id,
    attendance_code: attendance,
    attendance_name: attendance,
    scores,
    comment: null,
    improvement: null,
    average: null,
  })),
});

describe('BUOI-02 nút «Nhận xét buổi»', () => {
  it('đếm số em đủ tiêu chí trên số em có mặt, em vắng không tính', () => {
    expect(reviewSmartItem(sheet('TIEU_CHI'), vi.fn())).toMatchObject([
      { label: 'Nhận xét buổi (1/2)', count: 1, note: 'Mở màn Buổi dạy chỉ đọc' },
    ]);
  });
  it('buổi kiểm tra chấm bằng điểm hoặc chưa có dữ liệu thì không có nút', () => {
    expect(reviewSmartItem(sheet('DIEM'), vi.fn())).toEqual([]);
    expect(reviewSmartItem(undefined, vi.fn())).toEqual([]);
  });
});
