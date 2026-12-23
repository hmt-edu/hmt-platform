import { describe, expect, it } from 'vitest';
import {
  missingCriteria,
  buildSave,
  cellOf,
  classProgress,
  EMPTY_DRAFT,
  clearCell,
  clearReview,
  criterionTip,
  hasReviewInput,
  isReviewDirty,
  isReviewEditable,
  pickLevel,
  previewAverage,
  progressOfStudent,
  setCell,
  type ReviewCriterion,
  type ReviewSheet,
  type ReviewStudent,
} from './review';

const crit = (id: string, enabled = true): ReviewCriterion => ({
  criterion_id: id,
  name: id,
  group_code: 'THAI_DO',
  enabled,
  hint: null,
  levels: null,
});
const student = (id: string, over: Partial<ReviewStudent> = {}): ReviewStudent => ({
  student_id: id,
  full_name: id,
  attendance_code: 'CO_MAT',
  attendance_name: 'Có mặt',
  scores: {},
  comment: null,
  improvement: null,
  average: null,
  ...over,
});
const sheet = (students: ReviewStudent[], criteria: ReviewCriterion[]): ReviewSheet => ({
  session: {
    session_id: 's',
    status_code: 'DA_CHOT',
    type_code: 'CHINH',
    review_form: 'TIEU_CHI',
    session_no: 1,
    session_date: '2026-10-24',
    start_time: '18:00',
    end_time: '19:30',
    class_code: 'L',
    subject_name: null,
  },
  criteria,
  students,
});

describe('Chấm nhận xét từng em (GV-07)', () => {
  it('bấm lại đúng mức KHÔNG bỏ chọn; muốn bỏ thì Xoá điểm về Chưa đánh giá, không phải điểm 0', () => {
    const first = pickLevel({ state: 'CHUA_DANH_GIA', score: null }, 4);
    expect(first).toEqual({ state: 'DA_DANH_GIA', score: 4 });
    expect(pickLevel(first, 4)).toEqual({ state: 'DA_DANH_GIA', score: 4 });
    expect(clearCell()).toEqual({ state: 'CHUA_DANH_GIA', score: null });
    expect(pickLevel(first, 5).score).toBe(5);
  });

  it('tiến độ chỉ tính tiêu chí đang bật; chỉ mức 1–5 là xong, ô cũ «Chưa đủ căn cứ» coi như chưa chọn (anh Trường 08/12 23:44)', () => {
    const a = student('a');
    const criteria = [crit('c1'), crit('c2'), crit('c3', false)];
    let d = setCell(EMPTY_DRAFT, 'a', 'c1', { state: 'DA_DANH_GIA', score: 4 });
    d = setCell(d, 'a', 'c2', { state: 'CHUA_DU_CAN_CU', score: null });
    expect(progressOfStudent(d, a, criteria)).toEqual({ done: 1, total: 2 });
    d = setCell(d, 'a', 'c2', { state: 'DA_DANH_GIA', score: 2 });
    expect(progressOfStudent(d, a, criteria)).toEqual({ done: 2, total: 2 });
    expect(
      classProgress(d, [a, student('b', { attendance_code: 'VANG_CO_PHEP' })], criteria),
    ).toEqual({ done: 1, total: 1 });
  });

  it('trung bình xem trước chỉ trên ô Đã đánh giá, không làm tròn', () => {
    const a = student('a');
    const criteria = [crit('c1'), crit('c2'), crit('c3')];
    let d = setCell(EMPTY_DRAFT, 'a', 'c1', { state: 'DA_DANH_GIA', score: 4 });
    d = setCell(d, 'a', 'c2', { state: 'DA_DANH_GIA', score: 5 });
    d = setCell(d, 'a', 'c3', { state: 'CHUA_DU_CAN_CU', score: null });
    expect(previewAverage(d, a, criteria)).toBe(4.5);
    expect(previewAverage(EMPTY_DRAFT, a, criteria)).toBeNull();
  });

  it('lô lưu chỉ gồm phần đã đổi; em vắng không được gửi', () => {
    const a = student('a', { scores: { c1: { state: 'DA_DANH_GIA', score: 3 } } });
    const v = student('v', { attendance_code: 'VANG_KHONG_PHEP' });
    const sh = sheet([a, v], [crit('c1'), crit('c2')]);
    let d = setCell(EMPTY_DRAFT, 'a', 'c1', { state: 'DA_DANH_GIA', score: 3 }); // không đổi
    d = setCell(d, 'a', 'c2', { state: 'DA_DANH_GIA', score: 5 });
    d = setCell(d, 'v', 'c1', { state: 'DA_DANH_GIA', score: 5 });
    d = { ...d, notes: { a: { comment: ' tốt ', improvement: '' } }, enabled: { c2: false } };
    expect(buildSave(sh, d)).toEqual({
      criteria: [{ criterion_id: 'c2', enabled: false }],
      scores: [], // c2 đã tắt nên ô c2 không gửi
      notes: [{ student_id: 'a', comment: ' tốt ', improvement: '' }],
    });
    expect(isReviewDirty(sh, EMPTY_DRAFT)).toBe(false);
    expect(isReviewDirty(sh, d)).toBe(true);
  });

  it('ô chưa sửa lấy theo bản đã lưu', () => {
    const a = student('a', { scores: { c1: { state: 'KHONG_AP_DUNG', score: null } } });
    expect(cellOf(EMPTY_DRAFT, a, 'c1').state).toBe('KHONG_AP_DUNG');
    expect(cellOf(EMPTY_DRAFT, a, 'c9').state).toBe('CHUA_DANH_GIA');
  });

  it('chỉ buổi thường Chốt lịch chấm được', () => {
    expect(isReviewEditable('DA_CHOT', 'TIEU_CHI')).toBe(true);
    expect(isReviewEditable('DA_CHOT', 'DIEM')).toBe(false);
    expect(isReviewEditable('DONE', 'TIEU_CHI')).toBe(false);
  });
});

