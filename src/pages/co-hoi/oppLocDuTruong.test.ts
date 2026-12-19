// Việc 7.2c (mig 893): bộ lọc, nhóm đủ trường của Cơ hội. Hàm thuần; số trong bài là số minh hoạ.
import { describe, expect, it } from 'vitest';
import {
  GROUP_FIELD_OF,
  buildLeadFilters,
  groupDateSpan,
  leadGroupFilter,
  mergeLeadFilters,
} from '../lead/leadFilters';
import { EMPTY_OPP_STATE } from './oppConfig';
import type { Condition, ListState } from '../../list/types';

const cond = (field: string, op: Condition['op'], value: string | string[]): Condition => ({
  id: `${field}-${op}`,
  field,
  op,
  value,
});
const withConditions = (conditions: Condition[]): ListState => ({ ...EMPTY_OPP_STATE, conditions });

describe('Lọc cơ hội đủ trường: điều kiện → khoá máy chủ', () => {
  it('trường chứa chữ gửi khoá *_q', () => {
    expect(
      buildLeadFilters(
        withConditions([
          cond('school', 'contains', 'Lê Quý Đôn'),
          cond('need', 'contains', 'toán'),
          cond('goal', 'contains', 'thi vào 10'),
          cond('self_rating', 'contains', 'khá'),
        ]),
      ),
    ).toEqual({
      school_q: 'Lê Quý Đôn',
      need_q: 'toán',
      goal_q: 'thi vào 10',
      self_rating_q: 'khá',
    });
  });
  it('khoảng năm sinh là số; chữ không phải số thì bỏ', () => {
    expect(
      buildLeadFilters(
        withConditions([cond('birth_year_from', 'eq', '2010'), cond('birth_year_to', 'eq', 'x')]),
      ),
    ).toEqual({ birth_year_from: 2010 });
  });
  it('lý do bỏ test, nguồn tạo, phiếu test là danh sách; thiếu thông tin là có/không', () => {
    expect(
      buildLeadFilters(
        withConditions([
          cond('skip_reason', 'in', ['A', 'B']),
          cond('origin', 'in', ['DIRECT']),
          cond('test_status', 'in', ['DRAFT']),
          cond('test_level', 'in', ['S']),
          cond('info_missing', 'eq', 'yes'),
        ]),
      ),
    ).toEqual({
      skip_reason: ['A', 'B'],
      origin: ['DIRECT'],
      test_status: ['DRAFT'],
      test_level: ['S'],
      info_missing: true,
    });
    expect(buildLeadFilters(withConditions([cond('info_missing', 'eq', 'no')]))).toEqual({
      info_missing: false,
    });
  });
  it('mốc ngày: từ ngày, đến ngày (hết ngày) theo từng trường', () => {
    const f = buildLeadFilters(
      withConditions([
        cond('assigned', 'from', '2026-12-01'),
        cond('last_activity', 'to', '2026-12-10'),
        cond('order_closed', 'from', '2026-12-05'),
      ]),
    );
    expect(f.assigned_from).toBe('2026-11-30T17:00:00.000Z');
    expect(f.last_activity_to).toBe('2026-12-10T17:00:00.000Z');
    expect(f.order_closed_from).toBe('2026-12-04T17:00:00.000Z');
  });
  it('mốc nhanh áp cho trường ngày đang chọn ở ô «Ngày»', () => {
    const f = buildLeadFilters(
      { ...EMPTY_OPP_STATE, dateField: 'stage_changed', datePreset: 'quarter' },
      new Date('2026-11-17T00:00:00+07:00'),
    );
    expect(f.stage_changed_from).toBe('2026-09-30T17:00:00.000Z');
    expect(f.stage_changed_to).toBe('2026-12-31T17:00:00.000Z');
    expect(f.created_from).toBeUndefined();
  });
});

describe('Group By đủ trường: lọc dòng của nhóm', () => {
  const filter = leadGroupFilter({ assigned_at: 'quy', test_at: 'nam' });
  it('quý, năm → khoảng ngày giờ Việt Nam, đủ bốn quý', () => {
    expect(groupDateSpan('2026-Q4', 'quy')).toEqual({
      from: '2026-09-30T17:00:00.000Z',
      to: '2026-12-31T17:00:00.000Z',
    });
    expect(groupDateSpan('2026-Q1', 'quy')?.to).toBe('2026-03-31T17:00:00.000Z');
    expect(groupDateSpan('2026', 'nam')).toEqual({
      from: '2025-12-31T17:00:00.000Z',
      to: '2026-12-31T17:00:00.000Z',
    });
    expect(groupDateSpan('2026-Q5', 'quy')).toBeNull();
    expect(groupDateSpan('abc', 'nam')).toBeNull();
  });
  it('trường ngày mới → khoá lọc đúng tiền tố', () => {
    expect(filter('assigned_at', '2026-Q4')).toEqual({
      assigned_from: '2026-09-30T17:00:00.000Z',
      assigned_to: '2026-12-31T17:00:00.000Z',
    });
    expect(filter('test_at', '2026')).toEqual({
      test_from: '2025-12-31T17:00:00.000Z',
      test_to: '2026-12-31T17:00:00.000Z',
    });
  });
  it('trường danh mục, chữ → khoá lọc', () => {
    expect(filter('self_rating', 'Khá')).toEqual({ self_rating: 'Khá' });
    expect(filter('skip_reason', 'X')).toEqual({ skip_reason: ['X'] });
    expect(filter('origin', 'LEAD')).toEqual({ origin: ['LEAD'] });
    expect(filter('info_missing', 'true')).toEqual({ info_missing: true });
    expect(filter('test_level', 'S')).toEqual({ test_level: ['S'] });
  });
  it('nhóm «Chưa có»: trường luôn có giá trị không lọc; trường có thể trống gửi empty_fields', () => {
    expect(filter('stage_changed_at', '')).toEqual({});
    expect(filter('origin', '')).toEqual({});
    expect(filter('self_rating', '')).toEqual({ empty_fields: ['self_rating'] });
    expect(filter('external_order_closed_on', '')).toEqual({ empty_fields: ['order_closed'] });
    expect(filter('test_at', '')).toEqual({ empty_fields: ['test_at'] });
  });
  it('mọi trường nhóm mới đều có tên gửi máy chủ', () => {
    for (const k of [
      'assigned_at',
      'updated_at',
      'stage_changed_at',
      'last_activity_at',
      'test_at',
    ]) {
      expect(GROUP_FIELD_OF[k]).toBe(k);
    }
  });
  it('ghép khoảng ngày: lấy phần giao của bộ lọc đang chọn và của nhóm', () => {
    const merged = mergeLeadFilters(
      { assigned_from: '2026-01-01T00:00:00.000Z', assigned_to: '2026-12-31T00:00:00.000Z' },
      { assigned_from: '2026-04-01T00:00:00.000Z', assigned_to: '2026-07-01T00:00:00.000Z' },
    );
    expect(merged).toEqual({
      assigned_from: '2026-04-01T00:00:00.000Z',
      assigned_to: '2026-07-01T00:00:00.000Z',
    });
  });
});
