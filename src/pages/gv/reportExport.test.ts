import { describe, expect, it } from 'vitest';
import { dataAsOfText, reportCsv, reportFileName, type ExportData } from './reportExport';
import type { ReportClass } from './reportLogic';

const cls: ReportClass = {
  class_id: 'c1',
  class_code: 'TOAN-K09',
  subject_name: 'Toán',
  sessions: 4,
  hours: 6,
  substitute: 0,
  attendance: { rate: 96, present: 24, total: 25 },
  homework: { rate: null, required: 0, done: 0, avg_score: null },
  review_avg: { THAI_DO: 4, TIEP_THU: 3.9, VAN_DUNG: null },
  class_report: { rate: 75, sessions: 4, exported: 3 },
};

const data = {
  summary: { hours: { sessions: 4, hours: 6, substitute: 0 } },
  classes: [cls],
  sessions: [],
  students: [
    {
      student_id: 's1',
      student_code: 'HS1',
      full_name: '=Tên (giả)',
      class_id: 'c1',
      class_code: 'TOAN-K09',
      attention: [{ code: 'VANG', text: 'Vắng 2 buổi liên tiếp' }],
    },
  ],
  studentTotal: 3,
} as unknown as ExportData;

describe('Xuất Excel của Báo cáo (GV2-07)', () => {
  it('tab Giờ dạy: có BOM, dòng lọc, bảng theo lớp và dòng Tổng', () => {
    const csv = reportCsv('gio-day', data, ['Tháng 11/2026', 'Lớp: Tất cả']);
    expect(csv.startsWith('\uFEFFBáo cáo: Giờ dạy\r\nTháng 11/2026\r\nLớp: Tất cả\r\n')).toBe(true);
    expect(csv).toContain('TOAN-K09,4,6,0\r\n');
    expect(csv).toContain('Tổng,4,6,0\r\n');
  });
  it('ô dạng x/y không bị Excel đổi thành ngày', () => {
    expect(reportCsv('xuat-bao-cao', data, [])).toContain('3/4 buổi');
    expect(reportCsv('xuat-bao-cao', data, [])).toContain('1 buổi chưa xuất');
  });
  it('ô bắt đầu bằng dấu bằng không thành công thức; danh sách bị cắt thì ghi rõ', () => {
    const csv = reportCsv('hoc-sinh', data, []);
    expect(csv).toContain("'=Tên (giả)");
    expect(csv).toContain('Tệp chỉ gồm 1/3 học sinh đang hiện');
  });
  it('tên tệp theo tab và tháng; giờ «Dữ liệu đến» theo giờ Việt Nam', () => {
    expect(reportFileName('lop-hoc', '2026-11-01')).toBe('bao-cao-lop-hoc-2026-11.csv');
    expect(dataAsOfText(Date.parse('2026-11-30T12:55:00Z'))).toBe('Thứ Hai 30/11/2026 19:55');
  });
});
