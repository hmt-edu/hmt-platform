import { describe, expect, it } from 'vitest';
import {
  buildClassCard,
  buildHead,
  buildStudentCard,
  bundleFileName,
  classFileName,
  hiddenCriteria,
  studentFileName,
  type ParentReportData,
  type ParentStudent,
} from './parentReport';

const LEVELS = ['m1', 'm2', 'm3', 'm4', 'm5'];

function student(over: Partial<ParentStudent>): ParentStudent {
  return {
    student_id: 's1',
    full_name: 'Em Thứ Nhất',
    is_trial: false,
    attendance_code: 'CO_MAT',
    attendance_name: 'Có mặt',
    present: true,
    comment: '  Con tiến bộ.  ',
    improvement: null,
    scores: {},
    group_avg: {},
    review_avg: null,
    prev_avg: null,
    prev_count: 0,
    prev_homework: null,
    ...over,
  };
}

function data(over: Partial<ParentReportData> = {}): ParentReportData {
  return {
    session: {
      session_id: 'b1',
      status_code: 'DONE',
      type_code: 'THUONG',
      session_no: 8,
      session_date: '2026-12-10',
      start_time: '18:00:00',
      end_time: '19:30:00',
      class_code: 'LOP-A',
      subject_name: 'Toán',
      teacher_name: 'Giáo Viên',
      assistant_name: null,
      content_lines: ['Dòng một', '  ', 'Dòng hai'],
      class_comment: null,
      homework_text: 'Bài mới',
      next_session: null,
      branch_name: 'Cơ sở X',
    },
    attendance: { present: 2, total: 3 },
    criteria: [
      { criterion_id: 'c1', name: 'Tập trung', group_code: 'THAI_DO', levels: LEVELS },
      { criterion_id: 'c2', name: 'Nhớ', group_code: 'TIEP_THU', levels: LEVELS },
      { criterion_id: 'c3', name: 'Tư duy', group_code: 'VAN_DUNG', levels: LEVELS },
      { criterion_id: 'c4', name: 'Trình bày', group_code: 'VAN_DUNG', levels: LEVELS },
    ],
    class_review: {
      groups: [
        { group_code: 'THAI_DO', avg: 4.2 },
        { group_code: 'TIEP_THU', avg: 4 },
        { group_code: 'VAN_DUNG', avg: null },
      ],
      avg: 4.1,
    },
    prev_homework: null,
    report_exported: null,
    trend_window: 4,
    students: [
      student({
        cells: {
          c1: { state: 'DA_DANH_GIA', score: 4 },
          c2: { state: 'CHUA_DANH_GIA', score: null },
          c3: { state: 'CHUA_DU_CAN_CU', score: null },
          c4: { state: 'KHONG_AP_DUNG', score: null },
        },
      }),
      student({
        student_id: 's2',
        full_name: 'Em Thứ Hai',
        cells: {
          c1: { state: 'KHONG_AP_DUNG', score: null },
          c2: { state: 'DA_DANH_GIA', score: 2 },
          c3: { state: 'DA_DANH_GIA', score: 5 },
          c4: { state: 'KHONG_AP_DUNG', score: null },
        },
      }),
      student({
        student_id: 's3',
        full_name: 'Em Vắng',
        attendance_code: 'VANG_KHONG_PHEP',
        attendance_name: 'Vắng',
        present: false,
        comment: null,
        scores: null,
      }),
    ],
    ...over,
  };
}

describe('Phiếu gửi phụ huynh: phần đầu', () => {
  it('chip «BUỔI 08 · 10/12/2026», bỏ dòng nội dung trống', () => {
    const head = buildHead(data());
    expect(head.chip).toBe('BUỔI 08 · 10/12/2026');
    expect(head.contentTitle).toBe('Nội dung buổi học • Buổi 08 (10/12/2026)');
    expect(head.contentLines).toEqual(['Dòng một', 'Dòng hai']);
    expect(head.branchName).toBe('Cơ sở X');
  });
});

