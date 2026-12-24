// Soi UX Cấu hình dòng 2: Gói bán dùng khuôn danh sách chung; lọc nhanh Trạng thái, Loại gói, Môn chuyển thành bộ lọc máy chủ.
import { describe, expect, it } from 'vitest';
import { visibleColumnKeys } from '../../list/state';
import {
  buildPackageConfig,
  EMPTY_PACKAGE_STATE,
  packageFilters,
  packageGroupFilter,
} from './packageConfig';
import { toServerFilters } from './usePackageData';

describe('packageFilters', () => {
  it('không chọn gì: chỉ có ô tìm', () => {
    expect(packageFilters('toan', {})).toEqual({
      q: 'toan',
      status: '',
      type: '',
      subject: '',
      grade: '',
    });
  });
  it('lọc nhanh mỗi nhóm một giá trị thành bộ lọc máy chủ', () => {
    expect(
      packageFilters('', { status: ['inactive'], type: ['LC'], subject: ['TOAN'], grade: ['K09'] }),
    ).toEqual({ q: '', status: 'inactive', type: 'LC', subject: 'TOAN', grade: 'K09' });
  });
  it('giá trị trạng thái lạ bị bỏ, không gửi lên máy chủ', () => {
    expect(packageFilters('', { status: ['xoa'] }).status).toBe('');
  });
});

describe('Gói bán: bộ lọc máy chủ và Group By (mig 1090)', () => {
  it('chỉ gửi trường có giá trị; lọc Khối gửi mã khối', () => {
    expect(toServerFilters(packageFilters('', { grade: ['K09'] }))).toEqual({ grade: 'K09' });
    expect(toServerFilters(packageFilters('  ', {}))).toEqual({});
  });
  it('mở nhóm: môn trống là gói không môn, không bỏ lọc', () => {
    expect(packageGroupFilter('subject', '')).toEqual({ no_subject: true });
    expect(packageGroupFilter('subject', 'TOAN')).toEqual({ subject: 'TOAN' });
    expect(packageGroupFilter('type', 'LC')).toEqual({ type: 'LC' });
    expect(packageGroupFilter('status', 'inactive')).toEqual({ status: 'inactive' });
  });
  it('có Group By theo Loại gói, Môn, Trạng thái và lọc nhanh Khối', () => {
    const catalogs = { name: () => undefined, options: () => [] } as unknown as Parameters<
      typeof buildPackageConfig
    >[0]['catalogs'];
    const config = buildPackageConfig({ catalogs, types: [], subjects: [], rowAction: () => null });
    expect(config.groupFields.map((g) => g.key)).toEqual(['type', 'subject', 'status']);
    expect(config.quickGroups.map((g) => g.key)).toContain('grade');
  });
});

describe('thứ tự cột Gói bán', () => {
  it('Trạng thái và Thao tác đứng cuối, không bị dồn lên sau Mã gói', () => {
    const catalogs = { name: () => undefined, options: () => [] } as unknown as Parameters<
      typeof buildPackageConfig
    >[0]['catalogs'];
    const config = buildPackageConfig({ catalogs, types: [], subjects: [], rowAction: () => null });
    expect(visibleColumnKeys(config, EMPTY_PACKAGE_STATE)).toEqual([
      'code',
      'name',
      'type',
      'subject',
      'grade',
      'status',
      'actions',
    ]);
  });
});
