import { describe, expect, it } from 'vitest';
import {
  EMPTY_TASK_STATE,
  buildTaskFilters,
  labelTaskGroups,
  taskGroupFilter,
} from './phieuFilters';

const TYPES = ['CAP_NHAT_HO_SO', 'HOAN_PHI'];
const STATUS = ['NHAP', 'CHO_DUYET'];

describe('Phiếu nghiệp vụ: bộ lọc danh sách (CSN-05)', () => {
  it('không lọc gì thì rỗng; tìm kiếm cắt khoảng trắng', () => {
    expect(buildTaskFilters(EMPTY_TASK_STATE, TYPES, STATUS)).toEqual({});
    expect(buildTaskFilters({ ...EMPTY_TASK_STATE, search: '  PNV-1 ' }, TYPES, STATUS)).toEqual({
      q: 'PNV-1',
    });
  });
  it('lọc nhanh một giá trị: loại, trạng thái, hàng chờ', () => {
    const state = {
      ...EMPTY_TASK_STATE,
      quick: { type: ['HOAN_PHI'], status: ['CHO_DUYET'], queue: ['cho_toi'] },
    };
    expect(buildTaskFilters(state, TYPES, STATUS)).toEqual({
      task_type: 'HOAN_PHI',
      status_code: 'CHO_DUYET',
      cho_toi: true,
    });
  });
  it('mã lạ hoặc nhiều giá trị cùng nhóm thì bỏ', () => {
    const state = {
      ...EMPTY_TASK_STATE,
      quick: { type: ['LA'], status: ['NHAP', 'CHO_DUYET'], queue: ['x'] },
    };
    expect(buildTaskFilters(state, TYPES, STATUS)).toEqual({});
  });
  it('điều kiện cơ sở', () => {
    const state = {
      ...EMPTY_TASK_STATE,
      conditions: [{ id: '1', field: 'branch', op: 'eq' as const, value: 'b1' }],
    };
    expect(buildTaskFilters(state, TYPES, STATUS)).toEqual({ branch_id: 'b1' });
  });
  it('«Đã duyệt, chờ thực hiện» lọc theo trạng thái Đã duyệt (CSN-05)', () => {
    const state = { ...EMPTY_TASK_STATE, quick: { queue: ['cho_thuc_hien'] } };
    expect(buildTaskFilters(state, TYPES, STATUS)).toEqual({ status_code: 'DA_DUYET' });
  });
});

describe('Group By phiếu nghiệp vụ (mig 964)', () => {
  it('mở một nhóm thì lọc đúng trường của list_ticket_tasks', () => {
    expect(taskGroupFilter('type', 'BAO_LUU')).toEqual({ task_type: 'BAO_LUU' });
    expect(taskGroupFilter('status', 'CHO_DUYET')).toEqual({ status_code: 'CHO_DUYET' });
    expect(taskGroupFilter('branch', 'b1')).toEqual({ branch_id: 'b1' });
    expect(taskGroupFilter('creator', 'u1')).toEqual({ created_by: 'u1' });
    expect(taskGroupFilter('type', '')).toEqual({});
  });
  it('gắn nhãn Loại phiếu, Trạng thái ở giao diện; giữ nhãn máy chủ cho Cơ sở', () => {
    const out = labelTaskGroups(
      {
        total: 3,
        groups: [
          { k1: 'BAO_LUU', l1: '', k2: 'b9', l2: 'CS9 Thử nghiệm', count: 2 },
          { k1: 'CHUYEN_LOP', l1: '', k2: 'b9', l2: 'CS9 Thử nghiệm', count: 1 },
        ],
      },
      ['type', 'branch'],
    );
    expect(out.groups.map((g) => [g.l1, g.l2])).toEqual([
      ['Bảo lưu, tiếp tục học', 'CS9 Thử nghiệm'],
      ['Chuyển lớp', 'CS9 Thử nghiệm'],
    ]);
    expect(
      labelTaskGroups(
        { total: 1, groups: [{ k1: 'DA_DUYET', l1: '', k2: null, l2: null, count: 1 }] },
        ['status'],
      ).groups[0]?.l1,
    ).toBe('Đã duyệt');
  });
});
