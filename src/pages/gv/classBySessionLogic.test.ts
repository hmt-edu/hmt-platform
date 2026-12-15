import { describe, expect, it } from 'vitest';
import {
  dmyText,
  homeworkStateTag,
  missingNote,
  reviewedText,
  reviewedTone,
  shownText,
  submittedText,
} from './classBySessionLogic';

describe('GV11 bảng theo buổi', () => {
  it('ngày dd/mm/yyyy', () => expect(dmyText('2026-12-09')).toBe('09/12/2026'));
  it('đã nhận xét x / y, chip xanh khi đủ, vàng khi thiếu', () => {
    expect(reviewedText({ reviewed: 9, total: 10 })).toBe('9 / 10');
    expect(reviewedTone({ reviewed: 10, total: 10 })).toBe('success');
    expect(reviewedTone({ reviewed: 9, total: 10 })).toBe('warning');
    expect(reviewedText({ reviewed: 0, total: 0 })).toBe('—');
  });
  it('ghi chú buổi mới nhất còn thiếu', () => {
    const base = { session_id: 'a', session_date: '', type_code: '', is_exam: false } as const;
    const rows = [
      { ...base, session_no: 14, reviewed: 9, total: 9, THAI_DO: 1, TIEP_THU: 1, VAN_DUNG: 1 },
      { ...base, session_no: 13, reviewed: 7, total: 8, THAI_DO: 1, TIEP_THU: 1, VAN_DUNG: 1 },
    ];
    expect(missingNote(rows)).toBe('Buổi 13 còn thiếu 1 em');
    expect(missingNote([rows[0]!])).toBe('');
  });
  it('BTVN: Không làm là trạng thái riêng, không đếm đã nộp khi chờ buổi sau', () => {
    expect(submittedText({ submitted: 0, total: 10, state: 'CHO_BUOI_SAU' })).toBe('—');
    expect(submittedText({ submitted: 9, total: 10, state: 'CHUA_CHAM_XONG' })).toBe('9 / 10');
    expect(submittedText({ submitted: 0, total: 10, state: 'KHONG_GIAO' })).toBe('—');
    expect(homeworkStateTag('DA_CHAM').tone).toBe('success');
    expect(homeworkStateTag('CHUA_CHAM_XONG').text).toBe('Chưa chấm xong');
  });
  it('chân bảng', () => {
    expect(shownText(5, 16)).toBe('Hiển thị 5 buổi gần nhất');
    expect(shownText(5, 5)).toBe('Hiển thị 5 buổi');
  });
});
