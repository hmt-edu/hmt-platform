// Màn danh sách Thông báo của CRM (Q-197, khung danh_sach, danh_sach_trong; chân chuông «Xem tất cả thông báo»; ô nổi gộp mở màn này
// lọc Chưa đọc qua ?chua-doc=1, thư Code F 14:15). Ai đăng nhập cũng xem thông báo của chính mình. Bấm một dòng: đánh dấu đã đọc, mở bản ghi.
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { crmNoticeIcon, notificationPath } from '../../layout/notificationLogic';
import { errorOf, rpc, useDb, useIntSetting } from '../../lib/db';
import { formatDateTime } from '../../lib/format';
import { Button } from '../../ui/Button';
import { ChipGroup } from '../../ui/ChipGroup';
import { Pagination, Table, Tag } from '../../ui/Data';
import { Alert, StateView } from '../../ui/Feedback';
import { DateInput } from '../../ui/Inputs';
import { Icon } from '../../ui/icons';
import { Select } from '../../ui/Overlays';
import { PageFrame } from '../../ui/PageHeader';
import { QueryErrorView } from '../../ui/QueryErrorView';
import { useToast } from '../../ui/toastContext';
import { useCatalogOptions } from '../gv/useCatalogOptions';
import {
  EMPTY_FILTERS,
  SYSTEM_SENDER,
  isFiltered,
  rangeError,
  useMyNotifications,
  type MyNotification,
  type NotificationFilters,
  type ReadFilter,
} from './notificationList';

/** Ô nổi gộp mở /crm/thong-bao?chua-doc=1 (Chat 14:22). */
const UNREAD_PARAM = 'chua-doc';
/** Mục «Tất cả loại» của ô Loại (ô chọn không nhận giá trị rỗng). */
const ALL_KINDS = '__tat_ca__';
const READ_OPTIONS: { value: ReadFilter; label: string }[] = [
  { value: 'all', label: 'Tất cả' },
  { value: 'unread', label: 'Chưa đọc' },
];

