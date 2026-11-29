// CHUNG-14 · Trang chủ CRM bản rút gọn (canvas 1bcc, CHUNG14_rut_gon, CHUNG14_rut_gon_dt; thay K09b, K09c_*):
// ba ô đếm và vài việc gấp nhất; danh sách đầy đủ ở «Việc của tôi». Một lần gọi app.list_my_work (quyền, phạm vi, công tắc do máy chủ quyết).
import { useQuery } from '@tanstack/react-query';
import { errorOf, rpc, useDb } from '../../lib/db';
import { formatVnDayLong } from '../../lib/vnDay';
import { ALL_BRANCHES } from '../../nav/access';
import { useAccess } from '../../nav/AccessContext';
import { Button, ButtonLink } from '../../ui/Button';
import { Skeleton, Tag } from '../../ui/Data';
import { StateView } from '../../ui/Feedback';
import { cn } from '../../ui/cn';
import {
  URGENCY_GROUPS,
  cardTitle,
  dueText,
  itemLink,
  urgentItems,
} from '../viec-cua-toi/workLogic';
import type { Urgency, WorkPage } from '../viec-cua-toi/workTypes';

/** Khung máy tính vẽ bốn dòng «Gấp nhất», khung điện thoại ba dòng. */
const URGENT_ROWS = 4; // allow-number: số dòng theo khung CHUNG14, không phải ngưỡng nghiệp vụ
const URGENT_ROWS_PHONE = 3; // allow-number: số dòng theo khung CHUNG14_dt, không phải ngưỡng nghiệp vụ

const TILE_BORDER: Record<Urgency, string> = {
  NOW: 'border-l-danger-solid',
  TODAY: 'border-l-warning-solid',
  SOON: 'border-l-info-solid',
};

export function CrmHome() {
  const access = useAccess();
  const supabase = useDb();
  // Admin, Kế toán chọn cơ sở ở thanh trên thì số liệu theo cơ sở đó; người một cơ sở do máy chủ quyết.
  const branchId =
    access.seesAllBranches && access.selectedBranch !== ALL_BRANCHES ? access.selectedBranch : null;
  const query = useQuery({
    queryKey: ['my-work', 'home', branchId],
    queryFn: () =>
      rpc<WorkPage>(supabase, 'list_my_work', {
        p_filters: branchId ? { branch_id: branchId } : {},
        p_limit: URGENT_ROWS,
        p_offset: 0,
      }),
  });
  const data = query.data;
  const now = new Date(query.dataUpdatedAt);
  const rows = data ? urgentItems(data.cards, URGENT_ROWS) : [];

  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-col gap-1">
        <h1 className="text-h1">Trang chủ</h1>
        <p className="text-fg-muted">
          {formatVnDayLong()} · Vài việc gấp nhất. Danh sách đầy đủ ở «Việc của tôi».
        </p>
      </div>
      {query.isError ? (
        <div className="rounded-card border border-border bg-surface">
          <StateView
            kind="error"
            headingLevel={2}
            title="Chưa tải được danh sách việc."
            actions={<Button onClick={() => void query.refetch()}>Thử lại</Button>}
          >
            {errorOf(query.error).message}
          </StateView>
        </div>
      ) : (
        <>
          <dl className="grid grid-cols-3 gap-2 sm:gap-3">
            {URGENCY_GROUPS.map((g) => (
              <div
                key={g.urgency}
                className={cn(
                  'rounded-card border border-l-4 border-border bg-surface px-3 py-2 sm:px-4 sm:py-3',
                  TILE_BORDER[g.urgency],
                )}
              >
                <dt className="text-caption text-fg-muted">{g.label}</dt>
                <dd className="tabular font-display text-h2">
                  {data ? data.counts[g.count] : '–'}
                </dd>
              </div>
            ))}
          </dl>
          <section
            aria-labelledby="home-urgent"
            className="rounded-card border border-border bg-surface p-4"
          >
            <div className="flex items-center justify-between gap-2 pb-2">
              <h2 id="home-urgent" className="text-h4">
                Gấp nhất
              </h2>
              <ButtonLink to="/crm/viec-cua-toi" size="sm">
                Xem tất cả
              </ButtonLink>
            </div>
            {!data ? (
              <div role="status" aria-label="Đang tải" className="flex flex-col gap-3">
                <Skeleton className="h-14" />
                <Skeleton className="h-14" />
              </div>
            ) : rows.length === 0 ? (
              <StateView kind="empty" headingLevel={2} title="Chưa có việc nào cần làm">
                Khi có lịch hẹn, phiếu Test, buổi học hay việc chờ duyệt cần xử lý, việc sẽ tự hiện
                ở đây.
              </StateView>
            ) : (
              <ul className="flex flex-col divide-y divide-border border-t border-border">
                {rows.map(({ card, item }, index) => {
                  const group = URGENCY_GROUPS.find((g) => g.urgency === item.urgency)!;
                  const due = dueText(item, now);
                  return (
                    <li
                      key={`${item.signal}:${item.entity_id}`}
                      className={cn(
                        'flex items-center gap-3 py-2.5',
                        index >= URGENT_ROWS_PHONE && 'max-sm:hidden',
                      )}
                    >
                      <div className="min-w-0 flex-1">
                        <p className="font-medium">{item.title}</p>
                        <p className="text-caption text-fg-muted">
                          {[cardTitle(card), item.why, due].filter(Boolean).join(' · ')}
                        </p>
                      </div>
                      <span className="max-sm:hidden">
                        <Tag tone={group.tone}>{group.label}</Tag>
                      </span>
                      <ButtonLink
                        to={itemLink(item, access.can('ATTENDANCE', 'SUA')).to}
                        variant="primary"
                        size="sm"
                        aria-label={`Mở: ${item.title}, ${cardTitle(card)}`}
                      >
                        Mở
                      </ButtonLink>
                    </li>
                  );
                })}
              </ul>
            )}
          </section>
        </>
      )}
    </div>
  );
}