describe('Phiếu nhận xét học tập (buổi thường)', () => {
  it('R-GV-04: em vắng không có phiếu', () => {
    const d = data();
    expect(buildStudentCard(d, d.students[2]!, 10)).toBeNull();
  });

  it('mức đã chọn in câu mô tả đúng mức (bộ đã chụp) và số sao', () => {
    const d = data();
    const card = buildStudentCard(d, d.students[0]!, 10);
    if (card?.kind !== 'THUONG') throw new Error('sai loại phiếu');
    const row = card.groups[0]!.rows[0]!;
    expect(row).toMatchObject({ name: 'Tập trung', score: 4, desc: 'm4', chip: null });
    expect(card.message).toBe('Con tiến bộ.');
  });

  it('R-GV-11: ô chưa đánh giá là chip xám, không in 0; dữ liệu cũ in «Chưa đủ căn cứ»', () => {
    const d = data();
    const card = buildStudentCard(d, d.students[0]!, 10);
    if (card?.kind !== 'THUONG') throw new Error('sai loại phiếu');
    const rows = card.groups.flatMap((g) => g.rows);
    expect(rows.find((r) => r.name === 'Nhớ')).toMatchObject({
      score: null,
      chip: 'Chưa đánh giá',
    });
    expect(rows.find((r) => r.name === 'Tư duy')).toMatchObject({
      score: null,
      chip: 'Chưa đủ căn cứ',
    });
  });

  it('tiêu chí Không áp dụng với mọi em có mặt thì ẩn dòng; một em Không áp dụng thì chip', () => {
    const d = data();
    expect([...hiddenCriteria(d)]).toEqual(['c4']);
    const second = buildStudentCard(d, d.students[1]!, 10);
    if (second?.kind !== 'THUONG') throw new Error('sai loại phiếu');
    const rows = second.groups.flatMap((g) => g.rows);
    expect(rows.map((r) => r.name)).not.toContain('Trình bày');
    expect(rows.find((r) => r.name === 'Tập trung')).toMatchObject({ chip: 'Không áp dụng' });
  });

  it('thiếu trạng thái ô thì ô có điểm là đã đánh giá, ô không có là chưa đánh giá', () => {
    const d = data({
      students: [student({ scores: { c1: 3 } })],
    });
    const card = buildStudentCard(d, d.students[0]!, 10);
    if (card?.kind !== 'THUONG') throw new Error('sai loại phiếu');
    const rows = card.groups.flatMap((g) => g.rows);
    expect(rows[0]).toMatchObject({ score: 3, desc: 'm3' });
    expect(rows[1]).toMatchObject({ score: null, chip: 'Chưa đánh giá' });
  });

  it('R-GV-12: BTVN «Không làm» in đúng trạng thái, không in điểm 0', () => {
    const d = data();
    const s = student({
      cells: {},
      prev_homework: { status_code: 'KHONG_LAM', status_name: 'Không làm', score: null },
    });
    const card = buildStudentCard(d, s, 10);
    if (card?.kind !== 'THUONG') throw new Error('sai loại phiếu');
    expect(card.prevHomework).toEqual({
      status: 'Không làm',
      score: null,
      done: false,
      label: null,
    });
  });

  it('BTVN đã chấm in điểm theo thang Cài đặt, dấu phẩy', () => {
    const s = student({
      cells: {},
      prev_homework: { status_code: 'DA_CHAM', status_name: 'Đã chấm', score: 8.5 },
    });
    const card = buildStudentCard(data(), s, 10);
    if (card?.kind !== 'THUONG') throw new Error('sai loại phiếu');
    expect(card.prevHomework).toEqual({
      status: 'Đã chấm',
      score: '8,5/10',
      done: true,
      label: null,
    });
  });

  it('mig 886: nhãn BTVN lấy đúng chữ máy chủ trả (không tự tính); không có điểm thì không có nhãn', () => {
    const graded = student({
      cells: {},
      prev_homework: { status_code: 'DA_CHAM', status_name: 'Đã chấm', score: 8 },
      homework_label: 'Tốt',
    });
    const card = buildStudentCard(data(), graded, 10);
    if (card?.kind !== 'THUONG') throw new Error('sai loại phiếu');
    expect(card.prevHomework?.label).toBe('Tốt');
    const skipped = student({
      cells: {},
      prev_homework: { status_code: 'KHONG_LAM', status_name: 'Không làm', score: null },
      homework_label: 'Tốt',
    });
    const none = buildStudentCard(data(), skipped, 10);
    if (none?.kind !== 'THUONG') throw new Error('sai loại phiếu');
    expect(none.prevHomework?.label).toBeNull();
  });
});

