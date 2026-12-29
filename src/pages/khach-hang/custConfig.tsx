// Cấu hình hai danh sách Khách hàng (khuôn K03): KH-01 Phụ huynh, KH-04 Học sinh. Tìm, lọc, sắp xếp, phân trang ở máy chủ.
import type { ReactNode } from 'react';
import { Link } from 'react-router';
import type { ListConfig, ListState } from '../../list/types';
import { Tag } from '../../ui/Data';
import {
  STUDENT_STATUS_LABEL,
  type ParentRow,
  type StudentRow,
  type StudentStatus,
} from './custTypes';
import { maCuTheoVai } from '../../lib/maCu';
import { formatPhone } from '../lead/leadFormat';

/**
 * Ô «Đang học tại», «Lớp» khi chưa có lớp: em (hoặc con) có ghi danh Chờ xếp lớp thì ghi rõ, không để «—» trông như lỗi
 * (Soi UX 22/12, KH-L1 dòng 2; mig 975).
 */
export function emptyPlace(row: { waiting_class?: boolean | undefined }): ReactNode {
  return row.waiting_class ? (
    <span className="text-on-warning-subtle">Chờ xếp lớp</span>
  ) : (
    <span className="text-fg-muted">—</span>
  );
}

export const EMPTY_CUST_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

export const parentPath = (id: string) => `/crm/phu-huynh/${id}`;
export const studentPath = (id: string) => `/crm/hoc-sinh/${id}`;

type Option = { value: string; label: string };

/** Mig 1103: lựa chọn của điều kiện «Năm sinh» (danh sách Học sinh). */
export const BIRTH_YEAR_OPTIONS: Option[] = [{ value: 'THIEU', label: 'Thiếu năm sinh' }];

/** Mig 1103: lựa chọn của điều kiện «Tên» (danh sách Phụ huynh). */
export const PARENT_NAME_OPTIONS: Option[] = [{ value: 'THIEU', label: 'Thiếu tên phụ huynh' }];

/** Chữ cột Khối: em chưa có năm sinh thì khối lấy từ file nạp, ghi «theo file». */
export function gradeText(grade: number | null, birthYearMissing?: boolean): string {
  if (!grade) return birthYearMissing ? 'Thiếu năm sinh' : '—';
  return birthYearMissing ? `Lớp ${grade} (theo file)` : `Lớp ${grade}`;
}

const STATUS_TONE: Record<StudentStatus, 'success' | 'warning' | 'neutral' | 'info'> = {
  DANG_HOC: 'success',
  BAO_LUU: 'warning',
  DUNG: 'neutral',
  TIEM_NANG: 'info',
};

