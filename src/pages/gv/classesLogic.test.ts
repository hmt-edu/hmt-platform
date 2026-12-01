import { describe, expect, it } from 'vitest';
import {
  attendanceText,
  className,
  classTitle,
  progressText,
  roleText,
  slotLines,
  slotPreview,
  slotSummary,
  stateTag,
} from './classesLogic';

describe('GV2-05: danh sách lớp', () => {
  it('lịch cố định mỗi khung giờ một dòng', () => {
    expect(
      slotLines({
        slots: [
          { weekday: 1, start_time: '18:00:00', end_time: '19:30:00' },
          { weekday: 7, start_time: '08:30:00', end_time: '10:00:00' },
        ],
      }),
    ).toEqual(['T2 18:00–19:30', 'CN 08:30–10:00']);
  });

  it('tên lớp bỏ phần trống, không có môn và khối thì dùng mã lớp', () => {
    const base = { class_code: 'CS5-X' };
    expect(className({ ...base, subject_name: 'Toán', grade_name: 'Khối 8' })).toBe(
      'Toán · Khối 8',
    );
    expect(className({ ...base, subject_name: 'Toán', grade_name: null })).toBe('Toán');
    expect(className({ ...base, subject_name: null, grade_name: null })).toBe('CS5-X');
  });

  it('số buổi Done trên tổng; chưa khai tổng thì chỉ số Done', () => {
    expect(progressText({ done_sessions: 20, total_sessions: 30 })).toBe('20/30');
    expect(progressText({ done_sessions: 2, total_sessions: null })).toBe('2');
  });

  it('chuyên cần hiện số nguyên; chưa điểm danh buổi nào thì «—», khác với 0%', () => {
    expect(attendanceText({ attendance: { present: 47, total: 50, rate: 94.0 } })).toBe('94%');
    expect(attendanceText({ attendance: { present: 0, total: 3, rate: 0 } })).toBe('0%');
    expect(attendanceText({ attendance: { present: 0, total: 0, rate: null } })).toBe('—');
  });

  it('vai và trạng thái lớp hiện chữ tiếng Việt', () => {
    expect(roleText('DAY_THAY')).toBe('Dạy thay');
    expect(stateTag('CHUA_KHAI_GIANG')).toMatchObject({ label: 'Chưa khai giảng', tone: 'info' });
    expect(stateTag('DANG_HOC').tone).toBe('success');
  });
});

describe('UX LH-3: một tên lớp ở danh sách và chi tiết', () => {
  it('tên chi tiết có khối như danh sách, bỏ phần trống', () => {
    const c = {
      subject_name: 'Toán',
      grade_name: 'Khối 9',
      class_type_name: 'Nâng cao',
      level_name: 'A',
    };
    expect(classTitle(c)).toBe('Toán · Khối 9 · Nâng cao · A');
    expect(classTitle({ ...c, grade_name: null, level_name: null })).toBe('Toán · Nâng cao');
  });

  it('mig 775: lớp riêng ghi thêm Cơ bản/Nâng cao thay cho trình độ', () => {
    const c = {
      subject_name: 'Toán',
      grade_name: 'Khối 3',
      class_type_name: 'Lớp riêng',
      level_name: null,
      private_type_name: 'Nâng cao',
    };
    expect(classTitle(c)).toBe('Toán · Khối 3 · Lớp riêng · Nâng cao');
    expect(classTitle({ ...c, private_type_name: null })).toBe('Toán · Khối 3 · Lớp riêng');
  });
});

describe('UX LH-1: lịch cố định gom thứ cùng giờ', () => {
  const slot = (weekday: number, start: string, end: string) => ({
    weekday,
    start_time: `${start}:00`,
    end_time: `${end}:00`,
  });
  it('gộp thứ cùng giờ, T2 trước, CN cuối; bỏ trùng', () => {
    const c = {
      slots: [
        slot(4, '18:00', '19:30'),
        slot(1, '18:00', '19:30'),
        slot(7, '08:30', '10:00'),
        slot(1, '18:00', '19:30'),
      ],
    };
    expect(slotSummary(c)).toEqual(['T2, T5 18:00–19:30', 'CN 08:30–10:00']);
  });
  it('bảng và thẻ tối đa 2 dòng, còn lại «+N khung giờ khác»', () => {
    const c = {
      slots: [
        slot(1, '08:00', '09:00'),
        slot(2, '10:00', '11:00'),
        slot(3, '13:00', '14:00'),
        slot(4, '15:00', '16:00'),
      ],
    };
    expect(slotPreview(c)).toEqual(['T2 08:00–09:00', 'T3 10:00–11:00', '+2 khung giờ khác']);
    expect(slotPreview({ slots: [] })).toEqual([]);
  });
});
