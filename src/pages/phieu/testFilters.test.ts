import { describe, expect, it } from 'vitest';
import { EMPTY_TEST_STATE } from './testConfig';
import { NO_STATUS, buildTestFilters, testGroupFilter } from './testFilters';

const NOW = new Date('2026-10-14T05:00:00Z'); // 12:00 giờ Việt Nam, thứ Tư
const state = (patch: Partial<typeof EMPTY_TEST_STATE>) => ({
  ...EMPTY_TEST_STATE,
  datePreset: '',
  ...patch,
});

describe('buildTestFilters', () => {
  it('không lọc gì thì bộ lọc rỗng', () => {
    expect(buildTestFilters(state({}), NOW)).toEqual({});
  });
  it('tìm kiếm cắt khoảng trắng', () => {
    expect(buildTestFilters(state({ search: '  Huy ' }), NOW)).toEqual({ q: 'Huy' });
  });
  it('"Của tôi" nhiều lựa chọn là một danh sách vai trò (HOẶC, R-CRM-07)', () => {
    expect(
      buildTestFilters(state({ quick: { mine: ['owner', 'grader'] } }), NOW).mine_roles,
    ).toEqual(['OWNER', 'GRADER']);
  });
  it('thời gian và trạng thái đổi sang mã cơ sở dữ liệu', () => {
    const f = buildTestFilters(
      state({ quick: { when: ['overdue', 'upcoming'], status: ['draft', 'review'] } }),
      NOW,
    );
    expect(f.when).toEqual(['OVERDUE', 'UPCOMING']);
    expect(f.status).toEqual(['DRAFT', 'TEACHER_REVIEW']);
  });
  it('mốc nhanh Tuần này thành khoảng giờ test', () => {
    const f = buildTestFilters(state({ datePreset: 'week' }), NOW);
    expect(new Date(String(f.from)).getTime()).toBeLessThan(NOW.getTime());
    expect(new Date(String(f.to)).getTime()).toBeGreaterThan(NOW.getTime());
  });
  it('cửa sổ của Lịch thay mốc nhanh; điều kiện ngày thu hẹp thêm', () => {
    const window = { from: new Date('2026-10-12T00:00:00Z'), to: new Date('2026-10-19T00:00:00Z') };
    const f = buildTestFilters(
      state({
        datePreset: 'month',
        conditions: [{ id: '1', field: 'time', op: 'from', value: '2026-10-15' }],
      }),
      NOW,
      window,
    );
    expect(f.to).toBe('2026-10-19T00:00:00.000Z');
    expect(f.from).toBe('2026-10-14T17:00:00.000Z');
  });
  it('lọc nâng cao: môn, hình thức, cơ sở test, người phụ trách, giáo viên chấm', () => {
    const f = buildTestFilters(
      state({
        conditions: [
          { id: '1', field: 'subject', op: 'in', value: ['TOAN', 'VAN'] },
          { id: '2', field: 'mode', op: 'in', value: ['OFFLINE'] },
          { id: '3', field: 'test_branch', op: 'eq', value: 'b1' },
          { id: '4', field: 'owner', op: 'eq', value: 'u1' },
          { id: '5', field: 'grader', op: 'eq', value: 'u2' },
        ],
      }),
      NOW,
    );
    expect(f).toMatchObject({
      subject: ['TOAN', 'VAN'],
      mode: ['OFFLINE'],
      test_branch_id: 'b1',
      owner_id: 'u1',
      grader_id: 'u2',
    });
  });
  it('lọc nâng cao: cơ sở cơ hội, phòng, trạng thái (mã máy chủ)', () => {
    const f = buildTestFilters(
      state({
        conditions: [
          { id: '1', field: 'branch', op: 'eq', value: 'b2' },
          { id: '2', field: 'room', op: 'eq', value: 'r1' },
          { id: '3', field: 'status', op: 'in', value: ['COMPLETED', 'CANCELLED'] },
        ],
      }),
      NOW,
    );
    expect(f).toEqual({ branch_id: 'b2', room_id: 'r1', status: ['COMPLETED', 'CANCELLED'] });
  });
  it('trạng thái ở lọc nhanh VÀ lọc nâng cao: lấy phần chung (khác nhóm VÀ, R-CRM-07)', () => {
    const f = buildTestFilters(
      state({
        quick: { status: ['draft', 'done'] },
        conditions: [{ id: '1', field: 'status', op: 'in', value: ['COMPLETED', 'CANCELLED'] }],
      }),
      NOW,
    );
    expect(f.status).toEqual(['COMPLETED']);
  });
  it('trạng thái hai nhóm không giao nhau: gửi mã không khớp để ra danh sách rỗng', () => {
    const f = buildTestFilters(
      state({
        quick: { status: ['draft'] },
        conditions: [{ id: '1', field: 'status', op: 'in', value: ['CANCELLED'] }],
      }),
      NOW,
    );
    expect(f.status).toEqual([NO_STATUS]);
  });
});