/** canMoney: người xem được Phiếu thu mới có bộ lọc Số dư (máy chủ cũng chặn, mig 996). */
export function buildParentConfig(branches: Option[], canMoney = false): ListConfig<ParentRow> {
  return {
    screenCode: 'KH-01',
    title: 'Phụ huynh',
    // Mig 1024: tìm được phụ huynh theo tên con (tên phụ huynh thường chỉ là «Ms Hương»).
    searchPlaceholder: 'Tìm tên, tên con, số điện thoại, mã…',
    columns: [
      {
        key: 'code',
        label: 'Mã',
        locked: true,
        render: (r) => <span className="tabular">{r.code}</span>,
      },
      {
        key: 'name',
        label: 'Họ tên',
        locked: true,
        primary: true,
        sortable: true,
        render: (r) => (
          <Link to={parentPath(r.id)} className="font-medium text-link hover:underline">
            {r.full_name}
          </Link>
        ),
      },
      // Soi UX Khách hàng vòng hai (dữ liệu thật CS2): 19 dòng «Ms Hương» giống hệt trên một trang; tên con phân biệt được (mig 1024).
      // Bố cục như bản chính 22/12 (anh chốt 09:45 29/12): cột ẩn sẵn, bật ở «Cột»; tìm theo tên con vẫn chạy.
      {
        key: 'kids',
        label: 'Các con',
        defaultVisible: false,
        render: (r) => {
          const names = r.children_names ?? [];
          return names.length > 0 ? (
            <span className="block max-w-64 truncate" title={names.join(', ')}>
              {names.join(', ')}
            </span>
          ) : (
            <span className="text-fg-muted">—</span>
          );
        },
      },
      {
        key: 'status',
        label: 'Tình trạng',
        render: (r) => (
          <Tag tone={r.is_studying ? 'success' : 'neutral'}>
            {r.is_studying ? 'Có con đang học' : 'Chưa có con đang học'}
          </Tag>
        ),
      },
      { key: 'branch', label: 'Cơ sở tiếp nhận', render: (r) => r.branch_code },
      {
        key: 'studying',
        label: 'Đang học tại',
        render: (r) => (r.studying_at.length > 0 ? r.studying_at.join(', ') : emptyPlace(r)),
      },
      {
        key: 'phone',
        label: 'SĐT',
        render: (r) => <span className="tabular whitespace-nowrap">{formatPhone(r.phone)}</span>,
      },
      { key: 'children', label: 'Số con', numeric: true, render: (r) => r.children_count },
    ],
    quickGroups: [
      {
        key: 'status',
        label: 'Tình trạng',
        options: [
          { value: 'DANG_HOC', label: 'Có con đang học' },
          { value: 'CHUA_DANG_HOC', label: 'Chưa có con đang học' },
        ],
      },
      // Thư Chat 16:18 25/12: lọc «Thiếu tên phụ huynh» ở Lọc nhanh (vẫn giữ ở Lọc nâng cao).
      { key: 'missing', label: 'Cần bổ sung', options: PARENT_NAME_OPTIONS },
    ],
    filterFields: [
      { key: 'branch', label: 'Cơ sở tiếp nhận', type: 'select', ops: ['eq'], options: branches },
      { key: 'studying', label: 'Đang học tại', type: 'select', ops: ['eq'], options: branches },
      // Mig 1103: phụ huynh nạp chưa có tên, để bổ sung ở màn Sửa.
      {
        key: 'name_missing',
        label: 'Tên',
        type: 'select',
        ops: ['eq'],
        options: PARENT_NAME_OPTIONS,
      },
      // Soi UX Khách hàng 22/12 dòng 3 (mig 996): việc CSKH hằng ngày.
      ...(canMoney
        ? [
            {
              key: 'balance',
              label: 'Số dư',
              type: 'select' as const,
              ops: ['eq' as const],
              options: [
                { value: 'NO', label: 'Còn nợ' },
                { value: 'THUA', label: 'Thu thừa' },
              ],
            },
          ]
        : []),
      { key: 'last_contact', label: 'Lần liên hệ cuối', type: 'date', ops: ['to'] },
    ],
    groupFields: [
      {
        key: 'status',
        label: 'Tình trạng',
        value: (r) => (r.is_studying ? 'DANG_HOC' : 'CHUA_DANG_HOC'),
      },
      { key: 'branch', label: 'Cơ sở tiếp nhận', value: (r) => r.branch_code },
    ],
    dateFields: [],
    views: ['list'],
  };
}

