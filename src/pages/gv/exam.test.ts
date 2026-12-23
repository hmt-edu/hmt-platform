import { describe, expect, it } from 'vitest';
import {
  anyDirty,
  buildExamSave,
  entryOf,
  examCounts,
  gradingBlocked,
  hasSave,
  initialDraft,
  isExamEditable,
  parseScore,
  withStatus,
  type ExamConfig,
  type ExamDraft,
  type ExamSheet,
  type ExamStudent,
} from './exam';

const TONG: ExamConfig = { scope_text: null, max_score: 10 };
const st = (id: string, over: Partial<ExamStudent> = {}): ExamStudent => ({
  student_id: id,
  full_name: id,
  is_trial: false,
  attendance_code: 'CO_MAT',
  attendance_name: 'Có mặt',
  exam_status_code: 'DA_LAM',
  score: null,
  comment: null,
  improvement: null,
  ...over,
});
const diem = (total: number) => ({ score: { total, graded: true } });
const sheet = (exam: ExamConfig | null, students: ExamStudent[]): ExamSheet => ({
  session: {
    session_id: 's',
    status_code: 'DA_CHOT',
    type_code: 'KIEM_TRA',
    review_form: 'DIEM',
    session_no: 6,
    session_date: '2026-10-31',
    start_time: '18:00',
    end_time: '19:30',
    class_code: 'L',
    subject_name: null,
  },
  exam,
  students,
});
const draft = (over: Partial<ExamDraft>): ExamDraft => ({ ...initialDraft(st('x')), ...over });

describe('Chấm kiểm tra (GV-07K)', () => {
  it('đọc số có dấu phẩy; ô trống không phải 0', () => {
    expect(parseScore('8,5')).toBe(8.5);
    expect(parseScore(' ')).toBeNull();
    expect(parseScore('abc')).toBeNull();
    expect(initialDraft(st('a', diem(7.5))).total).toBe('7,5');
    expect(entryOf(draft({}), TONG).empty).toBe(true);
    expect(entryOf(draft({ total: '0' }), TONG)).toEqual({ total: 0, error: null, empty: false });
  });

  it('điểm ngoài 0 đến tối đa là lỗi; em không làm bài thì không có điểm, không có lỗi', () => {
    expect(entryOf(draft({ total: '10,5' }), TONG).error).toBe(
      'Điểm phải từ 0 đến 10. Ô này chưa được lưu.',
    );
    expect(entryOf(draft({ total: '-1' }), TONG).error).not.toBeNull();
    expect(entryOf(draft({ total: 'abc' }), TONG).error).not.toBeNull();
    expect(entryOf(draft({ total: '11', status: 'VANG' }), TONG)).toEqual({
      total: null,
      error: null,
      empty: true,
    });
  });

  it('một ô sai chỉ giữ lại đúng ô đó: nhận xét của em đó và điểm em khác vẫn lưu', () => {
    const save = buildExamSave(sheet(TONG, [st('a'), st('b')]), {
      a: draft({ total: '99', comment: 'sai dấu' }),
      b: draft({ total: '9' }),
    });
    expect(save).toEqual({
      scores: [{ student_id: 'b', total: 9 }],
      notes: [{ student_id: 'a', comment: 'sai dấu', improvement: '' }],
    });
  });

  it('đổi tình trạng gửi kèm mã; sang Kiểm tra bù, Vắng thì không gửi điểm', () => {
    const a = st('a', diem(8));
    const v = st('v', { attendance_code: 'VANG_CO_PHEP', exam_status_code: 'VANG' });
    const save = buildExamSave(sheet(TONG, [a, v]), {
      a: withStatus(initialDraft(a), 'KIEM_TRA_BU'),
      v: { ...withStatus(initialDraft(v), 'DA_LAM'), total: '6' },
    });
    expect(save.scores).toEqual([
      { student_id: 'a', status_code: 'KIEM_TRA_BU' },
      { student_id: 'v', status_code: 'DA_LAM', total: 6 },
    ]);
  });

  it('xoá điểm đã chấm: gửi trống để về chưa chấm, không gửi 0', () => {
    expect(
      buildExamSave(sheet(TONG, [st('g', diem(8))]), { g: draft({ total: '' }) }).scores,
    ).toEqual([{ student_id: 'g', status_code: 'DA_LAM', total: null }]);
  });

  it('giữ định hướng cải thiện cũ khi sửa nhận xét', () => {
    const a = st('a', { improvement: 'Ôn thêm' });
    expect(buildExamSave(sheet(TONG, [a]), { a: draft({ comment: 'tốt' }) }).notes).toEqual([
      { student_id: 'a', comment: 'tốt', improvement: 'Ôn thêm' },
    ]);
  });

  it('em chưa điểm danh không gửi; bản nháp trùng bản đã lưu thì không còn gì để gửi', () => {
    const c = st('c', { attendance_code: null });
    expect(hasSave(buildExamSave(sheet(TONG, [c]), { c: draft({ total: '5' }) }))).toBe(false);
    const g = st('g', diem(7.5));
    const sh = sheet(TONG, [g]);
    expect(anyDirty(sh, { g: draft({ total: '7.5' }) })).toBe(false);
    expect(hasSave(buildExamSave(sh, { g: draft({ total: '7.5' }) }))).toBe(false);
    expect(anyDirty(sh, { g: draft({ total: '70' }) })).toBe(true);
    // Ô gõ chữ khi chưa có điểm: chưa lưu, rời trang phải hỏi.
    expect(anyDirty(sheet(TONG, [st('a')]), { a: draft({ total: 'abc' }) })).toBe(true);
  });

  it('tiến độ: mẫu số là em Đã làm bài; Kiểm tra bù, Vắng không tính vào chưa chấm', () => {
    const sh = sheet(TONG, [
      st('g', diem(0)),
      st('e'),
      st('s'),
      st('b', { exam_status_code: 'KIEM_TRA_BU' }),
      st('v', { exam_status_code: 'VANG', attendance_code: 'VANG_CO_PHEP' }),
    ]);
    const n = examCounts(sh, { s: draft({ total: '11' }) });
    expect(n).toEqual({
      graded: 1,
      empty: 1,
      invalid: 1,
      makeup: 1,
      absent: 1,
      unmarked: 0,
      total: 3,
    });
    expect(gradingBlocked(n)).toBe('Còn 2 em làm bài chưa có điểm hợp lệ.');
    const du = examCounts(sh, { s: draft({ total: '10' }), e: draft({ total: '4' }) });
    expect(gradingBlocked(du)).toBeNull();
    expect(gradingBlocked(examCounts(sheet(TONG, [st('c', { attendance_code: null })]), {}))).toBe(
      'Còn 1 em chưa điểm danh.',
    );
  });

  it('chỉ chấm được khi Chốt lịch và đã có cấu hình', () => {
    expect(isExamEditable('DA_CHOT', TONG)).toBe(true);
    expect(isExamEditable('DA_CHOT', null)).toBe(false);
    expect(isExamEditable('DONE', TONG)).toBe(false);
  });
});
