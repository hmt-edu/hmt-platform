import { describe, expect, it } from 'vitest';
import type { SessionExportData } from './classReport';
import { buildStudentCard, radarPoint } from './studentCard';
import { studentCardsToPrintHtml } from './studentCardRender';

// Dữ liệu giả (không phải dữ liệu thật).
function data(): SessionExportData {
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
      content_lines: ['Hệ phương trình'],
      class_comment: null,
      homework_text: 'Bài 1 đến 6',
      next_session: null,
    },
    attendance: { present: 1, total: 2 },
    criteria: [
      {
        criterion_id: 'c1',
        name: 'Tập trung',
        group_code: 'THAI_DO',
        levels: ['m1', 'm2', 'm3', 'Tập trung suốt buổi', 'm5'],
      },
      { criterion_id: 'c2', name: 'Ghi nhớ công thức', group_code: 'TIEP_THU', levels: null },
      {
        criterion_id: 'c3',
        name: 'Giải bài tập',
        group_code: 'VAN_DUNG',
        levels: ['a', 'b', 'c', 'd', 'Làm được bài khó'],
      },
    ],
    class_review: { groups: [], avg: null },
    prev_homework: {
      session_id: 's0',
      session_no: 1,
      session_date: '2026-11-23',
      homework_text: 'Bài cũ',
    },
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
        comment: ' Con tập trung tốt. ',
        improvement: null,
        scores: { c1: 4, c3: 5 },
        group_avg: { THAI_DO: 4, VAN_DUNG: 5 },
        review_avg: 4.5,
        prev_avg: 3.9,
        prev_group_avg: { THAI_DO: 3.5, TIEP_THU: 4, VAN_DUNG: 4.2 },
        prev_count: 3,
        prev_homework: { status_code: 'DA_CHAM', status_name: 'Đã chấm', score: 5 },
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
  };
}

describe('Phiếu từng em (GV2-02, R-GV-22)', () => {
  it('đầu phiếu: tên, lớp, buổi, ngày, giáo viên, điểm danh, BTVN buổi trước', () => {
    const c = buildStudentCard(data(), 'a')!;
    expect(c.name).toBe('Em giả A');
    expect(c.info.map((i) => i.label)).toEqual(['Lớp', 'Buổi', 'Ngày', 'Giáo viên']);
    expect(c.attendance).toBe('Có mặt');
    expect(c.prevHomework).toBe('BTVN buổi trước: Đã chấm, 5/5');
    expect(c.message).toBe('Con tập trung tốt.');
  });

  it('tiêu chí kèm mô tả mức; chưa đánh giá in «—»; không mô tả thì chỉ mức', () => {
    const g = buildStudentCard(data(), 'a')!.groups;
    expect(g.map((x) => x.label)).toEqual(['Thái độ', 'Tiếp thu kiến thức', 'Năng lực vận dụng']);
    expect(g[0]!.criteria[0]).toEqual({ name: 'Tập trung', level: 'Mức 4: Tập trung suốt buổi' });
    expect(g[1]!.criteria[0]).toEqual({ name: 'Ghi nhớ công thức', level: '—' });
    expect(g[2]!.criteria[0]!.level).toBe('Mức 5: Làm được bài khó');
  });

  it('in TB nhóm, Điểm TB theo khung (anh chốt 30/11 13:47, R-GV-22); tắt cờ thì không in', () => {
    const def = buildStudentCard(data(), 'a')!;
    expect(def.groups[0]!.average).toBe('4,0');
    expect(def.average).toBe('4,5');
    const off = buildStudentCard(data(), 'a', new Date(), false)!;
    expect(off.groups.every((g) => g.average === null)).toBe(true);
    expect(off.average).toBeNull();
    expect(off.previousAverage).toBeNull();
    const on = buildStudentCard(data(), 'a', new Date(), true)!;
    expect(on.groups[0]!.average).toBe('4,0');
    expect(on.average).toBe('4,5');
    expect(on.previousAverage).toBe('3,9');
  });

  it('radar 3 trục: buổi này và TB N buổi trước', () => {
    const r = buildStudentCard(data(), 'a')!.radar!;
    expect(r.axes).toEqual(['Thái độ', 'Tiếp thu', 'Vận dụng']);
    expect(r.current).toEqual([4, null, 5]);
    expect(r.previous).toEqual([3.5, 4, 4.2]);
    expect(r.previousLabel).toBe('TB 3 buổi trước');
    expect(buildStudentCard(data(), 'a')!.compareTitle).toBe('So với 4 buổi trước');
  });

  it('chưa có buổi trước: radar không có nét so sánh', () => {
    const d = data();
    d.students[0]!.prev_count = 0;
    expect(buildStudentCard(d, 'a')!.radar!.previous).toBeNull();
  });

  it('em vắng hoặc không có trong buổi: không có phiếu (R-GV-04)', () => {
    expect(buildStudentCard(data(), 'c')).toBeNull();
    expect(buildStudentCard(data(), 'x')).toBeNull();
  });

  it('không in mã nội bộ của em', () => {
    const json = JSON.stringify(buildStudentCard(data(), 'a'));
    expect(json).not.toMatch(/DA_CHAM|THAI_DO|CO_MAT/);
  });

  it('điểm radar: trục đầu ở đỉnh, giá trị tối đa chạm vòng ngoài', () => {
    const [x, y] = radarPoint(0, 3, 5, 100, 5);
    expect(Math.round(x)).toBe(0);
    expect(Math.round(y)).toBe(-100);
    expect(radarPoint(1, 3, 9, 100, 5)).toEqual(radarPoint(1, 3, 5, 100, 5));
  });
});

describe('PDF phiếu em không cắt chữ (RS-30-42 (6))', () => {
  it('lời nhắn và BTVN dài vẫn in đủ: phiếu không bị ép chiều cao, phần dài sang trang 2', () => {
    const d = data();
    const longMessage = 'Lời nhắn giả rất dài. '.repeat(120) + 'CUỐI LỜI NHẮN';
    d.students = d.students.map((st) =>
      st.student_id === 'a' ? { ...st, comment: longMessage } : st,
    );
    d.session = { ...d.session, homework_text: 'Bài giả. '.repeat(80) + 'CUỐI BTVN' };
    const html = studentCardsToPrintHtml([buildStudentCard(d, 'a')!], 'logo.svg');
    const rule = /\.p\{[^}]*\}/.exec(html)?.[0] ?? '';
    expect(rule).not.toMatch(/max-height|overflow/);
    expect(html).toContain('CUỐI LỜI NHẮN');
    expect(html).toContain('CUỐI BTVN');
  });
});
