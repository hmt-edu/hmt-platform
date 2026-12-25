// Khuôn K3 Chi tiết (bản ghi): thanh trên (tên loại bản ghi, Sửa / Lưu / Huỷ, hành động, phân trang), thanh
// giai đoạn, hàng nút nghiệp vụ + Sub-stage, nút liên kết (smart button) có số đếm, thân bản ghi, cột phải
// "Ghi chú & hoạt động". Ba chế độ: xem, sửa, tạo mới. Theo quyết định 13/10: mọi nút "Tạo" mở thẳng khuôn
// này ở trạng thái trống; giai đoạn, nút liên kết, ghi chú mờ cho đến khi lưu (khác gói v4: không có ngăn
// kéo "Tạo nhanh").
import { useState, type ReactNode } from 'react';
import { Button, IconButton } from '../ui/Button';
import { cn } from '../ui/cn';
import { Icon, type IconName } from '../ui/icons';
import { DropdownMenu, Popover, type MenuItem } from '../ui/Overlays';
import { UnsavedGuard } from '../ui/Dialogs';
import { RefreshStatus } from '../ui/RefreshStatus';
import { useRefreshAction } from '../ui/useRefreshAction';
import { StageBar, type StageStep } from '../ui/Stage';
import { smartTarget, type SmartTarget, type SmartZeroBehavior } from './smartButton';
import { isBusinessCode } from './businessCode';

export type DetailMode = 'view' | 'edit' | 'create';

export type SmartItem = {
  key: string;
  label: string;
  icon: IconName;
  count: number;
  /** Chữ thay cho số khi không đếm được (ví dụ «—»: bản ghi không có nguồn sinh ra bản ghi liên quan). */
  countText?: string | undefined;
  /** Ẩn hẳn nút (người xem không có quyền với bản ghi liên quan, ví dụ Kế toán không có Ghi danh): không hiện «0» gây hiểu nhầm. */
  hidden?: boolean | undefined;
  /** Nút chưa dùng được (chưa có màn đích): mờ, kèm chú thích. */
  unavailable?: string | undefined;
  /** Dòng phụ dưới nhãn (khung GV2-08: «Báo cáo lớp: chưa xuất · hạn 01/12 09:15»). */
  note?: string | undefined;
  /** Đổi màu khi quá hạn (GV2-08: nút trung tính, chỉ đổi màu khi quá hạn). Không đặt = trung tính. */
  tone?: 'danger' | undefined;
  /** Gọi khi bấm: `target` cho biết mở danh sách (nhiều), mở thẳng bản ghi (một) hay danh sách rỗng (không có). */
  onOpen: (target: Exclude<SmartTarget, 'none'>) => void;
};

