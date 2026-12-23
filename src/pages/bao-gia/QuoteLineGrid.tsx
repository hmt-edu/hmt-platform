// Lưới sửa dòng báo giá Nháp (khuôn K06c, dùng đầu tiên cho BH-02). Mỗi dòng hai tầng: tầng 1 Học sinh, Gói, Hình thức, Số lượng (kèm đơn
// vị; cột Giờ tặng đã bỏ 01/12, giờ tặng của chính sách tặng giờ nhập trong chip); tầng 2 chính sách chiết khấu bên trái, Đơn giá, Giảm, Thành tiền bên phải trên nền xám (chỉ đọc, do hệ thống trả).
// Giao diện KHÔNG tính tiền, giờ hay chiết khấu: số trên màn là số máy chủ đã trả.
import { useEffect, useRef, useState } from 'react';
import { Link } from 'react-router';
import { formatMoney, formatNumber } from '../../lib/format';
import { Button, IconButton } from '../../ui/Button';
import { Alert } from '../../ui/Feedback';
import { Select } from '../../ui/Overlays';
import { INPUT_CLASS } from '../../ui/Field';
import { cn } from '../../ui/cn';
import { LineTable, type LineColumn } from '../../ui/LineTable';
import { useLeadCatalogs } from '../lead/useCatalogs';
import {
  blankRow,
  giftRow,
  addFamilyRows,
  insertPackageRow,
  modesOfPrices,
  type EditRow,
  type RowIssue,
} from './quoteEdit';
import { ProductSearch } from './ProductSearch';
import { QuoteGiftDialog } from './QuoteGiftDialog';
import { giftProductRow } from './giftLineLogic';
import { pickDateLabel } from '../don-hang/createLineClass';
import { studentLabel } from '../../features/prospect/prospectLogic';
import { QuotePolicyDialog } from './QuotePolicyDialog';
import { percentText, quoteCapText, type RowCalc } from './quotePreview';
import { UNIT_LABEL, percentChipText } from './quoteRecord';
import type { DiscountPolicy, GiftPolicy, OppStudent, SellablePackage } from './useQuoteData';

/** Học sinh chưa có tên thì gọi theo thứ tự trong cơ hội để phân biệt được. */
function studentOption(s: OppStudent) {
  const full_name = s.full_name ?? `Học sinh thứ ${String(s.position)}`;
  return { value: s.id, ...studentLabel({ full_name, birth_year: s.birth_year }) };
}

/** Số hiện ở ô Đơn giá, Giảm, Thành tiền: số máy chủ vừa trả; chưa có lần tính nào thì số đã lưu của dòng chưa đổi; còn lại "—". */
function priceText(
  calc: RowCalc | undefined,
  row: EditRow,
  key: 'unitPrice' | 'discountAmount' | 'lineTotal',
  money = false,
): string {
  const text = (n: number) => (money ? formatMoney(n) : formatNumber(n));
  if (calc?.status === 'ok') return text(calc[key]);
  if (calc === undefined && row.calc) return text(row.calc[key]);
  return '—';
}

