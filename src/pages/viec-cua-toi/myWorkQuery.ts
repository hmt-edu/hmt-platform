// Khoá và hàm gọi app.list_my_work của «Việc của tôi», dùng chung cho màn và cho lệnh gọi sớm ở route (Chat 13:51 28/12).
// Gọi sớm: route dựng PrefetchMyWork cạnh màn (trong GatedCrmEntry, tức đã qua quyền), nên lệnh đi ngay khi qua quyền, song song với
// tải mã màn; màn dùng lại đúng lượt đó (cùng khoá), không gọi hai lần. Tệp nhỏ, không kéo mã màn vào gói chính.
import { useQueryClient } from '@tanstack/react-query';
import { useEffect } from 'react';
import { ALL_BRANCHES } from '../../nav/access';
import { useAccess } from '../../nav/AccessContext';
import { rpc, useDb, useIntSetting } from '../../lib/db';
import type { WorkPage } from './workTypes';

type Db = ReturnType<typeof useDb>;

/** Cơ sở đang xem (người xem nhiều cơ sở chọn một cơ sở) hoặc null khi xem tất cả / chỉ một cơ sở. */
export function useMyWorkBranch(): string | null {
  const access = useAccess();
  return access.seesAllBranches && access.selectedBranch !== ALL_BRANCHES
    ? access.selectedBranch
    : null;
}

export function myWorkQuery(
  db: Db,
  branchId: string | null,
  page: number,
  pageSize: number | null,
) {
  return {
    queryKey: ['my-work', branchId, page, pageSize],
    queryFn: () =>
      rpc<WorkPage>(db, 'list_my_work', {
        p_filters: branchId ? { branch_id: branchId } : {},
        p_limit: pageSize,
        p_offset: (page - 1) * (pageSize ?? 0),
      }),
  };
}

/** Gọi sớm trang đầu của «Việc của tôi» khi đã biết cỡ trang. Không vẽ gì. */
export function PrefetchMyWork() {
  const db = useDb();
  const client = useQueryClient();
  const branchId = useMyWorkBranch();
  const pageSize = useIntSetting('list_page_size_default');
  useEffect(() => {
    if (pageSize === null) return;
    void client.prefetchQuery(myWorkQuery(db, branchId, 1, pageSize));
  }, [db, client, branchId, pageSize]);
  return null;
}
