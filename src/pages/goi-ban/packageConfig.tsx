// Cấu hình danh sách Gói bán (CH-01) theo khuôn danh sách chung (K03), như Chiến dịch (Soi UX Cấu hình dòng 2).
// Tìm, lọc nhanh Trạng thái, Loại gói, Môn, phân trang ở máy chủ (bảng app.sales_package qua RLS).
// Chưa có Group By và lọc Khối: máy chủ chưa có hàm đếm nhóm cho gói; Khối là khoảng (từ, đến) nên cần hàm lọc riêng.
import type { ReactNode } from 'react';
import { FromLink } from '../../layout/FromLink';
import type { ListConfig, ListState } from '../../list/types';
import { Tag } from '../../ui/Data';
import type { useLeadCatalogs } from '../lead/useCatalogs';
import type { PackageFilters, PackageRow } from './usePackageData';

type Catalogs = ReturnType<typeof useLeadCatalogs>;
type Option = { value: string; label: string };

export const EMPTY_PACKAGE_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

/** Bộ lọc gửi máy chủ từ ô tìm và lọc nhanh (mỗi nhóm chọn một giá trị). */
export function packageFilters(q: string, quick: Record<string, string[]>): PackageFilters {
  const status = quick.status?.[0];
  return {
    q,
    status: status === 'active' || status === 'inactive' ? status : '',
    type: quick.type?.[0] ?? '',
    subject: quick.subject?.[0] ?? '',
  };
}

/** «Khối 3 đến Khối 7», «Khối 9», hoặc «—» khi gói không theo khối. */
export function gradeText(catalogs: Catalogs, r: PackageRow): string {
  if (!r.grade_from_code) return '—';
  const from = catalogs.name('GRADE', r.grade_from_code) ?? r.grade_from_code;
  return r.grade_to_code
    ? `${from} đến ${catalogs.name('GRADE', r.grade_to_code) ?? r.grade_to_code}`
    : from;
}

export function buildPackageConfig(opts: {
  catalogs: Catalogs;
  types: Option[];
  subjects: Option[];
  rowAction: (r: PackageRow) => ReactNode;
}): ListConfig<PackageRow> {
  const { catalogs, types, subjects, rowAction } = opts;
  return {
    screenCode: 'CH-01',
    title: 'Gói bán',
    searchPlaceholder: 'Tìm mã, tên, mã cũ…',
    columns: [
      {
        key: 'code',
        label: 'Mã gói',
        locked: true,
        primary: true,
        render: (r) => (
          <FromLink
            className="font-medium text-action-link underline"
            to={`/crm/cau-hinh/goi-ban/${r.id}`}
          >
            {r.code}
          </FromLink>
        ),
      },
      { key: 'name', label: 'Tên gói', render: (r) => r.name },
      {
        key: 'type',
        label: 'Loại gói',
        render: (r) => catalogs.name('PACKAGE_TYPE', r.package_type_code) ?? r.package_type_code,
      },
      {
        key: 'subject',
        label: 'Môn',
        render: (r) =>
          r.subject_code ? (catalogs.name('SUBJECT', r.subject_code) ?? r.subject_code) : '—',
      },
      { key: 'grade', label: 'Khối', render: (r) => gradeText(catalogs, r) },
      {
        key: 'legacy',
        label: 'Mã cũ (Sheet)',
        defaultVisible: false,
        render: (r) => r.legacy_ref ?? '',
      },
      {
        key: 'status',
        label: 'Trạng thái',
        render: (r) =>
          r.is_active ? <Tag tone="success">Đang bán</Tag> : <Tag tone="neutral">Ngừng</Tag>,
      },
      // Cột khoá luôn đứng đầu (visibleColumnKeys) nên chỉ khoá Mã gói; Trạng thái giữ thứ tự khai báo; Thao tác khoá và luôn đứng cuối (pinEnd).
      // QT-L4 (soi UX 22/12): Sửa, Ngừng trong menu «⋯» (tránh bấm nhầm Ngừng); Ngừng vẫn qua hộp xác nhận.
      { key: 'actions', label: 'Thao tác', locked: true, pinEnd: true, render: rowAction },
    ],
    quickGroups: [
      {
        key: 'status',
        label: 'Trạng thái',
        single: true,
        options: [
          { value: 'active', label: 'Đang bán' },
          { value: 'inactive', label: 'Ngừng' },
        ],
      },
      { key: 'type', label: 'Loại gói', single: true, options: types },
      { key: 'subject', label: 'Môn', single: true, options: subjects },
    ],
    filterFields: [],
    groupFields: [],
    dateFields: [],
    views: ['list'],
  };
}