/** Hàng nút liên kết có số đếm. Mờ cho đến khi bản ghi được lưu (`disabled`). */
export function SmartButtons({
  items,
  disabled = false,
  zero = 'empty-list',
}: {
  items: SmartItem[];
  disabled?: boolean | undefined;
  zero?: SmartZeroBehavior | undefined;
}) {
  const visible = items.filter((item) => item.hidden !== true);
  if (visible.length === 0) return null;
  return (
    <ul
      aria-label="Bản ghi liên quan"
      className={cn(
        // Soát khổ 1280 (Chat 11:52 25/12): chia cột theo màn (6 cột ở 1280) làm ô hẹp ~97px trong cột trái hồ sơ, nhãn «Lịch hẹn»,
        // «Phụ huynh» gãy hai dòng. Nay chia theo bề rộng thật của khung: mỗi ô tối thiểu 8,5rem, đủ chỗ thì thêm cột.
        // Ô cuối hàng, cuối cột lấn 1px để vạch ô trùng viền khung (không vạch đôi khi số hàng thay đổi theo khổ).
        'grid grid-cols-[repeat(auto-fill,minmax(8.5rem,1fr))] overflow-hidden rounded-box border border-border bg-surface [&>li]:-mr-px [&>li]:-mb-px',
        disabled && 'opacity-50',
      )}
    >
      {visible.map((item) => {
        const target = smartTarget(item.count, zero);
        return (
          <li
            key={item.key}
            className={cn(
              'border-r border-b border-border',
              // Tester 24/12: ô có dòng phụ (Buổi học: Nhận xét buổi, Phiếu từng em) hẹp thì chữ bị cắt; chiếm hai cột.
              item.note && 'col-span-2',
            )}
          >
            <button
              type="button"
              disabled={disabled || target === 'none' || item.unavailable !== undefined}
              title={item.unavailable}
              onClick={() => target !== 'none' && item.onOpen(target)}
              className={cn(
                'focus-ring flex min-h-14 w-full items-center gap-2.5 px-3 py-2 text-left hover:bg-hover disabled:cursor-not-allowed disabled:hover:bg-transparent',
                item.tone === 'danger' && 'bg-danger-subtle',
              )}
            >
              <Icon
                name={item.icon}
                className={cn('shrink-0', item.tone === 'danger' ? 'text-danger' : 'text-fg-label')}
              />
              {/* Tên đọc lấy từ chính chữ trong nút («Nhãn số», luật axe label-content-name-mismatch); chữ trong DOM là nhãn rồi số, hiển thị số trên nhãn dưới nhờ flex-col-reverse. */}
              <span className="flex min-w-0 flex-col">
                <span className="flex min-w-0 flex-col-reverse">
                  {/* Soi UX Đào tạo dòng 53 (UX-C08): nhãn dài xuống dòng (tối đa hai dòng), không cắt «Nhận xét buổi (…». */}
                  <span className="line-clamp-2 text-caption break-words text-fg-muted">
                    {item.label}
                  </span>
                  <b className="tabular block text-h3 font-semibold">
                    {item.countText ?? item.count}
                  </b>
                </span>
                {item.note && (
                  <span
                    // Dòng 156: rê chuột đọc đủ. Soi UX Đào tạo 54 (tester 24/12): dòng phụ không cắt ở hai dòng nữa («Mở màn Buổi dạy…»), xuống dòng đủ chữ.
                    title={item.note}
                    className={cn(
                      'text-caption break-words',
                      item.tone === 'danger' ? 'text-danger' : 'text-fg-muted',
                    )}
                  >
                    {item.note}
                  </span>
                )}
              </span>
            </button>
          </li>
        );
      })}
    </ul>
  );
}

/**
 * Chú thích thường trực thu vào biểu tượng (i): rê chuột để đọc (mẫu B3, rà soát 23/11).
 * Soi UX TS dòng 37 (kiểm staging 23/12): bấm (i) không ra gì, điện thoại không rê chuột được. Nay bấm mở ô chú thích nhỏ.
 */
/** Nút (i) mở lời giải thích; `label` cho chữ cạnh biểu tượng (khung SOI2_GD02: «Giải thích tình trạng»), không thì chỉ biểu tượng. */
export function InfoTip({ text, label }: { text: string; label?: string | undefined }) {
  return (
    <Popover
      label={text}
      className="max-w-72 text-caption text-fg"
      trigger={
        <button
          type="button"
          title={text}
          aria-label={label ? undefined : text}
          className="focus-ring ml-1.5 inline-flex items-center gap-1 align-middle text-fg-muted hover:text-fg-label"
        >
          <Icon name="info" size={16} />
          {label}
        </button>
      }
    >
      {text}
    </Popover>
  );
}

/** Nút menu của đầu trang bản ghi (vd «Hành động»): chữ kèm mũi tên, mở danh sách việc. */
function menuButton(menu: { label: string; items: MenuItem[] }) {
  return (
    <DropdownMenu
      trigger={
        <Button variant="text" icon="chevronDown">
          {menu.label}
        </Button>
      }
      items={menu.items}
    />
  );
}

