// Cấu hình màn TC-15 Đối soát thu tiền (khuôn K03/K09): cột theo canvas 9933 khung TC15. Lọc, tìm, sắp xếp, phân trang ở máy chủ.
import { formatDate, formatNumber } from '../../lib/format';
import type { ListConfig } from '../../list/types';
import { Tag } from '../../ui/Data';
import { NO_ACCOUNT, type ReconcileRow } from './reconcile';
import { FromLink } from '../../layout/FromLink';

export const RECONCILE_SCREEN_CODE = 'TC-15';

type Option = { value: string; label: string };

export function buildReconcileConfig(opts: {
  branches: Option[];
  methods: Option[];
  accounts: Option[];
  methodName: (code: string) => string;
  accountName: (code: string | null) => string;
}): ListConfig<ReconcileRow> {
  const columns: ListConfig<ReconcileRow>['columns'] = [
    {
      key: 'paid',
      label: 'Ngày',
      sortable: true,
      render: (r) => <span className="tabular whitespace-nowrap">{formatDate(r.paid_on)}</span>,
    },
    {
      key: 'code',
      label: 'Phiếu thu',
      locked: true,
      primary: true,
      render: (r) => (
        // Soi UX KT vòng hai: mã phiếu, mã giao dịch, ngày, hình thức không gãy dòng (mỗi dòng cao gấp ba).
        <FromLink
          to={`/crm/phieu-thu/${r.id}`}
          className="font-medium whitespace-nowrap text-link hover:underline"
        >
          {r.code}
        </FromLink>
      ),
    },
    // Soi UX Kế toán dòng 10 (staging 9d60a90d, 24/12): ở 1440 cột Sao kê ghim phải che cột Số tiền («1.00»), ở 1280 Số tiền khuất hẳn.
    // Số tiền là cột kế toán dò với sao kê, nên đứng ngay sau Phiếu thu; cột bị che khi chưa cuộn là Mã giao dịch.
    {
      key: 'amount',
      label: 'Số tiền (đ)',
      numeric: true,
      sortable: true,
      render: (r) => <span className="tabular">{formatNumber(r.amount)}</span>,
    },
    { key: 'branch', label: 'Cơ sở thu', render: (r) => r.collect_branch_code },
    { key: 'receiver', label: 'Người nhận tiền', render: (r) => r.receiver_name ?? '—' },
    { key: 'parent', label: 'Phụ huynh', render: (r) => r.parent_name ?? '—' },
    {
      key: 'method',
      label: 'Hình thức',
      render: (r) => (
        <span className="whitespace-nowrap">{opts.methodName(r.payment_method_code)}</span>
      ),
    },
    {
      key: 'account',
      label: 'Tài khoản nhận',
      // Soi UX KT vòng hai (Chat 13:33 23/12): tài khoản nhận tuỳ chọn (C91); chưa ai chọn thì ghi rõ, không để «—».
      render: (r) =>
        r.receiving_account_code ? (
          opts.accountName(r.receiving_account_code)
        ) : (
          <span className="text-fg-muted">Chưa chọn</span>
        ),
    },
    {
      key: 'txn',
      label: 'Mã giao dịch',
      render: (r) => <span className="whitespace-nowrap">{r.txn_ref ?? '—'}</span>,
    },
    {
      key: 'matched',
      label: 'Sao kê',
      // Soi UX Kế toán dòng 10 (staging 24/12): ở ~1296 px bảng cuộn ngang, cột này khuất hẳn; ghim phải để luôn thấy Đã khớp/Chưa khớp.
      pinnedEnd: true,
      // KT-05 (soi UX 22/12): dòng đã khớp ghi kèm ngày và người đánh dấu (mig 987), để không khớp hai lần.
      render: (r) => (
        <span className="inline-flex flex-wrap items-center gap-1">
          <Tag tone={r.matched ? 'success' : 'warning'}>{r.matched ? 'Đã khớp' : 'Chưa khớp'}</Tag>
          {r.matched && r.bank_matched_at ? (
            <span className="text-caption text-fg-muted tabular">
              {[formatDate(r.bank_matched_at), r.matched_by_name].filter(Boolean).join(' · ')}
            </span>
          ) : null}
        </span>
      ),
    },
  ];
  return {
    screenCode: RECONCILE_SCREEN_CODE,
    title: 'Đối soát thu tiền',
    searchPlaceholder: 'Tìm mã giao dịch hoặc mã phiếu thu…',
    columns,
    quickGroups: [
      {
        key: 'matched',
        label: 'Sao kê',
        options: [
          { value: 'KHOP', label: 'Đã khớp' },
          { value: 'CHUA', label: 'Chưa khớp' },
        ],
      },
      { key: 'method', label: 'Hình thức', options: opts.methods },
      {
        key: 'account',
        label: 'Tài khoản nhận',
        options: [...opts.accounts, { value: NO_ACCOUNT, label: 'Chưa ghi tài khoản' }],
      },
    ],
    filterFields: [
      { key: 'branch', label: 'Cơ sở', type: 'select', ops: ['eq'], options: opts.branches },
    ],
    groupFields: [],
    dateFields: [{ key: 'paid', label: 'Thời gian' }],
    views: ['list'],
    // KT-05 (soi UX 22/12): canvas TC15 vẽ đủ 10 cột; giới hạn chung 8 cột làm ẩn mất «Số tiền» và «Sao kê», hai cột kế toán cần nhất.
    defaultMaxColumns: columns.length,
  };
}
