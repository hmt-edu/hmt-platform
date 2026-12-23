import { describe, expect, it } from 'vitest';
import {
  REPORT_TABS,
  dayText,
  exportStatusText,
  hoursLabel,
  lateAmountText,
  lateSessions,
  lateStageCell,
  lateStagesText,
  pctText,
  reportTab,
  scoreText,
  sessionText,
  stageRatio,
  subjectOptions,
  unexportedSessions,
  type ReportSession,
} from './reportLogic';

const row = (over: Partial<ReportSession>): ReportSession => ({
  session_id: 's1',
  session_date: '2026-11-18',
  start_time: '18:00',
  end_time: '19:30',
  class_id: 'c1',
  class_code: 'Lý K08',
  subject_name: 'Vật lý',
  session_no: 2,
  type_code: 'CHINH',
  type_name: 'Chính',
  my_role: 'GIAO_VIEN',
  hours: 1.5,
  late: false,
  late_hours: null,
  attendance_state: 'DUNG_HAN',
  review_state: 'DUNG_HAN',
  homework_state: null,
  class_report_exported_at: '2026-11-18T13:00:00Z',
  class_report_state: 'DUNG_HAN',
  ...over,
});

describe('GV2-07 Báo cáo của tôi', () => {
  it('năm tab theo khung, tab cuối là «Xuất báo cáo» (không còn Xuất PH)', () => {
    expect(REPORT_TABS.map((t) => t.label)).toEqual([
      'Giờ dạy',
      'Đúng hạn',
      'Lớp học',
      'Học sinh',
      'Xuất báo cáo',
    ]);
    expect(reportTab('xuat-bao-cao')).toBe('xuat-bao-cao');
    expect(reportTab('khong-co')).toBe('gio-day');
    expect(reportTab(null)).toBe('gio-day');
  });

  it('chữ số theo khung: 91,2%, 3,9, 51,0 giờ; chưa có số là «—»', () => {
    expect(pctText(91.2)).toBe('91,2%');
    expect(pctText(100)).toBe('100,0%');
    expect(pctText(null)).toBe('—');
    expect(scoreText(3.9)).toBe('3,9');
    expect(scoreText(null)).toBe('—');
    expect(hoursLabel(51)).toBe('51,0 giờ');
  });

  it('ngày kèm thứ và tên buổi: «T4 18/11», «Lý K08 · Buổi 2»', () => {
    expect(dayText('2026-11-18')).toBe('T4 18/11');
    expect(dayText('2026-11-30')).toBe('T2 30/11');
    expect(sessionText(row({}))).toBe('Lý K08 · Buổi 2');
    expect(sessionText(row({ session_no: null }))).toBe('Lý K08');
  });

  it('tỉ lệ khâu không đếm buổi chưa tới hạn', () => {
    expect(stageRatio({ on_time: 31, late: 2, missing: 1, pending: 5 })).toEqual({
      done: 31,
      total: 34,
      rate: (31 / 34) * 100,
    });
    expect(stageRatio({ on_time: 0, late: 0, missing: 0, pending: 3 }).rate).toBeNull();
  });

  it('buổi trễ: khâu trễ «Nhận xét, BTVN», mức «Trễ 6 giờ 30»', () => {
    const r = row({
      late: true,
      late_hours: 6.5,
      review_state: 'TRE_HAN',
      homework_state: 'CHUA_XONG',
    });
    expect(lateStagesText(r)).toBe('Nhận xét, BTVN');
    expect(lateStageCell(r)).toBe('Nhận xét, BTVN');
    // UX BC-6: Done quá hạn mà ba khâu đều đúng hạn → «Hoàn tất sau hạn», không phải «—».
    expect(lateStageCell(row({ late: true }))).toBe('Hoàn tất sau hạn');
    expect(lateStageCell(row({ late: false }))).toBe('—');
    expect(lateAmountText(6.5)).toBe('Trễ 6 giờ 30');
    expect(lateAmountText(4)).toBe('Trễ 4 giờ 00');
    expect(lateAmountText(null)).toBe('—');
    expect(
      lateSessions([r, row({ session_id: 's2' }), row({ session_id: 's3', late: null })]),
    ).toEqual([r]);
  });

  it('buổi chưa xuất báo cáo lớp: có khâu xuất mà chưa có giờ xuất; buổi không có em có mặt không tính', () => {
    const pending = row({
      session_id: 'p',
      class_report_exported_at: null,
      class_report_state: 'CHUA_XONG',
    });
    const noReport = row({
      session_id: 'n',
      class_report_exported_at: null,
      class_report_state: null,
    });
    expect(unexportedSessions([row({}), pending, noReport])).toEqual([pending]);
    expect(exportStatusText({ sessions: 8, exported: 8, rate: 100 })).toBe('Đủ');
    expect(exportStatusText({ sessions: 8, exported: 7, rate: 87.5 })).toBe('1 buổi chưa xuất');
  });

  it('ô lọc Môn (753): môn của các lớp trong tháng, trùng môn chỉ một; máy chủ cũ không có mã môn thì rỗng', () => {
    const c = (id: string, code?: string, name: string | null = null) =>
      ({ class_id: id, class_code: id, subject_name: name, subject_code: code }) as never;
    expect(
      subjectOptions([c('a', 'TOAN', 'Toán'), c('b', 'LY', 'Vật lý'), c('c', 'TOAN', 'Toán')]),
    ).toEqual([
      { value: 'TOAN', label: 'Toán' },
      { value: 'LY', label: 'Vật lý' },
    ]);
    expect(subjectOptions([c('a')])).toEqual([]);
  });
});