export function QuoteLineGrid({
  rows,
  onChange,
  students,
  opportunityId,
  opportunityHref,
  issues,
  limitIssues,
  disabled,
  studentsLoading = false,
  policies,
  giftPolicies,
  calcs,
  cap,
  layout,
  allowGift = true,
  onPickClass,
}: {
  rows: EditRow[];
  onChange: (rows: EditRow[]) => void;
  students: OppStudent[];
  opportunityId: string;
  /** null: báo giá từ phiếu tái tục, không thêm học sinh. */
  opportunityHref: string | null;
  issues: RowIssue[];
  /** Vượt hạn mức Ưu đãi linh hoạt: chữ đỏ dưới chip của dòng, nút Lưu mờ (Q-151). */
  limitIssues: RowIssue[];
  /** Đang Lưu: khoá cả lưới. */
  disabled: boolean;
  /** Đang tải danh sách em: khoá các ô và nút cần em, NHƯNG «Thêm dòng» vẫn bấm được (dòng trống, ô học sinh tự điền khi tải xong). */
  studentsLoading?: boolean;
  policies: DiscountPolicy[];
  giftPolicies: GiftPolicy[];
  calcs: Record<string, RowCalc>;
  /** Trần chiết khấu (R-TIEN-29), đọc từ tham số cài đặt. */
  cap: number | null;
  /** Q-74: 'tao' = Tạo báo giá 11 cột (BH02_tao); 'sua' = Sửa báo giá 13 cột (BH02_sua). */
  layout: 'tao' | 'sua';
  /** false: không có «Thêm quà tặng» (Sửa đơn hàng chỉ thêm dòng gói, edit_order không thêm quà). */
  allowGift?: boolean;
  /** Tạo đơn: có thì thêm hai cột «Lớp» và «Ngày vào lớp» (chọn lớp ngay lúc tạo); bấm nút mở hộp chọn lớp và ngày của dòng. */
  onPickClass?: ((row: EditRow, index: number) => void) | undefined;
}) {
  const catalogs = useLeadCatalogs();
  const [policyFor, setPolicyFor] = useState<string | null>(null);
  const [giftOpen, setGiftOpen] = useState(false);
  const giftById = new Map(giftPolicies.map((g) => [g.id, g]));
  // R-TIEN-35: dòng mới mặc định em đầu của cơ hội (đổi được); cơ hội chưa có em thì để trống.
  const firstStudentId = students[0]?.id ?? '';
  const locked = disabled || studentsLoading;
  // Chỉ các dòng do «Thêm dòng» thêm lúc em chưa tải xong (ô học sinh trống) được điền em đầu khi tải xong (R-TIEN-35). Dòng có sẵn từ bản ghi
  // (kể cả dòng báo giá chưa gắn em) KHÔNG bị đụng; dòng đã chọn em cũng không bị đè.
  const addedWhileLoading = useRef<Set<string>>(new Set());
  useEffect(() => {
    if (firstStudentId === '' || addedWhileLoading.current.size === 0) return;
    const keys = addedWhileLoading.current;
    addedWhileLoading.current = new Set();
    if (rows.some((r) => keys.has(r.key) && r.studentId === '')) {
      onChange(
        rows.map((r) =>
          keys.has(r.key) && r.studentId === '' ? { ...r, studentId: firstStudentId } : r,
        ),
      );
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps -- chỉ chạy khi em đầu có mặt
  }, [firstStudentId]);
  const policyById = new Map(policies.map((p) => [p.id, p]));
  const modeName = (code: string) => catalogs.name('STUDY_MODE', code) ?? code;
  const update = (key: string, patch: Partial<EditRow>) =>
    onChange(rows.map((r) => (r.key === key ? { ...r, ...patch } : r)));
  const issueOf = (key: string) => issues.find((i) => i.rowKey === key);
  // Chính sách hiện cho dòng: đúng loại gói đang chọn (rỗng là mọi loại); chưa chọn gói thì hiện hết, máy chủ kiểm lúc tính.
  const policiesFor = (row: EditRow | undefined) =>
    policies.filter(
      (p) =>
        row === undefined ||
        row.packageType === '' ||
        p.package_type_codes.length === 0 ||
        p.package_type_codes.includes(row.packageType),
    );

  function pickPackage(row: EditRow, pkg: SellablePackage) {
    const modes = modesOfPrices(pkg.prices);
    // Gói bán một hình thức thì khoá hình thức đó; nhiều hình thức thì giữ hình thức đang chọn nếu còn bán, không thì lấy hình thức đầu.
    const mode = modes.includes(row.mode) ? row.mode : (modes[0] ?? '');
    update(row.key, {
      packageId: pkg.id,
      packageCode: pkg.code,
      packageName: pkg.name,
      packageType: pkg.package_type_code,
      unitCode: pkg.unit_code,
      modes,
      mode,
      classPick: null,
      calc: null,
    });
  }

  /** Tổng % chiết khấu máy chủ vừa trả (gồm giờ tặng quy ra %); chưa có hoặc 0 thì null. */
  const totalPercentText = (row: EditRow): string | null => {
    // Vượt hạn mức Ưu đãi linh hoạt: chưa có số hợp lệ, hiện "—" như khung BH02_chip_vuot_han_muc.
    if (limitIssues.some((i) => i.rowKey === row.key)) return null;
    const c = calcs[row.key];
    return c?.status === 'ok' && c.totalPercent > 0 ? `${percentText(c.totalPercent)}%` : null;
  };
  /** Chip chính sách chiết khấu (hoặc chính sách quà) của dòng và nút "Chính sách"; nhiều chip thì tự xuống dòng trong ô (anh 22:42 01/12). */
  const discountChips = (row: EditRow, index: number) => (
    <>
      {row.kind === 'GIFT' && (
        <span className="rounded-tag bg-surface-subtle px-2 py-0.5 text-caption whitespace-nowrap">
          {row.giftPolicyName}
          {giftById.get(row.giftPolicyId) &&
            ` · tối đa ${percentText(giftById.get(row.giftPolicyId)?.max_quantity ?? 0)} ${row.unitCode === '' ? '' : UNIT_LABEL[row.unitCode]}`}
          {giftById.get(row.giftPolicyId)?.requires_approval && ' · cần duyệt'}
        </span>
      )}
      {row.discounts.map((d) => {
        const policy = policyById.get(d.policyId);
        return (
          <span
            key={d.policyId}
            // Soi UX Bán hàng BH-L3 (dòng 6): chip dài («Ưu đãi lộ trình 10% · tối đa 10%») bị cắt trong ô rộng cố định; nay
            // chữ trong chip gập dòng, không cắt.
            className="flex max-w-full flex-wrap items-center gap-1.5 rounded-tag bg-surface-subtle px-2 py-0.5 text-caption"
            title={policy?.fixed_value ? `${d.name}: áp đúng mức, không sửa mức` : undefined}
          >
            {/* Soi UX 23/12 (dòng 6): chính sách áp đúng mức chỉ ghi «Anh chị em cùng học 5%», không lặp «· 5% (áp đúng mức)»
                làm chip gãy hai dòng; «áp đúng mức» để ở chữ rê chuột. */}
            {policy?.kind === 'PERCENT' && policy.fixed_value
              ? percentChipText(d.name, policy.max_value)
              : d.name}
            {policy?.kind === 'PERCENT' && !policy.fixed_value && (
              <>
                {policy.is_flexible !== true && <span aria-hidden="true">·</span>}
                <input
                  type="text"
                  inputMode="decimal"
                  aria-label={`Mức ${d.name} dòng ${String(index + 1)} (%)`}
                  value={d.value}
                  disabled={locked}
                  onChange={(e) =>
                    update(row.key, {
                      discounts: row.discounts.map((x) =>
                        x.policyId === d.policyId ? { ...x, value: e.target.value } : x,
                      ),
                    })
                  }
                  className="h-7 w-14 rounded-control border border-border-strong bg-surface px-1.5 text-right tabular"
                />
                {/* Ưu đãi linh hoạt: chip chỉ ghi "tên + số %" (Design); hạn mức hiện ở câu lỗi khi vượt. */}
                <span>
                  {policy.is_flexible === true
                    ? '%'
                    : `% · tối đa ${percentText(policy.max_value)}%`}
                </span>
              </>
            )}
            {/* Chính sách tặng giờ (dòng cũ, chính sách TANG_GIO): ô nhập giờ ngay trong chip, thay cột «Giờ tặng» đã bỏ (anh 22:42 01/12). */}
            {policy?.kind === 'GIFT_HOURS' && !policy.fixed_value && (
              <>
                <span aria-hidden="true">·</span>
                <input
                  type="text"
                  inputMode="decimal"
                  aria-label={`Giờ tặng dòng ${String(index + 1)}`}
                  value={d.value}
                  disabled={locked}
                  onChange={(e) =>
                    update(row.key, {
                      discounts: row.discounts.map((x) =>
                        x.policyId === d.policyId ? { ...x, value: e.target.value } : x,
                      ),
                    })
                  }
                  className="h-7 w-14 rounded-control border border-border-strong bg-surface px-1.5 text-right tabular"
                />
                <span>{`giờ · tối đa ${percentText(policy.max_value)} giờ`}</span>
              </>
            )}
            {policy?.kind === 'GIFT_HOURS' && policy.fixed_value && (
              <span>{`· tặng ${percentText(policy.max_value)} giờ`}</span>
            )}
            {policy?.requires_approval && <span>· cần duyệt</span>}
            <button
              type="button"
              aria-label={`Bỏ ${d.name} khỏi dòng ${String(index + 1)}`}
              disabled={locked}
              onClick={() =>
                update(row.key, {
                  discounts: row.discounts.filter((x) => x.policyId !== d.policyId),
                })
              }
              className="focus-ring rounded-tag px-1 text-fg-muted hover:bg-hover disabled:opacity-60"
            >
              ✕
            </button>
          </span>
        );
      })}
      {row.kind !== 'GIFT' && (
        <Button
          size="sm"
          icon="plus"
          disabled={locked}
          aria-label={layout === 'tao' ? `Thêm ưu đãi dòng ${String(index + 1)}` : undefined}
          onClick={() => setPolicyFor(row.key)}
        >
          {layout === 'tao' ? 'Thêm' : 'Chính sách'}
        </Button>
      )}
    </>
  );
  /**
   * Ô Ưu đãi: ô rộng cố định, chip tự xuống dòng trong ô, không kéo dài bảng sang ngang, không thêm dòng đơn (anh 22:42 01/12).
   * Vượt hạn mức Ưu đãi linh hoạt thì câu đỏ ngay dưới chip (khung BH02_chip_vuot_han_muc).
   */
  const discountCell = (row: EditRow, index: number) => {
    const limit = limitIssues.find((i) => i.rowKey === row.key);
    return (
      // BH-L3 (dòng 6): chip đã gập dòng được nên ô hẹp lại (280 → 240px) để bảng gói gần vừa khung hơn.
      <span className="flex w-[240px] flex-col gap-1 whitespace-normal">
        <span className="flex flex-wrap items-center gap-1.5">{discountChips(row, index)}</span>
        {limit && (
          <span role="alert" className="text-caption text-on-danger-subtle">
            {limit.message}
          </span>
        )}
      </span>
    );
  };
  const cap_ = cap;
  const columns: LineColumn<EditRow>[] = [
    {
      key: 'no',
      header: '#',
      align: 'center',
      width: 'w-8',
      cell: (_row, index) => <span className="text-fg-muted">{index + 1}</span>,
    },
    {
      key: 'student',
      header: 'Học sinh',
      width: 'w-[150px]',
      cell: (row, index) => (
        <div className="w-full">
          <Select
            label={`Học sinh dòng ${String(index + 1)}`}
            value={row.studentId}
            onChange={(v) => update(row.key, { studentId: v })}
            placeholder="Chọn học sinh…"
            options={students.map(studentOption)}
            disabled={locked}
            requiredEmpty={row.studentId === ''}
            className="w-full"
          />
        </div>
      ),
    },
    {
      key: 'package',
      header: 'Gói',
      width: 'w-[190px]',
      cell: (row, index) =>
        row.kind === 'GIFT' ? (
          // Dòng đơn chỉ hiện TÊN, không có chữ «Quà tặng» thừa (anh 22:42 01/12): chip chính sách quà ở ô Ưu đãi đã nói rõ; mã ở chú thích.
          <span className="block w-full min-w-0 truncate font-medium" title={row.packageCode}>
            {row.packageName}
          </span>
        ) : (
          <ProductSearch
            opportunityId={opportunityId}
            onPick={(pkg) => pickPackage(row, pkg)}
            trigger={
              <button
                type="button"
                disabled={locked}
                aria-label={`${row.packageId === '' ? 'Chọn sản phẩm' : row.packageName} (Gói dòng ${String(index + 1)})`}
                title={row.packageId === '' ? undefined : `${row.packageName} (${row.packageCode})`}
                className="focus-ring flex h-control w-full items-center rounded-control border border-border-strong bg-surface px-2.5 text-left hover:bg-hover disabled:opacity-60"
              >
                {/* Chỉ hiện TÊN sản phẩm (anh 22:42 01/12); tên dài thì cắt bớt, đủ tên và mã ở chú thích khi rê chuột. */}
                {row.packageId === '' ? (
                  <span className="text-fg-muted">Chọn sản phẩm</span>
                ) : (
                  <span className="min-w-0 truncate font-medium">{row.packageName}</span>
                )}
              </button>
            }
          />
        ),
    },
    {
      key: 'mode',
      header: 'Hình thức',
      width: 'w-24',
      cell: (row, index) =>
        row.kind === 'GIFT' ? (
          <span>—</span>
        ) : (
          <span className="flex items-center gap-2">
            <div className="w-full">
              <Select
                label={`Hình thức dòng ${String(index + 1)}`}
                value={row.mode}
                onChange={(v) => update(row.key, { mode: v, classPick: null, calc: null })}
                placeholder="—"
                options={(row.modes.length > 0 ? row.modes : ['OFF', 'ONL']).map((m) => ({
                  value: m,
                  label: modeName(m),
                }))}
                disabled={locked || row.packageId === '' || row.modes.length === 1}
                className="w-full"
              />
            </div>
            {row.modes.length === 1 && (
              <span className="text-caption text-fg-muted">{`chỉ ${modeName(row.modes[0] ?? '')}`}</span>
            )}
          </span>
        ),
    },
    {
      key: 'quantity',
      header: 'Số lượng',
      align: 'right',
      width: 'w-[84px]',
      cell: (row, index) => (
        <input
          type="text"
          inputMode="decimal"
          aria-label={`Số lượng dòng ${String(index + 1)}`}
          aria-invalid={issueOf(row.key) ? true : undefined}
          value={row.quantity}
          disabled={locked}
          onChange={(e) => update(row.key, { quantity: e.target.value, calc: null })}
          className={cn(INPUT_CLASS, 'tabular w-full text-right')}
        />
      ),
    },
    {
      key: 'unit',
      header: 'Đơn vị',
      width: 'w-14',
      cell: (row) => (
        <span className="text-fg-muted">{row.unitCode === '' ? '' : UNIT_LABEL[row.unitCode]}</span>
      ),
    },
    ...(onPickClass
      ? ([
          {
            key: 'class',
            header: 'Lớp',
            width: 'w-[150px]',
            cell: (row: EditRow, index: number) => {
              if (row.kind === 'GIFT') return <span className="text-fg-muted">—</span>;
              const ready = row.packageId !== '' && row.mode !== '';
              return (
                <button
                  type="button"
                  disabled={locked || !ready}
                  aria-label={`${row.classPick ? row.classPick.classCode : ready ? 'Chọn lớp…' : 'Chọn gói trước'} (lớp dòng ${String(index + 1)})`}
                  onClick={() => onPickClass(row, index)}
                  className="focus-ring tap min-h-9 text-left text-link hover:underline disabled:text-fg-muted disabled:no-underline"
                >
                  {row.classPick ? row.classPick.classCode : ready ? 'Chọn lớp…' : 'Chọn gói trước'}
                </button>
              );
            },
          },
          {
            key: 'class-date',
            header: 'Ngày vào lớp',
            width: 'w-[120px]',
            // Chưa chọn lớp thì ô ngày khoá; chọn lớp thì bắt buộc có ngày (HMT_THIEU_NGAY_VAO_LOP), đổi ngày bằng cách mở lại hộp chọn.
            cell: (row: EditRow, index: number) =>
              row.kind === 'ENROL' && row.classPick ? (
                <button
                  type="button"
                  disabled={locked}
                  aria-label={`${pickDateLabel(row.classPick)} (ngày vào lớp dòng ${String(index + 1)})`}
                  onClick={() => onPickClass(row, index)}
                  className="focus-ring tap tabular min-h-9 text-left text-link hover:underline"
                >
                  {pickDateLabel(row.classPick)}
                </button>
              ) : (
                <span
                  className="text-fg-muted"
                  aria-label={`Ngày vào lớp dòng ${String(index + 1)}: chọn lớp trước`}
                >
                  —
                </span>
              ),
          },
        ] satisfies LineColumn<EditRow>[])
      : []),
    {
      key: 'unit-price',
      header: 'Đơn giá',
      align: 'right',
      width: 'w-[84px]',
      cell: (row) => {
        const calc: RowCalc | undefined = calcs[row.key];
        if (calc?.status === 'pending') return <span className="text-fg">Đang tính…</span>;
        return (
          <span className="tabular">{priceText(calc, row, 'unitPrice', row.kind === 'GIFT')}</span>
        );
      },
    },
    // Q-74: Tạo báo giá 11 cột (BH02_tao: Chiết khấu gộp một cột, có Tổng %); Sửa báo giá 13 cột (BH02_sua: Loại chiết khấu, %, Giảm).
    layout === 'tao'
      ? {
          key: 'discount',
          header: 'Ưu đãi',
          cell: (row, index) => discountCell(row, index),
        }
      : {
          key: 'discount',
          header: 'Loại ưu đãi',
          cell: (row, index) => discountCell(row, index),
        },
    ...(layout === 'tao'
      ? ([
          {
            key: 'percent',
            header: 'Tổng %',
            align: 'right',
            width: 'w-[76px]',
            cell: (row: EditRow) => <span className="tabular">{totalPercentText(row) ?? '—'}</span>,
          },
        ] satisfies LineColumn<EditRow>[])
      : []),
    ...(layout === 'sua'
      ? ([
          {
            key: 'percent',
            header: '%',
            align: 'right',
            width: 'w-[76px]',
            cell: (row: EditRow) => <span className="tabular">{totalPercentText(row) ?? '—'}</span>,
          },
          {
            key: 'reduction',
            header: 'Giảm',
            align: 'right',
            width: 'w-[92px]',
            cell: (row: EditRow) => (
              <span className="tabular">
                {calcs[row.key]?.status === 'pending'
                  ? '…'
                  : priceText(calcs[row.key], row, 'discountAmount', row.kind === 'GIFT')}
              </span>
            ),
          },
        ] satisfies LineColumn<EditRow>[])
      : []),
    {
      key: 'total',
      header: 'Thành tiền',
      align: 'right',
      width: 'w-[104px]',
      cell: (row) => (
        <span className="tabular font-semibold">
          {calcs[row.key]?.status === 'pending'
            ? '…'
            : limitIssues.some((i) => i.rowKey === row.key)
              ? '—'
              : priceText(calcs[row.key], row, 'lineTotal', row.kind === 'GIFT')}
        </span>
      ),
    },
    {
      key: 'remove',
      header: null,
      width: 'w-[70px]',
      headerSrOnly: 'Xoá dòng',
      cell: (row, index) => (
        <IconButton
          icon="close"
          label={`Xoá dòng ${String(index + 1)}`}
          disabled={locked}
          onClick={() => onChange(rows.filter((r) => r.key !== row.key))}
        />
      ),
    },
  ];

  return (
    <div className="flex flex-col gap-2">
      {opportunityHref !== null && (
        <p className="text-caption text-fg-muted">
          Chưa thấy học sinh?{' '}
          <Link to={opportunityHref} className="font-medium text-link hover:underline">
            Thêm học sinh ở cơ hội.
          </Link>
        </p>
      )}
      <LineTable<EditRow>
        caption="Gói học (đang sửa)"
        // Vùng cuộn nhận bàn phím: lúc danh sách em còn tải, mọi ô trong bảng bị khoá nên không có phần tử nào focus được (axe scrollable-region-focusable).
        scrollFocusable
        columns={columns}
        rows={rows}
        rowKey={(row) => row.key}
        rowLabel={(_row, index) => `Dòng ${String(index + 1)}`}
        rowBusy={(row) => calcs[row.key]?.status === 'pending'}
        rowAccent={(row) => {
          const calc: RowCalc | undefined = calcs[row.key];
          if (issueOf(row.key) || calc?.status === 'error') return 'danger';
          if (calc?.status === 'ok' && calc.overCap) return 'warning';
          return undefined;
        }}
        rowClassName={(row) => {
          const calc: RowCalc | undefined = calcs[row.key];
          if (issueOf(row.key) || calc?.status === 'error') return 'bg-danger-subtle';
          if (calc?.status === 'ok' && calc.overCap) return 'bg-warning-subtle';
          return undefined;
        }}
        below={(row) => {
          const calc: RowCalc | undefined = calcs[row.key];
          const issue = issueOf(row.key);
          const gift = row.kind === 'GIFT';
          const calcError = calc?.status === 'error' ? calc.message : null;
          const needsStudent = calc?.status === 'needs-student';
          if (!calcError && !gift && !issue && !needsStudent) return null;
          return (
            <div className="flex flex-col gap-0.5">
              {needsStudent && (
                <p className="text-fg-muted">
                  {gift ? 'Chọn học sinh để thêm quà' : 'Chọn học sinh để xem giá'}
                </p>
              )}
              {calcError && (
                <p role="alert" className="text-on-danger-subtle">
                  {calcError}
                </p>
              )}
              {gift && (
                <p className="text-fg-muted">
                  {`Quà tặng: không tính vào trần ưu đãi${cap_ === null ? '' : ` ${String(cap_)}%`}, không giảm thêm.`}
                </p>
              )}
              {issue && (
                <p role="alert" className="text-on-danger-subtle">
                  {issue.message}
                </p>
              )}
            </div>
          );
        }}
      />
      <p className="text-caption text-fg-muted">Kéo thanh ngang để xem các cột bên phải.</p>
      {/* Khung BH02_sua: trần đọc từ tham số cài đặt (discount_total_cap_percent), không viết cứng. */}
      {/* Khung BH02_chip_vuot_tran: có dòng vượt trần thì câu hiện trong hộp cảnh báo vàng; vẫn Lưu và Gửi được (R-V2-11). */}
      {cap !== null &&
        (rows.some((r) => {
          const c: RowCalc | undefined = calcs[r.key];
          return c?.status === 'ok' && c.overCap;
        }) ? (
          <Alert tone="warning">{quoteCapText(cap)}</Alert>
        ) : (
          <p className="text-caption text-fg-muted">{quoteCapText(cap)}</p>
        ))}
      <div className="flex flex-wrap gap-2">
        <Button
          icon="plus"
          disabled={disabled}
          onClick={() => {
            const next = insertPackageRow(rows, { ...blankRow(), studentId: firstStudentId });
            if (studentsLoading) {
              const had = new Set(rows.map((r) => r.key));
              for (const r of next) if (!had.has(r.key)) addedWhileLoading.current.add(r.key);
            }
            onChange(next);
          }}
        >
          Thêm dòng
        </Button>
        <Button
          icon="plus"
          disabled={locked || students.length < 2}
          onClick={() =>
            onChange(
              addFamilyRows(
                rows,
                students.map((st) => st.id),
              ),
            )
          }
        >
          Thêm cả nhà
        </Button>
        {allowGift && (
          <Button icon="plus" disabled={locked} onClick={() => setGiftOpen(true)}>
            Thêm quà tặng
          </Button>
        )}
      </div>
      <p className="text-caption text-fg-muted">
        {allowGift
          ? 'Số lượng do nhân viên điền; đơn giá, giảm, thành tiền do hệ thống tính. Quà tặng (kể cả giờ học tặng) là một dòng riêng, thêm bằng «Thêm quà tặng».'
          : 'Số lượng do nhân viên điền; đơn giá, giảm, thành tiền do hệ thống tính.'}
      </p>
      <QuoteGiftDialog
        open={giftOpen}
        onOpenChange={setGiftOpen}
        opportunityId={opportunityId}
        policies={giftPolicies}
        discountPolicies={policies}
        cap={cap}
        onPick={(policy) => {
          onChange([...rows, { ...giftRow(policy), studentId: firstStudentId }]);
          setGiftOpen(false);
        }}
        onPickProduct={(pkg, policy, percent) => {
          onChange(insertPackageRow(rows, giftProductRow(pkg, policy, firstStudentId, percent)));
          setGiftOpen(false);
        }}
      />
      <QuotePolicyDialog
        open={policyFor !== null}
        onOpenChange={(open) => !open && setPolicyFor(null)}
        policies={policyFor === null ? [] : policiesFor(rows.find((r) => r.key === policyFor))}
        selected={
          rows
            .find((r) => r.key === policyFor)
            ?.discounts.map((d) => ({ policyId: d.policyId, value: d.value })) ?? []
        }
        opportunityId={opportunityId}
        row={rows.find((r) => r.key === policyFor)}
        cap={cap}
        onApply={(choices) => {
          const row = rows.find((r) => r.key === policyFor);
          if (!row) return;
          // Giữ chính sách đã có (kèm mọi trường khác), lấy mức mới điền trong hộp.
          update(row.key, {
            discounts: choices.map(({ policyId, value }) => {
              const had = row.discounts.find((d) => d.policyId === policyId);
              return had
                ? { ...had, value }
                : { policyId, name: policyById.get(policyId)?.name ?? '', value };
            }),
          });
        }}
      />
    </div>
  );
}