export function NotificationListPage() {
  const supabase = useDb();
  const client = useQueryClient();
  const navigate = useNavigate();
  const toast = useToast();
  const [params] = useSearchParams();
  const size = useIntSetting('list_page_size_default');
  const kinds = useCatalogOptions('NOTIFICATION_KIND');
  const unreadParam = params.get(UNREAD_PARAM) === '1';
  const [filters, setFilters] = useState<NotificationFilters>(() => ({
    ...EMPTY_FILTERS,
    read: unreadParam ? 'unread' : 'all',
  }));
  const [page, setPage] = useState(1);
  // Code F 17:19: đang ở trang mà bấm «Mở» ở ô nổi gộp thì địa chỉ đổi sang ?chua-doc=1; bộ lọc phải theo (so với lần trước lúc dựng).
  const [seenUnreadParam, setSeenUnreadParam] = useState(unreadParam);
  if (unreadParam !== seenUnreadParam) {
    setSeenUnreadParam(unreadParam);
    if (unreadParam) {
      setFilters((f) => ({ ...f, read: 'unread' }));
      setPage(1);
    }
  }
  const query = useMyNotifications(filters, page, size);
  const badRange = rangeError(filters);

  const change = (patch: Partial<NotificationFilters>) => {
    setFilters((f) => ({ ...f, ...patch }));
    setPage(1);
  };
  const refresh = () => {
    void client.invalidateQueries({ queryKey: ['notification-unread'] });
    void client.invalidateQueries({ queryKey: ['notification-list'] });
    void client.invalidateQueries({ queryKey: ['my-notifications'] });
  };

  async function openOne(n: MyNotification) {
    try {
      if (!n.read_at) await rpc<number>(supabase, 'mark_notifications_read', { p_id: n.id });
    } catch (e) {
      toast({ tone: 'danger', title: errorOf(e).message });
    } finally {
      refresh();
    }
    const path = notificationPath(n);
    if (path) void navigate(path);
  }

  const readAll = useMutation({
    mutationFn: () => rpc<number>(supabase, 'mark_notifications_read', { p_all: true }),
    onSuccess: () => toast({ title: 'Đã đánh dấu tất cả đã đọc.' }),
    onError: (e) => toast({ tone: 'danger', title: errorOf(e).message }),
    onSettled: refresh,
  });

  const rows = query.data?.rows ?? [];
  const total = query.data?.total ?? 0;
  return (
    <PageFrame>
      <header data-page-header className="flex min-h-14 flex-wrap items-center gap-3">
        <h1 className="font-display text-h2">Thông báo</h1>
        <Button loading={readAll.isPending} onClick={() => readAll.mutate()}>
          Đánh dấu tất cả đã đọc
        </Button>
      </header>
      <div className="flex flex-wrap items-end gap-3">
        <div className="pb-1.5">
          <ChipGroup
            label="Lọc theo tình trạng đọc"
            value={filters.read}
            options={READ_OPTIONS}
            onChange={(read) => change({ read })}
          />
        </div>
        <div className="flex w-60 flex-col gap-1">
          <span className="text-caption font-semibold text-fg-label" aria-hidden="true">
            Loại
          </span>
          <Select
            label="Loại"
            value={filters.kind || ALL_KINDS}
            onChange={(kind) => change({ kind: kind === ALL_KINDS ? '' : kind })}
            placeholder="Tất cả loại"
            options={[{ value: ALL_KINDS, label: 'Tất cả loại' }, ...kinds]}
          />
        </div>
        <div className="w-56">
          <DateInput label="Từ ngày" value={filters.from} onChange={(from) => change({ from })} />
        </div>
        <div className="w-56">
          <DateInput label="Đến ngày" value={filters.to} onChange={(to) => change({ to })} />
        </div>
      </div>
      {badRange && <Alert tone="warning">{badRange}</Alert>}
      {query.isError ? (
        <QueryErrorView
          error={query.error}
          subject="thông báo"
          onRetry={() => void query.refetch()}
        />
      ) : (
        <>
          <Table<MyNotification>
            caption="Thông báo của tôi"
            rows={rows}
            // Code F 17:19: khoảng ngày sai thì không gọi máy chủ; không để bảng quay «đang tải» mãi.
            loading={!badRange && (query.isPending || query.isPlaceholderData)}
            rowKey={(n) => n.id}
            rowLabel={(n) => n.title}
            onRowClick={(n) => void openOne(n)}
            empty={
              <StateView
                kind="empty"
                headingLevel={2}
                title={isFiltered(filters) ? 'Không có thông báo khớp' : 'Chưa có thông báo nào'}
                actions={
                  isFiltered(filters) ? (
                    <Button onClick={() => change(EMPTY_FILTERS)}>Xoá bộ lọc</Button>
                  ) : undefined
                }
              >
                {isFiltered(filters)
                  ? 'Thử bỏ lọc Chưa đọc, chọn Tất cả loại hoặc nới khoảng ngày.'
                  : 'Thông báo mới hiện ở đây và ở chuông trên đầu trang.'}
              </StateView>
            }
            columns={[
              {
                key: 'time',
                header: 'Thời gian',
                cell: (n) => (
                  <span className="whitespace-nowrap">{formatDateTime(n.created_at)}</span>
                ),
              },
              {
                key: 'kind',
                header: 'Loại',
                cell: (n) => (
                  <span className="flex items-center gap-2">
                    <Icon
                      name={crmNoticeIcon(n.kind)}
                      size={16}
                      className="shrink-0 text-fg-label"
                    />
                    {n.kind_name}
                  </span>
                ),
              },
              {
                key: 'title',
                header: 'Nội dung',
                primary: true,
                cell: (n) => (
                  <span className={n.read_at ? undefined : 'font-semibold'}>{n.title}</span>
                ),
              },
              { key: 'actor', header: 'Người gửi', cell: (n) => n.actor_name ?? SYSTEM_SENDER },
              {
                key: 'state',
                header: 'Trạng thái',
                cell: (n) =>
                  n.read_at ? <Tag tone="neutral">Đã đọc</Tag> : <Tag tone="warning">Chưa đọc</Tag>,
              },
            ]}
          />
          {size !== null && total > 0 && (
            <Pagination page={page} pageSize={size} total={total} onPageChange={setPage} />
          )}
        </>
      )}
    </PageFrame>
  );
}