/** Tên trường và giá trị trong thân bản ghi. */
export function DetailField({
  label,
  hint,
  required,
  mode,
  value,
  editor,
  error,
}: {
  label: string;
  /** Chú nhỏ cạnh nhãn ("bắt buộc từ L5"). */
  hint?: string | undefined;
  required?: boolean | undefined;
  mode: DetailMode;
  /** Giá trị khi xem. */
  value: ReactNode;
  /** Ô nhập khi sửa hoặc tạo mới. */
  editor?: ReactNode | undefined;
  error?: string | null | undefined;
}) {
  const editing = mode !== 'view' && editor !== undefined;
  // Quyết định anh Trường 26/11/2026 (thay Mẫu B6): trường trống vẫn hiện nhãn, giá trị để trống (không «—»).
  // Trường chỉ áp dụng theo trạng thái, loại hay vai thì màn tự không dựng.
  return (
    <div
      data-field-error={editing && error ? true : undefined}
      className="grid min-h-8 grid-cols-1 items-center gap-1 py-1 sm:grid-cols-[150px_minmax(0,1fr)] sm:gap-2"
    >
      <dt className="text-body font-semibold">
        {label}
        {required && editing && <span className="text-on-danger-subtle"> *</span>}
        {hint && <InfoTip text={hint} />}
      </dt>
      <dd className="min-w-0">
        {editing ? (
          <div className="flex flex-col gap-1">
            {editor}
            {error && (
              <p className="flex items-start gap-1 text-caption text-on-danger-subtle">
                <Icon name="alert" size={16} className="mt-px shrink-0" />
                {error}
              </p>
            )}
          </div>
        ) : (
          // Mã nghiệp vụ một dòng, không gãy ở dấu gạch (soát khổ 1280, Chat 11:52 25/12); chữ khác vẫn xuống dòng.
          <span className={isBusinessCode(value) ? 'whitespace-nowrap' : 'break-words'}>
            {value}
          </span>
        )}
      </dd>
    </div>
  );
}

/** Nhóm trường có tiêu đề nhỏ viết hoa (THÔNG TIN PHỤ HUYNH). */
export function DetailSection({
  title,
  hint,
  children,
}: {
  title: string;
  /** Chữ hướng dẫn của mục, đưa vào (i) cạnh tiêu đề thay vì đoạn chữ chèn giữa (Soi UX LOP-02 dòng 24, khung SOI2_LOP02_tong_quan_i_mo). */
  hint?: string | undefined;
  children: ReactNode;
}) {
  return (
    <section className="flex min-w-0 flex-col">
      <h3 className="mb-1 text-caption font-semibold tracking-wide text-fg-muted uppercase">
        {title}
        {hint && <InfoTip text={hint} />}
      </h3>
      <dl className="flex flex-col">{children}</dl>
    </section>
  );
}

/** Như DetailSection nhưng nội dung tự do (bảng, danh sách, đoạn chữ, nút), không bọc <dl>: <dl> chỉ được chứa cặp <dt>/<dd>. */
export function DetailBlock({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="flex min-w-0 flex-col">
      <h3 className="mb-1 text-caption font-semibold tracking-wide text-fg-muted uppercase">
        {title}
      </h3>
      <div className="flex flex-col">{children}</div>
    </section>
  );
}

export type DetailPager = {
  index: number;
  total: number;
  onPrev?: (() => void) | undefined;
  onNext?: (() => void) | undefined;
};

const COPIED_MS = 1_500; // allow-number: thời gian hiện dấu tích sau khi chép, không phải số nghiệp vụ