export function buildStudentConfig(
  branches: Option[],
  grades: Option[],
  laQuanTri = false,
): ListConfig<StudentRow> {
  return {
    screenCode: 'KH-04',
    title: 'Học sinh',
    searchPlaceholder: 'Tìm tên, mã, mã cũ…',
    columns: [
      {
        key: 'code',
        label: 'Mã',
        locked: true,
        render: (r) => (
          <span className="flex flex-col">
            <span className="tabular">{r.code}</span>
            {/* Thư Chat 17:56 25/12: mã cũ dài cắt bằng dấu ba chấm, rê chuột thấy đủ (cột Mã không đẩy bảng ở khổ 1280). */}
            {maCuTheoVai(r.legacy_ref, laQuanTri) && (
              <span
                className="block max-w-32 truncate text-caption text-fg-muted"
                title={maCuTheoVai(r.legacy_ref, laQuanTri) ?? undefined}
              >
                {maCuTheoVai(r.legacy_ref, laQuanTri)}
              </span>
            )}
          </span>
        ),
      },
      {
        key: 'name',
        label: 'Họ tên',
        locked: true,
        primary: true,
        sortable: true,
        render: (r) => (
          <Link to={studentPath(r.id)} className="font-medium text-link hover:underline">
            {r.full_name}
          </Link>
        ),
      },
      // Soi UX Khách hàng vòng hai: «Lớp / 2», SĐT gãy dòng vì cột Lớp dài; Khối, SĐT không xuống dòng, Lớp cắt «…» có rê chuột.
      {
        key: 'grade',
        label: 'Khối',
        render: (r) => (
          <span className="whitespace-nowrap">{gradeText(r.grade, r.birth_year_missing)}</span>
        ),
      },
      {
        key: 'status',
        label: 'Tình trạng',
        render: (r) => <Tag tone={STATUS_TONE[r.status]}>{STUDENT_STATUS_LABEL[r.status]}</Tag>,
      },
      { key: 'branch', label: 'Cơ sở tiếp nhận', render: (r) => r.branch_code },
      {
        key: 'studying',
        label: 'Đang học tại',
        render: (r) => (r.studying_at.length > 0 ? r.studying_at.join(', ') : emptyPlace(r)),
      },
      {
        key: 'classes',
        label: 'Lớp',
        render: (r) =>
          r.classes.length > 0 ? (
            <span className="block max-w-64 truncate" title={r.classes.join(', ')}>
              {r.classes.join(', ')}
            </span>
          ) : (
            emptyPlace(r)
          ),
      },
      { key: 'parent', label: 'Phụ huynh', defaultVisible: false, render: (r) => r.parent_name },
      {
        key: 'phone',
        label: 'SĐT phụ huynh',
        render: (r) => (
          <span className="tabular whitespace-nowrap">
            {r.parent_phone ? formatPhone(r.parent_phone) : '—'}
          </span>
        ),
      },
    ],
    quickGroups: [
      {
        key: 'status',
        label: 'Tình trạng',
        options: (Object.keys(STUDENT_STATUS_LABEL) as StudentStatus[]).map((value) => ({
          value,
          label: STUDENT_STATUS_LABEL[value],
        })),
      },
      // Thư Chat 16:18 25/12: lọc «Thiếu năm sinh» ở Lọc nhanh (vẫn giữ ở Lọc nâng cao).
      { key: 'missing', label: 'Cần bổ sung', options: BIRTH_YEAR_OPTIONS },
    ],
    filterFields: [
      { key: 'branch', label: 'Cơ sở tiếp nhận', type: 'select', ops: ['eq'], options: branches },
      { key: 'grade', label: 'Khối', type: 'select', ops: ['eq'], options: grades },
      // Mig 1103: lọc em nạp chưa có năm sinh để bổ sung.
      {
        key: 'birth_year',
        label: 'Năm sinh',
        type: 'select',
        ops: ['eq'],
        options: BIRTH_YEAR_OPTIONS,
      },
    ],
    // Canvas KH04: nhóm Tình trạng, Khối, Cơ sở tiếp nhận (máy chủ đếm, migration 614).
    groupFields: [
      { key: 'status', label: 'Tình trạng', value: (r) => r.status },
      { key: 'grade', label: 'Khối', value: (r) => (r.grade ? String(r.grade) : '') },
      { key: 'branch', label: 'Cơ sở tiếp nhận', value: (r) => r.branch_code },
    ],
    dateFields: [],
    views: ['list'],
  };
}
