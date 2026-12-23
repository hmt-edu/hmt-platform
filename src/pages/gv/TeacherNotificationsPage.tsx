// Trang «Thông báo» của giáo viên (canvas GV19, chân «Xem tất cả thông báo →» ở chuông): danh sách thông báo của chính mình, phân trang
// và tìm ở máy chủ (bảng app.notification, RLS notification_read_own chỉ cho đọc của mình), lọc Chưa đọc, bấm một dòng để đọc và mở bản ghi,
// «Đánh dấu tất cả đã đọc». Dựng bằng khuôn danh sách chung K03. Chỉ mở đích thuộc cổng /gv, đích khác thì chỉ đánh dấu đã đọc.
import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { isPlainObject, useListMemory, useRememberedListState } from '../../list/listMemory';
import { useNavigate } from 'react-router';
import { ListScreen } from '../../list/ListScreen';
import type { ColumnDef, ListConfig, ListState } from '../../list/types';
import {
  notificationPath,
  searchPattern,
  teacherNotificationPath,
  timeAgo,
  type NotificationRow,
} from '../../layout/notificationLogic';
import { errorOf, fetchRows, rpc, useDb, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { useToast } from '../../ui/toastContext';
import { singleChoice } from './listChoice';

const UNREAD = 'chua_doc';
const GV_PREFIX = '/gv/';

const EMPTY: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: 'created_at',
  datePreset: '',
};

const CONFIG: ListConfig<NotificationRow> = {
  screenCode: 'GV-219', // mã lưu bộ lọc: DB chỉ nhận «CHỮ-SỐ»
  title: 'Thông báo',
  searchPlaceholder: 'Tìm trong thông báo…',
  columns: [] as ColumnDef<NotificationRow>[],
  quickGroups: [
    { key: 'read', label: 'Tình trạng', options: [{ value: UNREAD, label: 'Chưa đọc' }] },
  ],
  filterFields: [],
  groupFields: [],
  dateFields: [],
  views: ['list'],
};

export function TeacherNotificationsPage() {
  const supabase = useDb();
  const client = useQueryClient();
  const navigate = useNavigate();
  const toast = useToast();
  const size = useIntSetting('list_page_size_default');
  const [state, setState] = useRememberedListState(EMPTY);
  const [page, setPage] = useListMemory('paging', { key: '', n: 0 }, isPlainObject);
  const search = useDebounced(state.search);
  const unreadOnly = (state.quick.read ?? []).includes(UNREAD);
  const key = JSON.stringify([search, unreadOnly]);
  const pageNo = page.key === key ? page.n : 0;
  const offset = pageNo * (size ?? 0);
  const now = new Date();

  const query = useQuery({
    queryKey: ['gv-notifications', search, unreadOnly, offset, size],
    enabled: size !== null,
    retry: false,
    placeholderData: keepPreviousData,
    queryFn: async () => {
      let q = supabase
        .schema('app')
        .from('notification')
        .select('id, kind, title, entity_type, entity_id, actor_id, read_at, created_at', {
          count: 'exact',
        })
        .order('created_at', { ascending: false })
        .range(offset, offset + (size ?? 1) - 1);
      const pattern = searchPattern(search);
      if (pattern) q = q.ilike('title', pattern);
      if (unreadOnly) q = q.is('read_at', null);
      return fetchRows<NotificationRow>(q);
    },
  });

  const refresh = () => {
    void client.invalidateQueries({ queryKey: ['notification-unread'] });
    void client.invalidateQueries({ queryKey: ['notification-list'] });
    void client.invalidateQueries({ queryKey: ['gv-notifications'] });
  };

  async function openOne(n: NotificationRow) {
    try {
      if (!n.read_at) await rpc<number>(supabase, 'mark_notifications_read', { p_id: n.id });
    } finally {
      refresh();
    }
    const path = teacherNotificationPath(n) ?? notificationPath(n);
    if (path?.startsWith(GV_PREFIX)) void navigate(path);
    else toast({ tone: 'warning', title: 'Thông báo này không có màn riêng trong cổng Giáo viên' });
  }

  const readAll = useMutation({
    mutationFn: () => rpc<number>(supabase, 'mark_notifications_read', { p_all: true }),
    onSettled: refresh,
  });

  const columns: ColumnDef<NotificationRow>[] = [
    {
      key: 'title',
      label: 'Thông báo',
      primary: true,
      locked: true,
      render: (n) => (
        <span className={n.read_at ? undefined : 'font-semibold'}>
          {n.title}
          {!n.read_at && <span className="sr-only"> (chưa đọc)</span>}
        </span>
      ),
    },
    { key: 'time', label: 'Thời gian', render: (n) => timeAgo(n.created_at, now) },
    {
      key: 'state',
      label: 'Tình trạng',
      render: (n) =>
        n.read_at ? <Tag tone="neutral">Đã đọc</Tag> : <Tag tone="info">Chưa đọc</Tag>,
    },
  ];

  const rows = query.data?.rows ?? [];
  const total = query.data?.total ?? 0;
  const loading = query.isPending || query.isPlaceholderData;
  return (
    <div className="flex flex-col gap-3">
      <header className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1 className="font-display text-h2">Thông báo</h1>
          <p className="text-fg-muted">Thông báo gửi riêng cho thầy cô</p>
        </div>
        <Button loading={readAll.isPending} onClick={() => readAll.mutate()}>
          Đánh dấu tất cả đã đọc
        </Button>
      </header>
      <ListScreen<NotificationRow>
        hideTitle
        config={{ ...CONFIG, columns }}
        state={state}
        onStateChange={(next) => setState(singleChoice(state, next))}
        view="list"
        onViewChange={() => undefined}
        hideColumns
        rows={rows}
        rowKey={(n) => n.id}
        rowLabel={(n) => n.title}
        loading={loading}
        error={query.isError ? errorOf(query.error).message : null}
        onRetry={() => void query.refetch()}
        onRefresh={() => query.refetch()}
        onRowClick={(n) => void openOne(n)}
        emptyMessage={{
          title: unreadOnly ? 'Không còn thông báo chưa đọc' : 'Chưa có thông báo',
          hint: 'Thông báo mới hiện ở đây và ở chuông trên đầu trang.',
        }}
        pager={{
          from: total === 0 ? 0 : offset + 1,
          to: offset + rows.length,
          total,
          ...(pageNo > 0 ? { onPrev: () => setPage({ key, n: pageNo - 1 }) } : {}),
          ...(offset + rows.length < total
            ? { onNext: () => setPage({ key, n: pageNo + 1 }) }
            : {}),
        }}
      />
    </div>
  );
}
