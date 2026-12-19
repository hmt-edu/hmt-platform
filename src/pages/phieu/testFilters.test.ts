import { describe, expect, it } from 'vitest';
import { EMPTY_TEST_STATE } from './testConfig';
import {
  NO_STATUS,
  buildTestFilters,
  mergeTestFilters,
  testGroupFilter,
  upgradeTestGroups,
} from './testFilters';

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
  it('kiểu Lịch: cửa sổ Lịch cho giờ test, mốc nhanh của Ngày tạo vẫn giữ (Ra soát 19:49)', () => {
    const window = { from: new Date('2026-10-12T00:00:00Z'), to: new Date('2026-10-19T00:00:00Z') };
    const f = buildTestFilters(state({ datePreset: 'week', dateField: 'created' }), NOW, window);
    expect(f.from).toBe('2026-10-12T00:00:00.000Z');
    expect(f.to).toBe('2026-10-19T00:00:00.000Z');
    expect(new Date(String(f.created_from)).getTime()).toBeLessThan(NOW.getTime());
    expect(new Date(String(f.created_to)).getTime()).toBeGreaterThan(NOW.getTime());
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
    expect(testGroupFilter('grader', '')).toEqual({ grader_empty: true });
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
    expect(testGroupFilter('test_at', '2026-10-14', { test_at: 'ngay' })).toEqual({
      from: '2026-10-13T17:00:00.000Z',
      to: '2026-10-14T17:00:00.000Z',
    });
    expect(testGroupFilter('test_at', '2026-10-12', { test_at: 'tuan' })).toEqual({
      from: '2026-10-11T17:00:00.000Z',
      to: '2026-10-18T17:00:00.000Z',
    });
    expect(testGroupFilter('created_at', '2026-10-14', { created_at: 'ngay' })).toEqual({
      created_from: '2026-10-13T17:00:00.000Z',
      created_to: '2026-10-14T17:00:00.000Z',
    });
  });
  it('mức tháng (mặc định), quý, năm (mig 899)', () => {
    expect(testGroupFilter('test_at', '2026-12')).toEqual({
      from: '2026-11-30T17:00:00.000Z',
      to: '2026-12-31T17:00:00.000Z',
    });
    expect(testGroupFilter('test_at', '2031-Q2', { test_at: 'quy' })).toEqual({
      from: '2031-03-31T17:00:00.000Z',
      to: '2031-06-30T17:00:00.000Z',
    });
    expect(testGroupFilter('created_at', '2031', { created_at: 'nam' })).toEqual({
      created_from: '2030-12-31T17:00:00.000Z',
      created_to: '2031-12-31T17:00:00.000Z',
    });
  });
  it('khoá không khớp mức gom (đang tải lại mức mới): không mở dòng, không mở cả danh sách', () => {
    expect(testGroupFilter('test_at', '2026-12', { test_at: 'quy' })).toBeNull();
    expect(testGroupFilter('created_at', '2026-12', { created_at: 'nam' })).toBeNull();
  });
  it('bộ lọc yêu thích cũ: Ngày test, Tuần test, Ngày tạo đổi sang trường mới đúng mức', () => {
    const up = upgradeTestGroups(state({ group: ['status', 'test_week', 'created_day'] }));
    expect(up.group).toEqual(['status', 'test_at', 'created_at']);
    expect(up.groupDateLevels).toMatchObject({ test_at: 'tuan', created_at: 'ngay' });
    const both = upgradeTestGroups(state({ group: ['test_week', 'test_day'] }));
    expect(both.group).toEqual(['test_at']);
    expect(both.groupDateLevels).toMatchObject({ test_at: 'tuan' });
    const same = state({ group: ['status', 'test_at'] });
    expect(upgradeTestGroups(same)).toBe(same);
  });
  // Dòng mở ra gọi máy chủ với mergeTestFilters(bộ lọc đang chọn LÚC GỌI, bộ lọc nhóm): phải trùng khoảng mà số đếm nhóm tính.
  const WEEK = { test_at: 'tuan' };
  const DAY = { test_at: 'ngay', created_at: 'ngay' };
  const groupOf = (
    parts: [string, string][],
    levels: Record<string, string> = {},
  ): Record<string, unknown> =>
    parts.reduce((acc, [f, k]) => ({ ...acc, ...testGroupFilter(f, k, levels) }), {});
  const opened = (
    base: Record<string, unknown>,
    parts: [string, string][],
    levels: Record<string, string> = {},
  ) => mergeTestFilters(base, groupOf(parts, levels));
  it('Tuần test cắt ngang khoảng đang lọc: lấy phần giao, không ghi đè (Tester 18:52)', () => {
    // Đang lọc tháng 12/2026 (giờ Việt Nam), mở tuần 30/11–06/12: chỉ từ 01/12.
    const base = { from: '2026-11-30T17:00:00.000Z', to: '2026-12-31T17:00:00.000Z' };
    expect(opened(base, [['test_at', '2026-11-30']], WEEK)).toEqual({
      from: '2026-11-30T17:00:00.000Z',
      to: '2026-12-06T17:00:00.000Z',
    });
    // Tuần cuối 28/12–03/01: chỉ tới hết 31/12.
    expect(opened(base, [['test_at', '2026-12-28']], WEEK)).toEqual({
      from: '2026-12-27T17:00:00.000Z',
      to: '2026-12-31T17:00:00.000Z',
    });
  });
  it('Ngày test nằm trong khoảng lọc: giữ đúng ngày; không có khoảng lọc thì cả ngày', () => {
    const base = { from: '2026-11-30T17:00:00.000Z', to: '2026-12-31T17:00:00.000Z' };
    expect(opened(base, [['test_at', '2026-12-05']], DAY)).toEqual({
      from: '2026-12-04T17:00:00.000Z',
      to: '2026-12-05T17:00:00.000Z',
    });
    expect(opened({}, [['test_at', '2026-12-07']], WEEK)).toEqual({
      from: '2026-12-06T17:00:00.000Z',
      to: '2026-12-13T17:00:00.000Z',
    });
  });
  it('Ngày tạo: phần giao với khoảng ngày tạo đang lọc, không đụng giờ test', () => {
    const base = {
      from: '2026-11-30T17:00:00.000Z',
      created_from: '2026-12-01T05:00:00.000Z',
      created_to: '2026-12-31T17:00:00.000Z',
    };
    expect(opened(base, [['created_at', '2026-12-01']], DAY)).toEqual({
      from: '2026-11-30T17:00:00.000Z',
      created_from: '2026-12-01T05:00:00.000Z',
      created_to: '2026-12-01T17:00:00.000Z',
    });
  });
  it('nhóm «Chưa có» gửi khoá «để trống» của đúng trường (mig 774), hai cấp ghép được', () => {
    for (const [field, empty] of [
      ['grader', 'grader_empty'],
      ['room', 'room_empty'],
      ['creator', 'creator_empty'],
      ['exam', 'exam_empty'],
      ['suggested_level', 'suggested_level_empty'],
      ['suggested_framework', 'suggested_framework_empty'],
      ['cancel_reason', 'cancel_reason_empty'],
      ['opp_substage', 'opp_substage_empty'],
    ] as const) {
      expect(testGroupFilter(field, '')).toEqual({ [empty]: true });
    }
    // Trường luôn có giá trị: không có nhóm «Chưa có», trả rỗng như cũ.
    expect(testGroupFilter('status', '')).toEqual({});
    expect(
      opened({ status: ['DRAFT'] }, [
        ['room', ''],
        ['cancel_reason', ''],
      ]),
    ).toEqual({ status: ['DRAFT'], room_empty: true, cancel_reason_empty: true });
    expect(
      opened({}, [
        ['room', ''],
        ['grader', 'u1'],
      ]),
    ).toEqual({ room_empty: true, grader_id: 'u1' });
  });
  it('mở nhóm rồi đổi bộ lọc: tính lại phần giao với bộ lọc MỚI (Tester 19:00)', () => {
    // Mở tuần 30/11–06/12 khi đang lọc tháng 12; bộ lọc nhóm lưu lúc mở là khoảng tuần nguyên vẹn.
    const saved = groupOf([['test_at', '2026-11-30']], WEEK);
    // Đổi sang lọc tháng 11: lần gọi sau chỉ còn ngày 30/11.
    const november = { from: '2026-10-31T17:00:00.000Z', to: '2026-11-30T17:00:00.000Z' };
    expect(mergeTestFilters(november, saved)).toEqual({
      from: '2026-11-29T17:00:00.000Z',
      to: '2026-11-30T17:00:00.000Z',
    });
    // Bỏ lọc ngày: cả tuần.
    expect(mergeTestFilters({}, saved)).toEqual({
      from: '2026-11-29T17:00:00.000Z',
      to: '2026-12-06T17:00:00.000Z',
    });
  });
  it('nhóm không phải ngày giữ nguyên bộ lọc đang chọn và thêm khoá của nhóm', () => {
    const base = { from: '2026-11-30T17:00:00.000Z', grade: ['K06'] };
    expect(
      opened(base, [
        ['grade', 'K07'],
        ['exam', 'Đề A'],
      ]),
    ).toEqual({
      from: '2026-11-30T17:00:00.000Z',
      grade: ['K07'],
      exam_name: 'Đề A',
    });
  });
});
