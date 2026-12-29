// GD-07 Sắp hết giờ (danh sách dự báo chỉ đọc) theo khuôn K03 (canvas 9933 GD07): thanh công cụ Filters, lọc nhanh Tình trạng, tìm, làm mới, cột chọn được,
// phân trang «1–n / tổng». ĐỀ XUẤT docs/spec/de-xuat-luat-a.md: mỗi dòng một (học sinh, lớp); giờ còn, hết giờ dự kiến, hạn gói (dự báo, R-GD-07: không chặn gì),
// tình trạng gợi ý. Không sinh phiếu tái tục (R-V2-25), không có nút tạo tay (R-TIEN-02). Phân hệ SAP_HET_GIO tắt mặc định (cờ theo cơ sở).
// Máy chủ quyết quyền, cờ và tính toán (app.list_expiring_enrollments); phân trang ở máy chủ. Cột «Phiếu tái tục» (canvas GD07, F51) lấy mã phiếu đang mở do máy chủ trả (migration 561).
import { InfoTip } from '../../record/Detail';
import { useMemo, useState } from 'react';
import { isPlainObject, useListMemory, useRememberedListState } from '../../list/listMemory';
import { ListScreen } from '../../list/ListScreen';
import type { ListConfig, ListState } from '../../list/types';
import { errorOf, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { Tag, type SortState } from '../../ui/Data';
import { StateView } from '../../ui/Feedback';
import {
  dateText,
  projectedEndText,
  hoursText,
  statusName,
  statusTone,
  type ExpiringRow,
  type ExpiringStatus,
  expiringIntro,
  noUpsaleText,
  EXPIRING_GROUP_FIELD_OF,
  expiringBranchCondition,
  expiringConditionFilters,
  expiringGroupFilter,
  expiringSortParam,
  isExpiringSortKey,
} from './expiringLogic';
import { useExpiringGroupCounts, useExpiringPage } from './useExpiringData';
import { buildLeadGroupTree } from '../lead/leadGroups';
import { useLeafRows } from '../lead/useLeadData';
import { useToast } from '../../ui/toastContext';
import { formatDate } from '../../lib/format';
import { vnToday } from '../../list/calendarLogic';
import { FromLink } from '../../layout/FromLink';
import { ViewBranchChip } from '../../layout/ViewBranchChip';
import { useAccess } from '../../nav/AccessContext';
import { withViewBranch } from '../../nav/viewBranch';
import { useClassCatalogs, useClassFormOptions } from '../lop/useClassData';

const STATUS_OPTIONS: { value: ExpiringStatus; label: string }[] = [
  { value: 'SAP_HET_GIO', label: statusName('SAP_HET_GIO') },
  { value: 'HET_GIO', label: statusName('HET_GIO') },
  { value: 'SAP_HET_HAN_GOI', label: statusName('SAP_HET_HAN_GOI') },
  { value: 'QUA_HAN_CON_GIO', label: statusName('QUA_HAN_CON_GIO') },
];

const EMPTY_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

/**
 * Trạng thái khi mở màn (Soi UX Đào tạo dòng 162, Chat 23:23 23/12): mở sẵn chip Tình trạng «Hết giờ», «Sắp hết giờ» để không
 * hiện cả em còn nhiều giờ; bỏ được bằng dấu × hay «Xoá tất cả» (như chip «Tôi phụ trách» ở Cơ hội).
 */
const INITIAL_EXPIRING_STATE: ListState = {
  ...EMPTY_STATE,
  quick: { status: ['HET_GIO', 'SAP_HET_GIO'] },
};

const CONFIG: ListConfig<ExpiringRow> = {
  screenCode: 'GD-07',
  title: 'Sắp hết giờ',
  searchPlaceholder: 'Tìm tên học sinh hoặc mã lớp',
  columns: [
    {
      key: 'student',
      label: 'Học sinh',
      locked: true,
      primary: true,
      // Soi UX GD-07 (dòng 73): tên học sinh mở hồ sơ học sinh.
      render: (r) => (
        <FromLink
          className="font-medium text-link hover:underline"
          to={`/crm/hoc-sinh/${r.student_id}`}
        >
          {r.student_name}
        </FromLink>
      ),
    },
    {
      key: 'class',
      label: 'Lớp',
      render: (r) => (
        <FromLink className="text-link hover:underline" to={`/crm/lop/${r.class_id}`}>
          {r.class_code}
        </FromLink>
      ),
    },
    {
      key: 'enrollments',
      label: 'Ghi danh',
      // Soi UX Đào tạo dòng 73 (mig 1068): mỗi mã ghi danh là liên kết mở trang ghi danh.
      render: (r) =>
        r.enrollments && r.enrollments.length > 0 ? (
          <span className="flex flex-wrap gap-x-2">
            {r.enrollments.map((e) => (
              <FromLink
                key={e.id}
                className="text-link hover:underline"
                to={`/crm/ghi-danh/${e.id}`}
              >
                {e.code}
              </FromLink>
            ))}
          </span>
        ) : (
          r.enrollment_codes.join(', ')
        ),
    },
    {
      key: 'hours',
      label: 'Giờ còn',
      numeric: true,
      sortable: true,
      render: (r) => hoursText(r.hours_left),
    },
    {
      key: 'end',
      label: 'Hết giờ dự kiến',
      // Soi UX Đào tạo dòng 72 (mig 1068): sắp ở máy chủ theo đúng ngày đang hiện; dòng chưa có lịch xếp cuối.
      sortable: true,
      render: (r) => (
        <span className="tabular">{projectedEndText(r.projected_end, r.hours_left)}</span>
      ),
    },
    {
      key: 'validity',
      label: 'Hạn gói (dự báo)',
      sortable: true,
      render: (r) => <span className="tabular">{dateText(r.validity_date)}</span>,
    },
    {
      key: 'status',
      label: 'Tình trạng',
      render: (r) => <Tag tone={statusTone(r.status_code)}>{statusName(r.status_code)}</Tag>,
    },
    {
      key: 'upsale',
      label: 'Phiếu tái tục',
      render: (r) =>
        r.upsale_id && r.upsale_code ? (
          <FromLink className="text-link hover:underline" to={`/crm/tai-tuc/${r.upsale_id}`}>
            {r.upsale_code}
          </FromLink>
        ) : (
          <span className="text-fg-muted">
            {noUpsaleText(r.status_code, r.upsale_auto !== false)}
          </span>
        ),
    },
  ],
  quickGroups: [{ key: 'status', label: 'Tình trạng', options: STATUS_OPTIONS }],
  filterFields: [],
  // Canvas GD07: nhóm Tình trạng (máy chủ đếm, migration 614); Cơ sở, Lớp (mig 1027, Soi UX Đào tạo dòng 68).
  groupFields: [
    { key: 'status', label: 'Tình trạng', value: (r) => r.status_code },
    // Dòng không mang cơ sở; nhóm, số đếm, nhãn đều do máy chủ trả (expiring_group_counts), giá trị này không dùng để xếp.
    { key: 'branch', label: 'Cơ sở', value: () => '' },
    { key: 'class', label: 'Lớp', value: (r) => r.class_id },
  ],
  dateFields: [],
  views: ['list'],
};

export function ExpiringListPage() {
  const access = useAccess();
  const { branchFilter } = access;
  const pageSize = useIntSetting('list_page_size_default');
  // Mig 1086 (Q-183): ngưỡng giờ theo loại lớp và khối.
  const privateHours = useIntSetting('renew_hours_private');
  const groupHours = useIntSetting('renew_hours_group_low');
  const groupHighHours = useIntSetting('renew_hours_group_high');
  const hoursThreshold =
    privateHours === null || groupHours === null || groupHighHours === null
      ? null
      : { privateClass: privateHours, group: groupHours, groupHigh: groupHighHours };
  const daysThreshold = useIntSetting('upsale_days_left_threshold');
  const [state, setState] = useRememberedListState(INITIAL_EXPIRING_STATE);
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  const search = useDebounced(state.search).trim();
  const status = state.quick.status ?? [];
  const statusKey = status.join(',');
  // Mig 980 (Soi UX GD-07 dòng 72): sắp theo Giờ còn ở máy chủ, mặc định tăng dần.
  const [sort, setSort] = useState<SortState>({ key: 'hours', direction: 'asc' });
  const sortParam = expiringSortParam(sort);
  // Lọc nâng cao Cơ sở (mig 940 đã nhận branch_id); ô «Cơ sở đang xem» ở thanh trên vẫn thắng (withViewBranch).
  const branchCond = expiringBranchCondition(state.conditions);
  // Mig 1059 (Soi UX dòng 67): thêm lọc nâng cao Môn, CSKH phụ trách lớp.
  const condFilters = expiringConditionFilters(state.conditions);
  const condKey = JSON.stringify(condFilters);
  const pagingKey = `${search}|${statusKey}|${branchFilter ?? ''}|${condKey}|${sortParam}`;
  const page = paging.key === pagingKey ? paging.page : 0;
  const setPage = (next: number) => setPaging({ key: pagingKey, page: next });
  // Group By ở máy chủ: số đếm từ expiring_group_counts, dòng tải khi mở nhóm lá (list_expiring_enrollments).
  const toast = useToast();
  const groupFields = state.group.flatMap((k) =>
    EXPIRING_GROUP_FIELD_OF[k] ? [EXPIRING_GROUP_FIELD_OF[k]] : [],
  );
  const grouped = groupFields.length > 0;
  const [tick, setTick] = useState(0);
  // UX-K02 (mig 940): ô «Cơ sở đang xem» ở thanh trên là phạm vi của danh sách (như Lead, Lớp, Ghi danh).
  const filters = useMemo(
    () =>
      withViewBranch(
        {
          status: status.length > 0 ? status : null,
          search,
          sort: sortParam,
          ...condFilters,
        },
        branchFilter,
      ),
    // statusKey đổi khi bộ lọc nhanh đổi.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [statusKey, search, branchFilter, condKey, sortParam],
  );
  const list = useExpiringPage(filters, page * (pageSize ?? 0), pageSize, !grouped);
  const counts = useExpiringGroupCounts(filters, groupFields);
  const leaves = useLeafRows<ExpiringRow>(
    filters,
    null,
    pageSize,
    `${pagingKey}|${tick}`,
    (message) => toast({ tone: 'danger', title: message }),
    'list_expiring_enrollments',
  );
  const grouping = useMemo(
    () =>
      grouped && counts.data
        ? buildLeadGroupTree<ExpiringRow>(
            counts.data,
            groupFields,
            leaves.leaves,
            (key, spec) => leaves.more(key, spec.filters),
            expiringGroupFilter,
          )
        : null,
    // groupFields suy ra từ state.group; leaves.more đổi theo bộ lọc.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [grouped, counts.data, state.group, leaves.leaves, leaves.more],
  );
  const query = grouped ? counts : list;
  const rows = list.data?.rows ?? [];
  const total = grouped ? (counts.data?.total ?? 0) : (list.data?.total ?? 0);
  // Lọc nâng cao: Cơ sở chỉ khi người xem thấy nhiều cơ sở (như Ghi danh); Môn luôn có;
  // CSKH phụ trách khi đã biết cơ sở (ô cơ sở đang xem hoặc điều kiện Cơ sở), như Giáo viên ở LOP-01.
  const catalogs = useClassCatalogs();
  const formOptions = useClassFormOptions(branchFilter ?? branchCond ?? '');
  const cskhOptions = (formOptions.data?.cskh ?? []).map((u) => ({ value: u.id, label: u.name }));
  const config = useMemo<ListConfig<ExpiringRow>>(
    () => ({
      ...CONFIG,
      filterFields: [
        ...(access.seesAllBranches
          ? [
              {
                key: 'branch',
                label: 'Cơ sở',
                type: 'select' as const,
                ops: ['eq' as const],
                options: access.teachingBranches.map((b) => ({
                  value: b.id,
                  label: `${b.code} ${b.name}`,
                })),
              },
            ]
          : []),
        {
          key: 'subject',
          label: 'Môn',
          type: 'select' as const,
          ops: ['eq' as const],
          options: catalogs.options('SUBJECT'),
        },
        ...(cskhOptions.length > 0
          ? [
              {
                key: 'cskh',
                label: 'CSKH phụ trách',
                type: 'select' as const,
                ops: ['eq' as const],
                options: cskhOptions,
              },
            ]
          : []),
      ],
    }),
    // cskhOptions dựng lại mỗi lần vẽ; theo dữ liệu gốc formOptions.data.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [access.seesAllBranches, access.teachingBranches, catalogs, formOptions.data],
  );

  // Phân hệ chưa bật ở cơ sở này: câu riêng, không phải lỗi chung.
  if (query.isError && errorOf(query.error).code === 'HMT_TINH_NANG_TAT') {
    return (
      <StateView kind="forbidden" title="Phân hệ chưa bật" headingLevel={2}>
        {errorOf(query.error).message}
      </StateView>
    );
  }

  return (
    <ListScreen
      config={config}
      state={state}
      onStateChange={setState}
      view="list"
      onViewChange={() => undefined}
      rows={rows}
      rowKey={(r) => `${r.student_id}:${r.class_id}`}
      rowLabel={(r) => `${r.student_name} · ${r.class_code}`}
      loading={query.isPending || query.isPlaceholderData}
      error={query.isError ? errorOf(query.error).message : null}
      onRetry={() => void query.refetch()}
      actions={[]}
      onRefresh={() => {
        setTick((t) => t + 1);
        void query.refetch();
      }}
      groupTree={grouping?.tree}
      onGroupToggle={(key, open) => {
        const spec = grouping?.specs.get(key);
        if (spec) leaves.toggle(key, spec.filters, open);
      }}
      pager={
        grouped
          ? undefined
          : {
              from: total === 0 ? 0 : page * (pageSize ?? 0) + 1,
              to: page * (pageSize ?? 0) + rows.length,
              total,
              ...(page > 0 ? { onPrev: () => setPage(page - 1) } : {}),
              ...(page * (pageSize ?? 0) + rows.length < total
                ? { onNext: () => setPage(page + 1) }
                : {}),
            }
      }
      belowToolbar={
        <>
          <ViewBranchChip branchId={branchFilter} />
          {/* Soi UX Đào tạo dòng 75: câu giải thích dài không chèn trên bảng; thu vào (i) «Cách tính», bấm hoặc rê chuột để đọc. */}
          <p className="px-4 pt-2 text-caption text-fg-muted">
            <InfoTip
              label="Cách tính"
              text={expiringIntro(hoursThreshold, daysThreshold, formatDate(vnToday()))}
            />
          </p>
        </>
      }
      sort={sort}
      onSortChange={(next) => setSort(next && isExpiringSortKey(next.key) ? next : null)}
      emptyMessage={{
        title: 'Chưa có học sinh sắp hết giờ',
        hint: 'Dự báo theo từng ghi danh (từng lớp). Hạn gói chỉ để dự báo: quá hạn gói mà còn giờ vẫn học.',
      }}
    />
  );
}