describe('missingCriteria', () => {
  const criterion = (id: string, group: string, enabled = true) => ({
    criterion_id: id,
    name: id,
    group_code: group,
    enabled,
    hint: null,
    levels: null,
  });
  const criteria = [
    criterion('vd', 'VAN_DUNG'),
    criterion('td', 'THAI_DO'),
    criterion('tat', 'TIEP_THU', false),
    criterion('tt', 'TIEP_THU'),
  ];
  const student = {
    student_id: 's1',
    full_name: 'Em giả',
    attendance_code: 'CO_MAT',
    attendance_name: 'Có mặt',
    scores: { td: { state: 'CHUA_DU_CAN_CU' as const, score: null } },
    comment: null,
    improvement: null,
    average: null,
  };

  it('theo thứ tự nhóm trên màn, bỏ tiêu chí tắt; ô cũ «Chưa đủ căn cứ» vẫn còn thiếu (bắt buộc mức 1–5)', () => {
    expect(missingCriteria(EMPTY_DRAFT, student, criteria).map((c) => c.criterion_id)).toEqual([
      'td',
      'tt',
      'vd',
    ]);
  });

  it('chấm trong bản nháp thì hết thiếu', () => {
    const draft = setCell(
      setCell(EMPTY_DRAFT, 's1', 'tt', { state: 'DA_DANH_GIA', score: 4 }),
      's1',
      'vd',
      {
        state: 'DA_DANH_GIA',
        score: 3,
      },
    );
    expect(missingCriteria(draft, student, criteria).map((c) => c.criterion_id)).toEqual(['td']);
    expect(
      missingCriteria(
        setCell(draft, 's1', 'td', { state: 'DA_DANH_GIA', score: 5 }),
        student,
        criteria,
      ),
    ).toEqual([]);
  });
});

describe('GV-07: ⓘ của tiêu chí (artifact S07)', () => {
  it('không có gợi ý và mô tả mức thì không có ⓘ', () => {
    expect(criterionTip(crit('a'))).toBeNull();
    expect(criterionTip({ ...crit('a'), levels: [] })).toBeNull();
  });
  it('gợi ý theo môn đứng đầu, rồi mô tả mức từ cao xuống thấp', () => {
    expect(criterionTip({ ...crit('a'), hint: 'Gợi ý', levels: ['một', 'hai', 'ba'] })).toBe(
      'Gợi ý\n3: ba\n2: hai\n1: một',
    );
  });
  it('chỉ có mô tả mức (nhóm Thái độ chưa có gợi ý theo môn) vẫn có ⓘ', () => {
    expect(criterionTip({ ...crit('a'), levels: ['x', 'y'] })).toBe('2: y\n1: x');
  });
});

describe('GV-07: «Làm lại» nhận xét (Chat 03:47 15/12)', () => {
  const criteria = [crit('c1'), crit('c2', false)];
  const done = student('a', {
    scores: { c1: { state: 'DA_DANH_GIA', score: 4 } },
    comment: 'Con học tốt',
    improvement: 'Giữ nhịp',
  });
  const absent = student('v', { attendance_code: 'VANG_CO_PHEP' });
  const sh = sheet([done, absent], criteria);
  it('xoá điểm tiêu chí đang bật và lời nhắn của em có mặt; giữ định hướng cải thiện', () => {
    const next = clearReview(sh, EMPTY_DRAFT);
    expect(cellOf(next, done, 'c1')).toEqual({ state: 'CHUA_DANH_GIA', score: null });
    expect(buildSave(sh, next)).toEqual({
      criteria: [],
      scores: [{ student_id: 'a', criterion_id: 'c1', state: 'CHUA_DANH_GIA', score: null }],
      notes: [{ student_id: 'a', comment: '', improvement: 'Giữ nhịp' }],
    });
    expect(hasReviewInput(sh, next)).toBe(false);
  });
  it('chưa chấm gì thì không có gì để làm lại', () => {
    expect(hasReviewInput(sheet([student('b'), absent], criteria), EMPTY_DRAFT)).toBe(false);
    expect(hasReviewInput(sh, EMPTY_DRAFT)).toBe(true);
  });
});
