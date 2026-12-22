import { describe, expect, it } from 'vitest';
import { substageShort } from './oppConfig';
import {
  lockedStageReason,
  planStageChange,
  stageFootnote,
  stageIndex,
  substageChoicesForMove,
  substageDisplayCodes,
  substageRule,
  type StageContext,
} from './oppStage';

const base: StageContext = {
  stage_code: 'L4',
  student_name: 'Em Ba',
  student_birth_year: 2011,
  test_state: { in_progress: 0, completed: 1, cancelled: 0, in_progress_codes: null },
  tests: [],
};
const ctx = (patch: Partial<StageContext>): StageContext => ({ ...base, ...patch });

describe('planStageChange', () => {
  it('chuyển bình thường khi đủ điều kiện', () => {
    expect(planStageChange(base, 'L5')).toEqual({ kind: 'normal' });
    expect(planStageChange(base, 'L2')).toEqual({ kind: 'normal' });
  });
  it('R-CRM-03: từ L5 thiếu tên hoặc năm sinh thì chặn, nêu đúng ô thiếu', () => {
    expect(planStageChange(ctx({ student_name: '  ' }), 'L5')).toEqual({
      kind: 'blocked-student',
      missing: ['Tên học sinh'],
    });
    expect(planStageChange(ctx({ student_birth_year: null }), 'L7')).toEqual({
      kind: 'blocked-student',
      missing: ['Năm sinh học sinh'],
    });
    expect(planStageChange(ctx({ student_name: null, student_birth_year: null }), 'L8')).toEqual({
      kind: 'blocked-student',
      missing: ['Tên học sinh', 'Năm sinh học sinh'],
    });
  });
  it('R-CRM-03: dưới L5 không đòi thông tin học sinh', () => {
    expect(planStageChange(ctx({ student_name: null, student_birth_year: null }), 'L3')).toEqual({
      kind: 'normal',
    });
  });
  it('R-CRM-12: còn phiếu dang dở thì chặn L7, L8 và nêu mã phiếu', () => {
    const state = { in_progress: 1, completed: 0, cancelled: 0, in_progress_codes: ['PKT000112'] };
    const plan = planStageChange(ctx({ test_state: state }), 'L7');
    expect(plan.kind).toBe('blocked-tests');
    expect(plan).toMatchObject({ codes: ['PKT000112'] });
    expect(planStageChange(ctx({ test_state: state }), 'L8').kind).toBe('blocked-tests');
  });
  it('R-CRM-12: phiếu dang dở không chặn L5 (chỉ L7, L8)', () => {
    const state = { in_progress: 2, completed: 0, cancelled: 0, in_progress_codes: ['A', 'B'] };
    expect(planStageChange(ctx({ test_state: state }), 'L5')).toEqual({ kind: 'normal' });
  });
  it('R-CRM-14: không có phiếu Hoàn thành thì bắt lý do bỏ qua test (L7), kèm chọn L8 nếu sang L8', () => {
    const none = { in_progress: 0, completed: 0, cancelled: 2, in_progress_codes: null };
    expect(planStageChange(ctx({ test_state: none }), 'L7')).toEqual({
      kind: 'skip-test',
      l8: false,
    });
    expect(planStageChange(ctx({ test_state: none }), 'L8')).toEqual({
      kind: 'skip-test',
      l8: true,
    });
    expect(planStageChange(ctx({ test_state: null }), 'L7')).toEqual({
      kind: 'skip-test',
      l8: false,
    });
  });
  it('R-CRM-14: đã có phiếu Hoàn thành thì không cần lý do bỏ qua', () => {
    expect(planStageChange(base, 'L7')).toEqual({ kind: 'normal' });
  });
  it('R-CRM-16 (05/12): sang L8 chỉ xác nhận không hoàn tác, không chọn nhóm con', () => {
    expect(planStageChange(base, 'L8')).toEqual({ kind: 'l8' });
  });
  it('R-CRM-03 được kiểm trước R-CRM-12', () => {
    const state = { in_progress: 1, completed: 0, cancelled: 0, in_progress_codes: ['A'] };
    expect(planStageChange(ctx({ test_state: state, student_name: null }), 'L7').kind).toBe(
      'blocked-student',
    );
  });
});

