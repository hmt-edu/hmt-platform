// Gọi dữ liệu màn Gói bán (CH-01). Danh sách và số đếm Group By qua hàm máy chủ (mig 1090: list_sales_packages,
// sales_package_group_counts), chạy với quyền người gọi nên vẫn theo RLS của bảng (Cấu hình bán hàng · Xem).
// Ghi qua hàm DB save_sales_package, set_config_active (Admin).
import type { SupabaseClient } from '@supabase/supabase-js';
import { keepPreviousData, useQuery, useQueryClient } from '@tanstack/react-query';
import { useCallback } from 'react';
import { rpc, useDb } from '../../lib/db';
import type { GroupCounts } from '../lead/leadTypes';
import { sanitizeSearchTerm } from './packageLogic';

export type PackageRow = {
  id: string;
  code: string;
  name: string;
  package_type_code: string;
  subject_code: string | null;
  grade_from_code: string | null;
  grade_to_code: string | null;
  /** Mọi khối sản phẩm bán được (PRODUCT_GRADE); cột Khối hiện theo danh sách này. */
  grade_codes: string[] | null;
  is_active: boolean;
  legacy_ref: string | null;
};

export type PackageFilters = {
  q: string;
  status: '' | 'active' | 'inactive';
  type: string;
  subject: string;
  /** Mã khối sản phẩm (PRODUCT_GRADE): gói bán được cho khối này (mig 1090). */
  grade: string;
};

/** Bộ lọc gửi máy chủ; nhóm «Chưa có» môn của Group By thêm no_subject. */
export type PackageServerFilters = Record<string, unknown>;

export function toServerFilters(f: PackageFilters): PackageServerFilters {
  const out: PackageServerFilters = {};
  const q = sanitizeSearchTerm(f.q);
  if (q !== '') out.q = q;
  if (f.status !== '') out.status = f.status;
  if (f.type !== '') out.type = f.type;
  if (f.subject !== '') out.subject = f.subject;
  if (f.grade !== '') out.grade = f.grade;
  return out;
}

export function usePackagePage(
  filters: PackageServerFilters,
  offset: number,
  limit: number | null,
  enabled = true,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['package-list', filters, offset, limit],
    enabled: enabled && limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<{ total: number; rows: PackageRow[] }>(supabase, 'list_sales_packages', {
        p_filters: filters,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

/** Đếm nhóm cho Group By (một đến hai cấp: Loại gói, Môn, Trạng thái), tính ở máy chủ. */
export function usePackageGroupCounts(filters: PackageServerFilters, fields: string[]) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['package-list', 'groups', filters, fields],
    enabled: fields.length > 0,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<GroupCounts>(supabase, 'sales_package_group_counts', {
        p_filters: filters,
        p_fields: fields,
      }),
  });
}

export function useRefreshPackages() {
  const client = useQueryClient();
  return useCallback(async () => {
    await client.invalidateQueries({ queryKey: ['package-list'] });
  }, [client]);
}

export type PackageInput = {
  code: string;
  name: string;
  package_type_code: string;
  subject_code: string;
  grade_from_code: string;
  grade_to_code: string;
  legacy_ref: string;
};

export function createPackage(supabase: SupabaseClient, input: PackageInput): Promise<string> {
  return rpc<string>(supabase, 'save_sales_package', { p_id: null, p_data: input });
}

/** Sửa gói: chỉ tên và mã cũ (mã, loại, môn, khối không đổi). */
export async function editPackage(
  supabase: SupabaseClient,
  id: string,
  data: { name: string; legacy_ref: string },
): Promise<void> {
  await rpc<unknown>(supabase, 'save_sales_package', { p_id: id, p_data: data });
}

/** Ngừng bán hoặc Dùng lại (không xoá gói; đơn đã tạo giữ nguyên). */
export async function setPackageActive(
  supabase: SupabaseClient,
  id: string,
  active: boolean,
): Promise<void> {
  await rpc<unknown>(supabase, 'set_config_active', {
    p_entity: 'PACKAGE',
    p_id: id,
    p_active: active,
  });
}

/** QT-L4 (mig 977): gói KHÁC đang dùng mã cũ đang gõ (so không phân biệt hoa thường); không có thì null. Chỉ báo, không chặn lưu. */
export function useLegacyRefTaken(legacyRef: string, excludeId: string | null) {
  const supabase = useDb();
  const term = legacyRef.trim();
  return useQuery({
    queryKey: ['package-legacy-ref-taken', term, excludeId],
    enabled: term !== '',
    queryFn: async () => {
      const rows = await rpc<{ id: string; code: string; name: string }[]>(
        supabase,
        'package_legacy_ref_taken',
        { p_legacy_ref: term, p_exclude_id: excludeId },
      );
      return rows[0] ?? null;
    },
  });
}