describe('buildTestFilters: khoá lọc mig 773', () => {
  it('danh mục nhiều lựa chọn thành mảng mã', () => {
    const f = buildTestFilters(
      state({
        conditions: [
          { id: '1', field: 'grade', op: 'in', value: ['K06', 'K07'] },
          { id: '2', field: 'suggested_level', op: 'in', value: ['A'] },
          { id: '3', field: 'suggested_framework', op: 'in', value: ['NC'] },
          { id: '4', field: 'cancel_reason', op: 'in', value: ['BAN'] },
          { id: '5', field: 'opp_stage', op: 'in', value: ['L5'] },
          { id: '6', field: 'opp_substage', op: 'in', value: ['L5A'] },
        ],
      }),
      NOW,
    );
    expect(f).toEqual({
      grade: ['K06', 'K07'],
      suggested_level: ['A'],
      suggested_framework: ['NC'],
      cancel_reason: ['BAN'],
      opp_stage: ['L5'],
      opp_substage: ['L5A'],
    });
  });
  it('cơ sở tạo phiếu, người tạo, đề test (chứa chữ / đúng tên)', () => {
    expect(
      buildTestFilters(
        state({
          conditions: [
            { id: '1', field: 'created_branch', op: 'eq', value: 'b5' },
            { id: '2', field: 'creator', op: 'eq', value: 'u9' },
            { id: '3', field: 'exam', op: 'contains', value: 'nâng cao' },
          ],
        }),
        NOW,
      ),
    ).toEqual({ created_branch_id: 'b5', created_by_id: 'u9', exam_q: 'nâng cao' });
    expect(
      buildTestFilters(
        state({ conditions: [{ id: '1', field: 'exam', op: 'eq', value: 'Đề A' }] }),
        NOW,
      ).exam_name,
    ).toBe('Đề A');
  });
  it('ngày tạo từ/đến thành created_from/created_to (đến hết ngày), không đụng giờ test', () => {
    const f = buildTestFilters(
      state({
        conditions: [
          { id: '1', field: 'created', op: 'from', value: '2026-10-01' },
          { id: '2', field: 'created', op: 'to', value: '2026-10-31' },
        ],
      }),
      NOW,
    );
    expect(f.created_from).toBe('2026-09-30T17:00:00.000Z');
    expect(f.created_to).toBe('2026-10-31T17:00:00.000Z');
    expect(f.from).toBeUndefined();
  });
  it('mốc nhanh áp vào Ngày tạo khi chọn trường ngày «Ngày tạo»', () => {
    const f = buildTestFilters(state({ datePreset: 'week', dateField: 'created' }), NOW);
    expect(f.from).toBeUndefined();
    expect(new Date(String(f.created_from)).getTime()).toBeLessThan(NOW.getTime());
    expect(new Date(String(f.created_to)).getTime()).toBeGreaterThan(NOW.getTime());
  });
});

describe('testGroupFilter', () => {
  it('bộ lọc của một nhóm', () => {
    expect(testGroupFilter('status', 'DRAFT')).toEqual({ status: ['DRAFT'] });
    expect(testGroupFilter('grader', 'u1')).toEqual({ grader_id: 'u1' });
    expect(testGroupFilter('subject', '')).toEqual({});
  });
  it('bộ lọc của nhóm mig 773', () => {
    expect(testGroupFilter('grade', 'K06')).toEqual({ grade: ['K06'] });
    expect(testGroupFilter('opp_substage', 'L5A')).toEqual({ opp_substage: ['L5A'] });
    expect(testGroupFilter('branch', 'b1')).toEqual({ branch_id: 'b1' });
    expect(testGroupFilter('created_branch', 'b5')).toEqual({ created_branch_id: 'b5' });
    expect(testGroupFilter('room', 'r1')).toEqual({ room_id: 'r1' });
    expect(testGroupFilter('creator', 'u1')).toEqual({ created_by_id: 'u1' });
    expect(testGroupFilter('exam', 'Đề A')).toEqual({ exam_name: 'Đề A' });
  });
  it('nhóm ngày, tuần (giờ Việt Nam) thành khoảng giờ test hoặc ngày tạo', () => {
    expect(testGroupFilter('test_day', '2026-10-14')).toEqual({
      from: '2026-10-13T17:00:00.000Z',
      to: '2026-10-14T17:00:00.000Z',
    });
    expect(testGroupFilter('test_week', '2026-10-12')).toEqual({
      from: '2026-10-11T17:00:00.000Z',
      to: '2026-10-18T17:00:00.000Z',
    });
    expect(testGroupFilter('created_day', '2026-10-14')).toEqual({
      created_from: '2026-10-13T17:00:00.000Z',
      created_to: '2026-10-14T17:00:00.000Z',
    });
    expect(testGroupFilter('test_day', 'khong-phai-ngay')).toEqual({});
  });
});