describe('Kết quả kiểm tra (buổi kiểm tra)', () => {
  it('tổng điểm, TB lớp, cao nhất lớp một chữ số thập phân, dấu phẩy', () => {
    const d = data({
      exam: { scope_text: 'Chương 3', max_score: 10, class_avg: 7.62, class_max: 9.5 },
    });
    const card = buildStudentCard(d, { ...d.students[0]!, exam_total: 9 }, 10);
    expect(card).toMatchObject({
      kind: 'KIEM_TRA',
      scopeTitle: 'Kiểm tra • Thang điểm 10',
      scopeText: 'Chương 3',
      total: '9,0',
      max: '10',
      classAvg: '7,6',
      classMax: '9,5',
      rank: null,
    });
  });

  it('mig 886: Xếp loại là chữ máy chủ trả; em chưa chấm không có xếp loại', () => {
    const d = data({ exam: { scope_text: null, max_score: 10, class_avg: 8, class_max: 9 } });
    const st = d.students[0]!;
    expect(buildStudentCard(d, { ...st, exam_total: 8, exam_label: 'Giỏi' }, 10)).toMatchObject({
      rank: 'Giỏi',
    });
    expect(buildStudentCard(d, { ...st, exam_total: null, exam_label: 'Giỏi' }, 10)).toMatchObject({
      rank: null,
    });
  });

  it('buổi kiểm tra chưa đặt thang: tiêu đề «Kiểm tra», không in «/ thang»', () => {
    const d = data({
      exam: { scope_text: null, max_score: null, class_avg: null, class_max: null },
    });
    expect(buildStudentCard(d, { ...d.students[0]!, exam_total: 7 }, 10)).toMatchObject({
      scopeTitle: 'Kiểm tra',
      max: null,
      total: '7,0',
    });
  });

  it('em có mặt chưa chấm: tổng điểm null (không in 0)', () => {
    const d = data({ exam: { scope_text: null, max_score: 10, class_avg: null, class_max: null } });
    const card = buildStudentCard(d, d.students[0]!, 10);
    expect(card).toMatchObject({ kind: 'KIEM_TRA', total: null, classAvg: null });
  });
});

describe('Báo cáo buổi học của lớp', () => {
  it('TB 3 nhóm thang 1–5 (nhóm chưa có điểm thì bỏ), Có mặt x/y', () => {
    const card = buildClassCard(data());
    expect(card.attendance).toBe('Có mặt 2/3');
    expect(card.groups).toEqual([
      { code: 'THAI_DO', label: 'Thái độ', avg: '4,2', percent: 84, rank: null },
      { code: 'TIEP_THU', label: 'Kiến thức', avg: '4,0', percent: 80, rank: null },
    ]);
    const d = data();
    d.class_review.groups = d.class_review.groups.map((g) => ({ ...g, label: 'Tốt' }));
    expect(buildClassCard(d).groups.map((g) => g.rank)).toEqual(['Tốt', 'Tốt']);
  });

  it('R-GV-21: nhận xét chung trống thì không có khối (không bịa)', () => {
    expect(buildClassCard(data()).classComment).toBeNull();
    const d = data();
    d.session.class_comment = 'Lớp chăm.';
    expect(buildClassCard(d).classComment).toBe('Lớp chăm.');
  });
});

describe('Tên tệp không dấu', () => {
  it('Nhan-xet-<Ten>-<dd-mm-yyyy>, Bao-cao-lop-<ma-lop>-<dd-mm-yyyy>', () => {
    expect(studentFileName('Phan Bảo Ngọc', '2026-12-10', 'png')).toBe(
      'Nhan-xet-Phan-Bao-Ngoc-10-12-2026.png',
    );
    expect(studentFileName('Đinh Hải Yến', '2026-12-10', 'pdf')).toBe(
      'Nhan-xet-Dinh-Hai-Yen-10-12-2026.pdf',
    );
    expect(classFileName('TOAN-K06-CB-A', '2026-12-10', 'pdf')).toBe(
      'Bao-cao-lop-TOAN-K06-CB-A-10-12-2026.pdf',
    );
    expect(bundleFileName('TOAN-K06', '2026-12-10', 'zip')).toBe(
      'Nhan-xet-TOAN-K06-10-12-2026.zip',
    );
  });
});
