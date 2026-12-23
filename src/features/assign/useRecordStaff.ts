import { useMemo } from 'react';
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import type { FilterField } from '../../list/types';

export type RecordStaffRow = {
  id: string;
  display_name: string;
  branch_code: string | null;
  is_locked: boolean;
  is_owner: boolean;
  is_supporter: boolean;
};

type Option = { value: string; label: string };
export type StaffFilterOptions = { owners: Option[]; supporters: Option[] };

/** Lựa chọn «Chưa giao» ở ô Sale hỗ trợ (gửi máy chủ là khoá `supporter_none`, mig 900). */
export const NO_SUPPORTER = 'CHUA_GIAO';

const optionOf = (row: RecordStaffRow): Option => ({
  value: row.id,
  label: `${row.display_name}${row.branch_code ? ` · ${row.branch_code}` : ''}${row.is_locked ? ' (đã khoá)' : ''}`,
});

export function staffFilterOptions(rows: RecordStaffRow[] | undefined): StaffFilterOptions {
  return {
    owners: (rows ?? []).filter((r) => r.is_owner).map(optionOf),
    supporters: (rows ?? []).filter((r) => r.is_supporter).map(optionOf),
  };
}

/** Người đang phụ trách, hỗ trợ lead hoặc cơ hội trong phạm vi được xem (mig 900): ô chọn của hộp Lọc nâng cao. */
export function useStaffFilterOptions(entityType: 'LEAD' | 'OPPORTUNITY'): StaffFilterOptions {
  const supabase = useDb();
  const { data } = useQuery({
    queryKey: ['record-staff', entityType],
    queryFn: () =>
      rpc<RecordStaffRow[]>(supabase, 'list_record_staff', { p_entity_type: entityType }),
  });
  return useMemo(() => staffFilterOptions(data), [data]);
}

/** Hai ô lọc theo Sale, dùng chung cho Lead và Cơ hội. Phụ trách là cột bắt buộc nên không có «Chưa giao». */
export function staffFilterFields<Row>(staff: StaffFilterOptions | undefined): FilterField<Row>[] {
  return [
    { key: 'owner', label: 'Sale phụ trách', type: 'multi', options: staff?.owners ?? [] },
    {
      key: 'supporter',
      label: 'Sale hỗ trợ',
      type: 'multi',
      options: [{ value: NO_SUPPORTER, label: 'Chưa giao' }, ...(staff?.supporters ?? [])],
    },
  ];
}