export function RecordDetail({
  kind,
  code,
  title,
  mode,
  dirty = false,
  saving = false,
  saveDisabled = false,
  onEdit,
  onSave,
  onCancel,
  headerActions,
  menuBesideEdit = false,
  attachments,
  menu,
  pager,
  onRefresh,
  readOnly = false,
  editLabel = 'Sửa',
  quietEdit = false,
  showEdit,
  menuWhileEditing = false,
  saveLabel = 'Lưu',
  stickyHeader,
  stage,
  stageNote,
  stageNoteLabel,
  stageShowCode = true,
  businessActions,
  subStage,
  summary,
  smart,
  smartZero,
  children,
  aside,
  asideLabel = 'Ghi chú và hoạt động',
}: {
  /** Tên loại bản ghi ở thanh trên ("Cơ hội"). */
  kind: string;
  /**
   * Mã nghiệp vụ (LD000424, CO003856, PKT000130) cạnh chữ loại bản ghi, có nút chép (Soi UX 22/12, lô TS-L3):
   * khách gọi đọc mã là đối chiếu được ngay trên màn. Bỏ trống khi Tạo mới.
   */
  code?: string | undefined;
  /** Tên bản ghi to ở đầu thân (rỗng khi Tạo mới). */
  title: string;
  mode: DetailMode;
  /** Có thay đổi chưa lưu: rời trang thì hỏi (CHUNG-26). */
  dirty?: boolean | undefined;
  saving?: boolean | undefined;
  /** Nút Lưu mờ khi dữ liệu đang sửa chưa hợp lệ (ví dụ vượt hạn mức Ưu đãi linh hoạt, Q-151). */
  saveDisabled?: boolean | undefined;
  onEdit: () => void;
  onSave: () => void;
  onCancel: () => void;
  /** Nút cạnh Sửa (Tạo, Assign…). */
  headerActions?: ReactNode | undefined;
  /** Menu (vd «Hành động») đứng ngay cạnh nút Sửa thay vì ở mép phải (Soi UX LOP-02 dòng 23, khung SOI2_LOP02_tong_quan). */
  menuBesideEdit?: boolean | undefined;
  attachments?: { count: number } | undefined;
  menu?: { label: string; items: MenuItem[] } | undefined;
  pager?: DetailPager | undefined;
  onRefresh?: (() => unknown) | undefined;
  /** Chỉ đọc (bản "Đã gộp", hoặc người xem không có quyền Sửa): ẩn Sửa và các nút cạnh Sửa, khoá thanh giai đoạn. */
  readOnly?: boolean | undefined;
  /** Nút Sửa viền (không cam) khi màn có nút bước tiếp theo cam («một màn một nút cam»: Lead, Cơ hội). */
  quietEdit?: boolean | undefined;
  /** Chữ nút lưu khi đang sửa hoặc tạo (Lớp: «Lưu nháp», «Lưu thay đổi» theo khung LOP03_*). */
  saveLabel?: string | undefined;
  /** Biểu mẫu dài: ghim thanh tiêu đề để luôn thấy nút Lưu, Huỷ. */
  stickyHeader?: boolean | undefined;
  /** Chữ nút Sửa ở thanh tiêu đề (Đơn hàng: "Sửa đơn"). */
  editLabel?: string | undefined;
  /** Hiện nút Sửa; mặc định theo `!readOnly`. Đơn hàng, Phiếu thu khoá thanh giai đoạn (readOnly) nhưng vẫn hiện nút Sửa khi có quyền. */
  showEdit?: boolean | undefined;
  /** Menu Hành động vẫn hiện khi đang sửa (Đơn hàng, Phiếu thu: canvas BH05_nhap_sua, TC02_nhap_sua). Màn khác ẩn như cũ. */
  menuWhileEditing?: boolean | undefined;
  stage?:
    | {
        steps: StageStep[];
        current: string;
        forwardOnly?: boolean | undefined;
        /** Thanh co vừa khung (không cuộn ngang): nhãn bước cắt «…», bước hiện tại rộng gấp đôi. Dùng cho thanh dài như L1–L8. */
        fit?: boolean | undefined;
        /** Rút gọn: chỉ bước hiện tại và bước kế ghi tên, bước khác chỉ mã (StageBar.abbreviate). */
        abbreviate?: boolean | undefined;
        onSelect: (step: StageStep) => void;
        onLockedClick?: ((step: StageStep, reason: string) => void) | undefined;
        /** Dải chỉ để xem: chuyển bước bằng nút trên thanh nút (ticket, Soi UX CSKH dòng 7). */
        readOnly?: boolean | undefined;
      }
    | undefined;
  /** Dòng chú dưới thanh giai đoạn ("Stage chỉ đọc, đổi bằng nút bên dưới"). */
  stageNote?: string | undefined;
  /** Chữ cạnh nút (i) của dòng chú (Ghi danh: «Giải thích tình trạng»); bỏ trống thì chỉ biểu tượng. */
  stageNoteLabel?: string | undefined;
  /** Hiện mã bước trên thanh Stage; tắt khi mã là tên kỹ thuật (phiếu kiểm tra). */
  stageShowCode?: boolean | undefined;
  businessActions?: ReactNode | undefined;
  subStage?: ReactNode | undefined;
  /** Khối đầu hồ sơ trên hàng nút liên kết (Làm nhanh, thẻ tóm tắt, cờ cảnh báo của hồ sơ 360°). */
  summary?: ReactNode | undefined;
  smart?: SmartItem[] | undefined;
  smartZero?: SmartZeroBehavior | undefined;
  children: ReactNode;
  aside: ReactNode;
  /** Tên vùng bên phải cho trình đọc màn hình (mặc định: ghi chú và hoạt động). */
  asideLabel?: string | undefined;
}) {
  const reload = useRefreshAction(onRefresh);
  const creating = mode === 'create';
  const editing = mode !== 'view';
  return (
    <div className="flex flex-col gap-3.5">
      <UnsavedGuard when={editing && dirty} />
      <header
        className={cn(
          'flex flex-wrap items-center gap-2 rounded-box border border-border bg-surface px-3 py-2.5',
          stickyHeader && 'sticky top-topbar z-[9]',
        )}
      >
        <h1 className="mr-1 font-display text-h2">{kind}</h1>
        {code && !creating && <RecordCode code={code} />}
        {editing ? (
          <>
            <Button
              variant="primary"
              icon="checkMark"
              loading={saving}
              disabled={saveDisabled}
              onClick={onSave}
            >
              {saveLabel}
            </Button>
            <Button onClick={onCancel} disabled={saving}>
              Huỷ
            </Button>
            {/* Mẫu B15: chỗ cho nhãn «Chưa lưu» luôn có khi sửa, hiện nhãn thì nút Lưu/Huỷ không dời. */}
            <span className="inline-block min-w-[4.5rem] text-caption text-fg-muted">
              {dirty && !saving ? 'Chưa lưu' : ''}
            </span>
          </>
        ) : (
          <>
            {(showEdit ?? !readOnly) && (
              <Button variant={quietEdit ? 'secondary' : 'primary'} icon="edit" onClick={onEdit}>
                {editLabel}
              </Button>
            )}
            {headerActions}
            {menu && menuBesideEdit && menuButton(menu)}
          </>
        )}
        <div className="ml-auto flex flex-wrap items-center gap-2">
          {attachments && !editing && (
            <Button variant="text" icon="attach" disabled title="Đính kèm chưa bật">
              Đính kèm ({attachments.count})
            </Button>
          )}
          {menu && !menuBesideEdit && (menuWhileEditing || !editing) && menuButton(menu)}
          {pager && !editing && (
            <div
              className="tabular flex items-center gap-1 text-body text-fg-label"
              aria-live="polite"
            >
              <span>
                {pager.index} / {pager.total}
              </span>
              <IconButton
                icon="chevronLeft"
                label="Bản ghi trước"
                disabled={!pager.onPrev}
                onClick={pager.onPrev}
              />
              <IconButton
                icon="chevronRight"
                label="Bản ghi sau"
                disabled={!pager.onNext}
                onClick={pager.onNext}
              />
            </div>
          )}
          {onRefresh && !creating && (
            <>
              <RefreshStatus state={reload} />
              <IconButton
                icon="refresh"
                label="Làm mới"
                bordered
                loading={reload.busy}
                onClick={reload.refresh}
              />
            </>
          )}
        </div>
      </header>

      {/* Máy tính: hai cột cao bằng nhau (anh 22:42, B4): cột phải lấy chiều cao cột trái, nội dung cột phải đặt tuyệt đối nên không
          kéo dài hàng; Ghi chú & hoạt động tự cuộn bên trong. Tối thiểu 36rem để ô ghi chú và bộ lọc luôn đủ chỗ khi cột trái ngắn. */}
      <div className="flex flex-col gap-3.5 xl:flex-row xl:items-stretch">
        <div className="flex min-w-0 flex-1 flex-col gap-3.5">
          {stage && (
            <div className="rounded-box border border-border bg-surface p-2">
              <StageBar
                steps={stage.steps}
                showCode={stageShowCode}
                current={stage.current}
                forwardOnly={stage.forwardOnly}
                fit={stage.fit}
                abbreviate={stage.abbreviate}
                onSelect={stage.onSelect}
                onLockedClick={stage.onLockedClick}
                readOnly={stage.readOnly}
                disabled={creating || readOnly}
              />
              {stageNote && (
                <p className="px-3.5 pt-1.5 pb-1 text-caption text-fg-muted">
                  <InfoTip text={stageNote} label={stageNoteLabel} />
                </p>
              )}
            </div>
          )}
          {(businessActions || subStage) && (
            <div
              className={cn(
                // empty:hidden: không có nút nghiệp vụ nào thì không dựng thanh trắng giữa Stage và nút liên quan (khung BH02_sua, BH02_don, BH05_* không vẽ thanh này).
                'flex flex-wrap items-center gap-2 rounded-box border border-border bg-surface p-3 empty:hidden',
                creating && 'opacity-50',
              )}
              {...(creating ? { inert: true } : {})}
            >
              {businessActions}
              {subStage && <div className="ml-auto flex items-center gap-2">{subStage}</div>}
            </div>
          )}
          {/* Bản ghi chưa lưu thì chưa có gì liên quan: ẩn cả hàng nút (không hiện nút mờ số 0). */}
          {!creating && summary}
          {smart && !creating && <SmartButtons items={smart} zero={smartZero} />}
          <article className="rounded-box border border-border bg-surface px-6 pt-5 pb-6">
            <h2 className="mb-4 font-display text-h1">
              {title || (creating ? `${kind} mới` : kind)}
            </h2>
            {children}
          </article>
        </div>
        {/* aside = null (ví dụ tạo ticket mới, chưa có ghi chú): không dựng cột phải để thân bản ghi giãn hết chiều ngang. */}
        {aside !== null && (
          <aside
            aria-label={asideLabel}
            className="w-full shrink-0 xl:relative xl:min-h-[36rem] xl:w-[380px]"
          >
            {/* Cột phải dài hơn cột trái thì cuộn cả cột; tabIndex để cuộn bằng bàn phím cả khi bên trong không có gì nhận focus. */}
            <div
              data-aside-body
              tabIndex={0}
              className="focus-ring flex flex-col xl:absolute xl:inset-0 xl:overflow-y-auto"
            >
              {aside}
            </div>
          </aside>
        )}
      </div>
    </div>
  );
}

/** Mã bản ghi ở thanh tiêu đề: chữ đều cột, nút chép đổi thành dấu tích trong chốc lát khi đã chép. */
function RecordCode({ code }: { code: string }) {
  const [copied, setCopied] = useState(false);
  async function copy() {
    try {
      await navigator.clipboard.writeText(code);
      setCopied(true);
      window.setTimeout(() => setCopied(false), COPIED_MS);
    } catch {
      setCopied(false);
    }
  }
  return (
    <span className="mr-1 inline-flex items-center gap-0.5 font-mono text-body text-fg-muted">
      {code}
      <IconButton
        icon={copied ? 'checkMark' : 'copy'}
        label={copied ? `Đã chép mã ${code}` : `Chép mã ${code}`}
        onClick={() => void copy()}
      />
    </span>
  );
}