describe('nhóm con', () => {
  const l5 = ['L5A', 'L5B', 'L5C'];
  const l6 = ['L6A', 'L6B', 'L6C', 'L6D'];
  const l8 = ['L8A', 'L8B', 'L8C'];
  it('R-CRM-15: nhóm con L5 do hệ thống gắn, người dùng không chọn', () => {
    expect(substageRule('L5', 'L5A', l5).allowed).toEqual([]);
    expect(substageRule('L5', 'L5A', l5).lockedReason).not.toBeNull();
    expect(substageChoicesForMove('L5', l5)).toEqual([]);
  });
  it('R-CRM-34: ô Sub-stage ở L6 vẫn hiện L6A (hệ thống gắn) dù không chọn lại được', () => {
    const allowed = substageRule('L6', 'L6A', l6).allowed;
    expect(substageDisplayCodes(l6, allowed, 'L6A')).toEqual(['L6A', 'L6C', 'L6D']);
    // Đã ở L6B (hệ thống gắn khi phiếu Hoàn thành): ô hiện L6B, không hiện lại L6A.
    expect(substageDisplayCodes(l6, substageRule('L6', 'L6B', l6).allowed, 'L6B')).toEqual([
      'L6B',
      'L6C',
      'L6D',
    ]);
    // Chưa có nhóm con: chỉ các nhóm chọn được.
    expect(substageDisplayCodes(l6, allowed, null)).toEqual(['L6C', 'L6D']);
  });
  it('R-CRM-13, 34: ở L6 không chọn tay L6A, L6B', () => {
    expect(substageRule('L6', 'L6A', l6).allowed).toEqual(['L6C', 'L6D']);
  });
  it('R-CRM-17 (05/12): ở L8 nhóm con do hệ thống đặt theo đơn, không chọn tay ở mọi nhóm con', () => {
    for (const cur of ['L8A', 'L8B', 'L8C']) {
      const rule = substageRule('L8', cur, l8);
      expect(rule.allowed).toEqual([]);
      expect(rule.lockedReason).toBe('Nhóm con L8 do hệ thống đặt theo đơn hàng.');
    }
  });
  it('R-CRM-16 (05/12): khi chuyển sang L8 không chọn nhóm con (hệ thống đặt L8A)', () => {
    expect(substageChoicesForMove('L8', l8)).toEqual([]);
  });
  it('các giai đoạn khác chọn mọi nhóm con', () => {
    expect(substageRule('L7', null, ['L7A', 'L7B']).allowed).toEqual(['L7A', 'L7B']);
  });
});

describe('giai đoạn', () => {
  it('L6 do hệ thống chuyển, bấm tay có lý do', () => {
    expect(lockedStageReason('L6')).toContain('hệ thống');
    expect(lockedStageReason('L7')).toBeNull();
  });
  it('thứ tự L1 đến L8', () => {
    expect(stageIndex('L1')).toBe(0);
    expect(stageIndex('L8')).toBe(7);
  });
});

// Soi UX TS dòng 31: cột Sub-stage không lặp lại tên Stage.
describe('substageShort', () => {
  it('bỏ phần lặp tên Stage, trùng hẳn thì chỉ ghi mã, khác thì ghi đủ', () => {
    const stage = 'Đồng ý tham gia test';
    expect(substageShort('L5B', 'Đồng ý tham gia test, đã xếp lớp thành công', stage)).toBe(
      'L5B · đã xếp lớp thành công',
    );
    expect(substageShort('L5A', 'Đồng ý tham gia test', stage)).toBe('L5A');
    expect(substageShort('L5C', 'Huỷ test, không liên hệ được', stage)).toBe(
      'L5C · Huỷ test, không liên hệ được',
    );
    expect(substageShort('L5Z', undefined, stage)).toBe('L5Z');
  });
});

// Soi UX TS dòng 32: hộp kéo sang L2 không kể chuyện L6, L8, L8D.
describe('stageFootnote', () => {
  it('chuyển sang L2 chỉ còn câu «chỉ đi tới»; sang L8 mới nói nhóm con L8', () => {
    expect(stageFootnote('L2')).toBe(
      'Giai đoạn đã qua bị khoá, cơ hội chỉ đi tới, không có Hoàn tác.',
    );
    expect(stageFootnote('L2')).not.toMatch(/L6|L8/);
    expect(stageFootnote('L8')).toMatch(/Nhóm con L8/);
  });
});
