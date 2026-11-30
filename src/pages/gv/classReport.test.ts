import { describe, expect, it } from 'vitest';
import {
  buildClassReport,
  canExportReport,
  formatScore,
  reportFileName,
  vnDayDate,
  type SessionExportData,
} from './classReport';

// Dữ liệu giả (không phải dữ liệu thật).
function data(over: Partial<SessionExportData> = {}): SessionExportData {
  return {
    session: {
      session_id: 's1',
      status_code: 'DONE',
      type_code: 'THUONG',
      session_no: 2,
      session_date: '2026-11-30',
      start_time: '19:45:00',
      end_time: '21:15:00',
      class_code: 'CS1-2627-TOAN-K08-CB-A-002',
      subject_name: 'Toán',
      teacher_name: 'Giáo viên giả',
      assistant_name: null,
      content_lines: ['Hệ phương trình', ' ', 'Phương pháp thế'],
      class_comment: '  Cả lớp làm tốt ',
      homework_text: 'Bài 1 đến 6',
      next_session: { session_no: 3, session_date: '2026-12-04', start_time: '19:45:00' },
    },
    attendance: { present: 2, total: 3 },
    criteria: [
      { criterion_id: 'c1', name: 'Tập trung', group_code: 'THAI_DO', levels: null },
      { criterion_id: 'c2', name: 'Giải bài tập', group_code: 'VAN_DUNG', levels: null },
      { criterion_id: 'c3', name: 'Ghi nhớ', group_code: 'TIEP_THU', levels: null },
    ],
    class_review: {
      groups: [
        { group_code: 'VAN_DUNG', avg: 4.1 },
        { group_code: 'THAI_DO', avg: 3.875 },
        { group_code: 'TIEP_THU', avg: null },
      ],
      avg: 3.9,
    },
    prev_homework: null,
    report_exported: null,
    trend_window: 4,
    students: [
      {
        student_id: 'a',
        full_name: 'Em giả A',
        is_trial: false,
        attendance_code: 'CO_MAT',
        attendance_name: 'Có mặt',
        present: true,
        comment: 'Con tập trung tốt.',
        improvement: null,
        scores: { c1: 4 },
        group_avg: { THAI_DO: 4.33, VAN_DUNG: 3.7 },
        review_avg: 4.06,
        prev_avg: null,
        prev_group_avg: null,
        prev_count: 0,
        prev_homework: null,
      },
      {
        student_id: 'c',
        full_name: 'Em giả C',
        is_trial: false,
        attendance_code: 'VANG_CO_PHEP',
        attendance_name: 'Vắng có phép',
        present: false,
        comment: null,
        improvement: null,
        scores: null,
        group_avg: null,
        review_avg: null,
        prev_avg: null,
        prev_group_avg: null,
        prev_count: null,
        prev_homework: null,
      },
    ],
    ...over,
  };
}

describe('Báo cáo lớp (GV2-02, R-GV-22)', () => {
  it('thông tin buổi, sĩ số, nội dung bỏ dòng trống', () => {
    const r = buildClassReport(data());
    expect(r.title).toBe('Toán · Buổi 2');
    expect(r.info.map((i) => i.label)).toEqual(['Lớp', 'Buổi', 'Ngày', 'Giáo viên']);
    expect(r.info[2]!.value).toBe('Thứ Hai 30/11/2026, 19:45–21:15');
    expect(r.attendance).toBe('Có mặt 2/3 em');
    expect(r.contentLines).toEqual(['Hệ phương trình', 'Phương pháp thế']);
    expect(r.classComment).toBe('Cả lớp làm tốt');
  });

  it('TB cả lớp theo thứ tự Thái độ, Tiếp thu, Vận dụng; một chữ số thập phân, dấu phẩy', () => {
    const r = buildClassReport(data());
    expect(r.classGroups).toEqual([
      { label: 'Thái độ', value: '3,9' },
      { label: 'Tiếp thu kiến thức', value: '—' },
      { label: 'Năng lực vận dụng', value: '4,1' },
    ]);
  });

  it('em có mặt: Điểm TB, 3 mức nhóm, lời nhắn', () => {
    const a = buildClassReport(data()).students[0]!;
    expect(a).toMatchObject({
      no: 1,
      name: 'Em giả A',
      attendance: 'Có mặt',
      present: true,
      average: '4,1',
    });
    expect(a.groups).toEqual([
      { label: 'Thái độ', value: '4,3' },
      { label: 'Tiếp thu', value: '—' },
      { label: 'Vận dụng', value: '3,7' },
    ]);
    expect(a.message).toBe('Con tập trung tốt.');
  });

  it('em vắng chỉ ghi trạng thái (R-GV-04)', () => {
    const c = buildClassReport(data()).students[1]!;
    expect(c).toEqual({
      no: 2,
      name: 'Em giả C',
      attendance: 'Vắng có phép',
      present: false,
      average: null,
      groups: [],
      message: null,
    });
  });

  it('BTVN mới và hạn nộp là ngày buổi kế; không có buổi kế thì không ghi hạn', () => {
    expect(buildClassReport(data()).homeworkDue).toBe('Thứ Sáu 04/12/2026');
    const last = data();
    last.session.next_session = null;
    expect(buildClassReport(last).homeworkDue).toBeNull();
    expect(buildClassReport(last).homework).toBe('Bài 1 đến 6');
  });

  it('không in mã nội bộ của em (chỉ mã lớp)', () => {
    const json = JSON.stringify(buildClassReport(data()));
    expect(json).not.toContain('VANG_CO_PHEP');
    expect(json).not.toContain('THAI_DO');
    expect(json).toContain('CS1-2627-TOAN-K08-CB-A-002');
  });

  it('dòng cuối ghi giờ xuất theo giờ Việt Nam', () => {
    expect(buildClassReport(data(), new Date('2026-11-30T15:50:00Z')).footer).toBe(
      'Báo cáo xuất ngày 30/11/2026 22:50',
    );
  });
});

describe('Điều kiện và tên tệp', () => {
  it('chỉ buổi Đã chốt hoặc Done đã tới giờ bắt đầu (như mark_class_report_exported)', () => {
    const s = data().session;
    expect(canExportReport(s, new Date('2026-11-30T12:44:00Z'))).toBe(false);
    expect(canExportReport(s, new Date('2026-11-30T12:45:00Z'))).toBe(true);
    expect(canExportReport({ ...s, status_code: 'NHAP' }, new Date('2026-12-30T00:00:00Z'))).toBe(
      false,
    );
  });
  it('tên tệp theo mã lớp và ngày', () => {
    expect(reportFileName('CS1-2627/TOAN K08', '2026-11-30', 'png')).toBe(
      'bao-cao-lop_CS1-2627-TOAN-K08_2026-11-30.png',
    );
  });
  it('định dạng điểm và ngày', () => {
    expect(formatScore(3.95)).toBe('4,0');
    expect(formatScore(null)).toBe('—');
    expect(vnDayDate('2026-12-06')).toBe('Chủ Nhật 06/12/2026');
  });
});
