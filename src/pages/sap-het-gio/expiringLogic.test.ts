import { describe, expect, it } from 'vitest';
import {
  dateText,
  expiringSortParam,
  projectedEndText,
  expiringIntro,
  hoursText,
  noUpsaleText,
  statusName,
  statusTone,
  expiringBranchCondition,
  expiringConditionFilters,
  expiringGroupFilter,
} from './expiringLogic';

describe('GD-07 expiringLogic', () => {
  it('tên và màu tình trạng', () => {
    expect(statusName('HET_GIO')).toBe('Hết giờ');
    expect(statusName('SAP_HET_GIO')).toBe('Sắp hết giờ');
    expect(statusName('QUA_HAN_CON_GIO')).toBe('Quá hạn gói, còn giờ');
    expect(statusName('SAP_HET_HAN_GOI')).toBe('Sắp hết hạn gói');
    expect(statusTone('SAP_HET_HAN_GOI')).toBe('warning');
    expect(statusTone('HET_GIO')).toBe('danger');
    expect(statusTone('SAP_HET_GIO')).toBe('warning');
    expect(statusTone('QUA_HAN_CON_GIO')).toBe('neutral');
  });
  it('ngày dd/mm/yyyy, rỗng thì gạch ngang', () => {
    expect(dateText('2026-11-30')).toBe('30/11/2026');
    expect(dateText(null)).toBe('—');
  });
  it('giờ còn kiểu Việt', () => {
    expect(hoursText(3)).toBe('3');
    expect(hoursText(2.5)).toBe('2,5');
    expect(hoursText(9.09)).toBe('9,09');
    expect(hoursText(0)).toBe('0');
  });
});

describe('GD-07 câu theo canvas', () => {
  it('Hết giờ chưa có phiếu: chờ đợt quét đêm; trạng thái khác gạch ngang', () => {
    expect(noUpsaleText('HET_GIO')).toBe('Chưa có phiếu · chờ đợt quét đêm');
    expect(noUpsaleText('SAP_HET_GIO')).toBe('—');
  });

  it('Chat 09:37 29/12 (mig 1134): cơ sở tắt tự sinh phiếu thì không hứa đợt quét đêm', () => {
    expect(noUpsaleText('HET_GIO', false)).toBe('Chưa có phiếu');
    expect(noUpsaleText('HET_GIO', true)).toBe('Chưa có phiếu · chờ đợt quét đêm');
    expect(noUpsaleText('SAP_HET_GIO', false)).toBe('—');
  });
  it('câu giới thiệu lấy ngưỡng từ tham số, không viết cứng', () => {
    const t = expiringIntro({ privateClass: 7, group: 13, groupHigh: 19 }, 21, '20/11/2026');
    expect(t).toContain('lớp riêng 7 giờ');
    expect(t).toContain('lớp chung 13 giờ');
    expect(t).toContain('lớp chung khối cao 19 giờ');
    expect(t).toContain('≤ 21 ngày');
    expect(t).toContain('20/11/2026');
  });
  it('chưa đọc được tham số thì chỉ còn câu đầu', () => {
    expect(expiringIntro(null, 30, 'x')).toBe(
      'Mỗi dòng là một học sinh trong một lớp; giờ còn là tổng các ghi danh còn hiệu lực.',
    );
  });
});

describe('Hết giờ dự kiến (Soi UX GD-07 dòng 69)', () => {
  it('còn giờ mà chưa tính được ngày thì «Chưa có lịch»', () => {
    expect(projectedEndText(null, 8)).toBe('Chưa có lịch');
    expect(projectedEndText(null, 0)).toBe('—');
    expect(projectedEndText('2027-01-05', 8)).toBe('05/01/2027');
  });
});

describe('GD-07 nhóm, lọc Cơ sở, Lớp (mig 1027)', () => {
  it('mở nhóm Cơ sở, Lớp gửi đúng khoá lọc', () => {
    expect(expiringGroupFilter('branch', 'b1')).toEqual({ branch_id: 'b1' });
    expect(expiringGroupFilter('class', 'c1')).toEqual({ class_id: 'c1' });
    expect(expiringGroupFilter('status', 'HET_GIO')).toEqual({ status: ['HET_GIO'] });
    expect(expiringGroupFilter('class', '')).toEqual({});
  });
  it('điều kiện Cơ sở là … thành branch_id', () => {
    expect(expiringBranchCondition([{ field: 'branch', op: 'eq', value: 'b1' }])).toBe('b1');
    expect(expiringBranchCondition([{ field: 'branch', op: 'eq', value: '' }])).toBeUndefined();
    expect(expiringBranchCondition([])).toBeUndefined();
  });
});

describe('GD-07 lọc nâng cao Môn, CSKH (mig 1059, Soi UX dòng 67)', () => {
  it('điều kiện Cơ sở, Môn, CSKH thành khoá máy chủ', () => {
    expect(
      expiringConditionFilters([
        { field: 'branch', op: 'eq', value: 'b1' },
        { field: 'subject', op: 'eq', value: 'TOAN' },
        { field: 'cskh', op: 'eq', value: ['u1'] },
      ]),
    ).toEqual({ branch_id: 'b1', subject_code: 'TOAN', cskh_id: 'u1' });
  });
  it('bỏ điều kiện trống, trường lạ', () => {
    expect(
      expiringConditionFilters([
        { field: 'subject', op: 'eq', value: '' },
        { field: 'creator', op: 'eq', value: 'x' },
      ]),
    ).toEqual({});
  });
});

describe('GD-07 sắp ở máy chủ (Soi UX Đào tạo dòng 72, mig 1068)', () => {
  it('Giờ còn, Hết giờ dự kiến, Hạn gói đổi thành tham số sort; không chọn thì Giờ còn tăng dần', () => {
    expect(expiringSortParam(null)).toBe('hours_asc');
    expect(expiringSortParam({ key: 'hours', direction: 'desc' })).toBe('hours_desc');
    expect(expiringSortParam({ key: 'end', direction: 'asc' })).toBe('end_asc');
    expect(expiringSortParam({ key: 'validity', direction: 'desc' })).toBe('validity_desc');
    expect(expiringSortParam({ key: 'student', direction: 'asc' })).toBe('hours_asc');
  });
});
