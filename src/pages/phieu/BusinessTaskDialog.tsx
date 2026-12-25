// Hộp thoại tạo phiếu Bảo lưu hoặc Chuyển lớp từ chi tiết ticket (CSN-06a, CSN-06b). Dữ liệu gửi app.create_ticket_task; luật chặn thật ở DB.
import { useState } from 'react';
import { FormDialog } from '../../ui/Dialogs';
import { Field, TextAreaField, TextField } from '../../ui/Field';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { formatDate, formatMoney, formatNumber } from '../../lib/format';
import {
  buildBusinessPayload,
  classChoices,
  classOptionLabel,
  EMPTY_BUSINESS_DRAFT,
  FEE_TRANSFER_KINDS,
  HOLD_MODES,
  MONEY_MODES,
  REFUND_KINDS,
  type RefundKind,
  type MoneyMode,
  enrollmentSelectableFor,
  ticketEnrollmentPrefill,
  holdEnrollmentChoices,
  holdPreviewArgs,
  holdPreviewText,
  runningHold,
  type BusinessType,
  type HoldMode,
  TRANSFER_BRANCH_KIND,
  TRANSFER_KINDS,
  validateBusinessDraft,
  type BusinessDraft,
} from './businessTaskForm';
import { FeeTransferTable } from './FeeTransferTable';
import { RefundDraftPreview } from './RefundDraftPreview';
import { TASK_TYPE_LABEL } from './taskLabels';
import { TaskRouteNote } from './TaskRouteNote';
import {
  useDestBranches,
  useFeeTransferOrders,
  useFeeTransferPreview,
  useHoldPreview,
  useRefundReasons,
  useTaskOptions,
} from './useTaskCreate';
import { useLegacyHoldFrom } from '../ghi-danh/useLegacyHoldFrom';

export function BusinessTaskDialog({
  type,
  ticketId,
  ticketCode,
  ticketBranchId,
  ticketEnrollmentId,
  hasStudent,
  open,
  onOpenChange,
  busy,
  error,
  onCreate,
}: {
  type: BusinessType;
  ticketId: string;
  ticketCode: string;
  /** Cơ sở của ticket: loại khỏi danh sách cơ sở mới. */
  ticketBranchId?: string;
  /** Ghi danh đã gắn ở ticket: mở hộp thì chọn sẵn nếu nằm trong danh sách chọn được (soi cskh 36, 25/12). */
  ticketEnrollmentId?: string | null;
  hasStudent: boolean;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  busy: boolean;
  error: string | null;
  /** send = true: tạo rồi gửi duyệt luôn; false: chỉ lưu ở bước Nháp. */
  onCreate: (reason: string, payload: unknown, send: boolean) => void;
}) {
  const options = useTaskOptions(ticketId, open && hasStudent);
  const refundReasons = useRefundReasons(open && type === 'HOAN_PHI');
  const branches = useDestBranches(open && type === 'CHUYEN_LOP');
  const [draft, setDraft] = useState<BusinessDraft>(EMPTY_BUSINESS_DRAFT);
  const [show, setShow] = useState(false);
  const set = (patch: Partial<BusinessDraft>) => setDraft((d) => ({ ...d, ...patch }));
  const errors = show ? validateBusinessDraft(type, draft, hasStudent) : {};
  const data = options.data;
  const reasons =
    (type === 'BAO_LUU'
      ? data?.hold_reasons
      : type === 'DUNG_HOC'
        ? data?.stop_reasons
        : type === 'HOAN_PHI'
          ? refundReasons.data
          : data?.transfer_reasons) ?? [];
  const enrollment = data?.enrollments.find((x) => x.id === draft.enrollmentId);
  // Mig 990 (phương án b): một lần gọi lấy ngày bảo lưu theo dữ liệu cũ của các ghi danh Bảo lưu.
  const legacyHold = useLegacyHoldFrom(
    type === 'BAO_LUU' && draft.holdMode === 'MOI'
      ? (data?.enrollments ?? []).filter((x) => x.status_code === 'BAO_LUU').map((x) => x.id)
      : [],
  );
  const legacyStart = legacyHold.data?.get(draft.enrollmentId);
  const classes = data ? classChoices(data, draft.enrollmentId) : [];
  const enrollmentChoices = !data
    ? []
    : type === 'BAO_LUU'
      ? holdEnrollmentChoices(data, draft.holdMode, legacyHold.data)
      : (type === 'DUNG_HOC' || type === 'CHUYEN_PHI' || type === 'HOAN_PHI'
          ? data.enrollments
          : data.enrollments.filter((x) => x.status_code !== 'BAO_LUU')
        ).filter((x) => enrollmentSelectableFor(type, x.status_code));
  // Soi cskh 36 (25/12): chọn sẵn ghi danh của ticket một lần mỗi lần mở hộp; người dùng vẫn đổi được.
  const [prefilled, setPrefilled] = useState(false);
  const prefillId = ticketEnrollmentPrefill(
    enrollmentChoices.map((x) => x.id),
    ticketEnrollmentId,
  );
  // Chỉnh state ngay lúc vẽ (không dùng effect): mở hộp, có dữ liệu mà chưa chọn sẵn thì chọn một lần; đóng hộp thì đặt lại.
  if (!open && prefilled) setPrefilled(false);
  if (open && data && !prefilled) {
    setPrefilled(true);
    if (prefillId !== '' && draft.enrollmentId === '')
      set({
        enrollmentId: prefillId,
        ...(legacyHold.data?.get(prefillId) && { holdStart: legacyHold.data.get(prefillId) ?? '' }),
      });
  }
  const hold = data && type === 'BAO_LUU' ? runningHold(data, draft.enrollmentId) : null;
  const newClass = classes.find((c) => c.id === draft.toClassId);
  // Soi UX CSKH dòng 29 (mig 1055): xem trước «Giữ X giờ, nghỉ N buổi dd/mm–dd/mm» khi đủ ghi danh và hai ngày.
  const holdArgs = type === 'BAO_LUU' ? holdPreviewArgs(draft, hold) : null;
  const holdPreview = useHoldPreview(holdArgs, open);

  const feeOrders = useFeeTransferOrders(draft.enrollmentId, open && type === 'CHUYEN_PHI');
  const feePreview = useFeeTransferPreview(
    draft.enrollmentId,
    draft.orderId,
    open && type === 'CHUYEN_PHI',
  );

  const submit = (send: boolean) => {
    setShow(true);
    if (Object.keys(validateBusinessDraft(type, draft, hasStudent)).length > 0) {
      // Soi UX CSKH dòng 31: nút giữ sáng; bấm khi còn ô lỗi thì đưa con trỏ tới ô lỗi đầu tiên trong hộp.
      requestAnimationFrame(() => {
        const first = document.querySelector<HTMLElement>('[role="dialog"] [aria-invalid="true"]');
        first?.scrollIntoView({ block: 'center' });
        first?.focus();
      });
      return;
    }
    onCreate(draft.reason.trim(), buildBusinessPayload(type, draft, hold?.id ?? null), send);
  };

  return (
    <FormDialog
      open={open}
      onOpenChange={(o) => {
        if (o) {
          setDraft(EMPTY_BUSINESS_DRAFT);
          setShow(false);
        }
        onOpenChange(o);
      }}
      title={`Tạo phiếu ${TASK_TYPE_LABEL[type] ?? type}`}
      subtitle={ticketCode}
      confirmLabel="Tạo và gửi duyệt"
      secondaryLabel="Lưu nháp"
      onSecondary={() => submit(false)}
      canSubmit
      busy={busy || options.isLoading}
      error={error ?? (options.error ? 'Không tải được dữ liệu biểu mẫu. Thử lại sau.' : null)}
      onSubmit={() => submit(true)}
    >
      {type === 'BAO_LUU' && (
        <Field label="Hình thức">
          {(f) => (
            <OptionalSelect
              label="Hình thức"
              value={draft.holdMode}
              onChange={(v) => set({ holdMode: v as HoldMode, enrollmentId: '' })}
              options={HOLD_MODES.map((m) => ({ value: m.value, label: m.label }))}
              placeholder="Chọn hình thức"
              {...f}
            />
          )}
        </Field>
      )}
      <Field label="Ghi danh" required>
        {(f) => (
          <OptionalSelect
            label="Ghi danh"
            value={draft.enrollmentId}
            onChange={(v) =>
              set({
                enrollmentId: v,
                toClassId: '',
                startDate: '',
                // Mig 990: bảo lưu theo dữ liệu cũ thì điền sẵn ngày bắt đầu cũ.
                ...(legacyHold.data?.get(v) && { holdStart: legacyHold.data.get(v) ?? '' }),
              })
            }
            options={enrollmentChoices.map((x) => ({
              value: x.id,
              label: `${x.code}${x.class_code ? ` · ${x.class_code}` : ''}`,
            }))}
            placeholder="Chọn ghi danh"
            invalid={errors.enrollmentId !== undefined}
            {...f}
          />
        )}
      </Field>
      {errors.enrollmentId && (
        <p className="text-caption text-on-danger-subtle">{errors.enrollmentId}</p>
      )}
      {hold && (
        <p className="text-caption text-fg-muted">
          Bảo lưu đang chạy từ {formatDate(hold.start_date)} đến {formatDate(hold.end_date)}. Gia
          hạn nối tiếp từ ngày {formatDate(hold.end_date)}.
        </p>
      )}
      {enrollment && (
        <p className="text-caption text-fg-muted">
          Giờ còn lại: {formatNumber(enrollment.remaining_hours)} giờ
          {type === 'CHUYEN_LOP' &&
            ' · Chuyển lớp không đổi số giờ, giờ đã mua đi theo ghi danh sang lớp mới.'}
        </p>
      )}
      <Field label="Nhóm lý do" required>
        {(f) => (
          <OptionalSelect
            label="Lý do (danh mục)"
            value={draft.reasonCode}
            onChange={(v) => set({ reasonCode: v })}
            options={reasons.map((r) => ({ value: r.code, label: r.name }))}
            placeholder="Chọn lý do"
            invalid={errors.reasonCode !== undefined}
            {...f}
          />
        )}
      </Field>
      {errors.reasonCode && (
        <p className="text-caption text-on-danger-subtle">{errors.reasonCode}</p>
      )}
      {type === 'HOAN_PHI' ? (
        <>
          <Field label="Hình thức hoàn" required>
            {(f) => (
              <OptionalSelect
                label="Hình thức hoàn"
                value={draft.refundKind}
                onChange={(v) => set({ refundKind: v as RefundKind, refundHours: '' })}
                options={REFUND_KINDS.map((k) => ({ value: k.value, label: k.label }))}
                placeholder="Chọn hình thức hoàn"
                invalid={errors.refundKind !== undefined}
                {...f}
              />
            )}
          </Field>
          {errors.refundKind && (
            <p className="text-caption text-on-danger-subtle">{errors.refundKind}</p>
          )}
          {draft.refundKind === 'MOT_PHAN' && (
            <TextField
              label="Số giờ hoàn"
              required
              inputMode="decimal"
              value={draft.refundHours}
              error={errors.refundHours ?? null}
              onChange={(e) => set({ refundHours: e.target.value })}
            />
          )}
          <p className="text-caption text-fg-muted">
            Hoàn toàn bộ: hoàn theo giá gốc, trừ giờ đã học và phí xử lý; giờ tặng không hoàn. Hoàn
            một phần: số giờ hoàn × giá sau ưu đãi, trừ phí xử lý. Số tiền do máy chủ tính và chụp
            lại lúc thực hiện. Hoàn xong sinh phiếu chi.
          </p>
          {/* Soi UX CSKH dòng 36 (mig 1043): số tiền dự kiến ngay khi chọn đủ ghi danh, loại, giờ hoàn. */}
          <RefundDraftPreview ticketId={ticketId} draft={draft} />
        </>
      ) : type === 'CHUYEN_PHI' ? (
        <>
          <Field label="Kiểu chuyển" required>
            {(f) => (
              <OptionalSelect
                label="Kiểu chuyển"
                value={draft.kindCode}
                onChange={(v) => set({ kindCode: v })}
                options={FEE_TRANSFER_KINDS.map((k) => ({ value: k.value, label: k.label }))}
                placeholder="Chọn kiểu chuyển"
                invalid={errors.kindCode !== undefined}
                {...f}
              />
            )}
          </Field>
          {errors.kindCode && (
            <p className="text-caption text-on-danger-subtle">{errors.kindCode}</p>
          )}
          <Field label="Đơn nhận (tham khảo)">
            {(f) => (
              <OptionalSelect
                label="Đơn nhận (tham khảo)"
                value={draft.orderId}
                onChange={(v) => set({ orderId: v })}
                options={(feeOrders.data ?? []).map((o) => ({
                  value: o.id,
                  label: `${o.code} · ${formatMoney(o.total_amount)}`,
                }))}
                placeholder="Chọn đơn nhận"
                disabled={draft.enrollmentId === ''}
                {...f}
              />
            )}
          </Field>
          {feePreview.error && (
            <p className="text-caption text-on-danger-subtle">{feePreview.error.message}</p>
          )}
          {feePreview.data && <FeeTransferTable preview={feePreview.data} />}
          <p className="text-caption text-fg-muted">
            Chuyển phí: ghi danh cũ dừng; giờ mua còn lại × giá sau ưu đãi giữ thành số dư khách
            hàng, không trừ phí, không tự hoàn tiền; giờ tặng còn lại bị huỷ. Bảng trên chỉ tham
            khảo, số dư chưa trừ vào đơn nhận; tính lại khi thực hiện phiếu.
          </p>
        </>
      ) : type === 'DUNG_HOC' ? (
        <>
          <TextField
            label="Ngày dừng"
            required
            type="date"
            value={draft.stopDate}
            error={errors.stopDate ?? null}
            onChange={(e) => set({ stopDate: e.target.value })}
          />
          <Field label="Xử lý tiền còn lại" required>
            {(f) => (
              <OptionalSelect
                label="Xử lý tiền còn lại"
                value={draft.moneyMode}
                onChange={(v) => set({ moneyMode: v as MoneyMode })}
                options={MONEY_MODES.map((m) => ({ value: m.value, label: m.label }))}
                placeholder="Chọn cách xử lý"
                invalid={errors.moneyMode !== undefined}
                {...f}
              />
            )}
          </Field>
          {errors.moneyMode && (
            <p className="text-caption text-on-danger-subtle">{errors.moneyMode}</p>
          )}
          <p className="text-caption text-fg-muted">
            Dừng học đóng ghi danh; giờ tặng còn lại bị huỷ. Hoàn tiền: hoàn phí toàn bộ theo giá
            gốc, trừ phí xử lý. Giữ số dư: giờ mua còn lại × giá sau ưu đãi, không trừ phí. Ngày
            dừng chỉ ghi nhận, không đổi cách tính giờ.
          </p>
        </>
      ) : type === 'BAO_LUU' && draft.holdMode === 'TIEP_TUC' ? (
        <p className="text-caption text-fg-muted">
          Khi thực hiện, bảo lưu kết thúc và học sinh về hàng chờ xếp lớp, giữ nguyên số giờ còn
          lại. CSKH xếp lớp như thường; học sinh vào danh sách buổi sau khi được xếp lớp.
        </p>
      ) : type === 'BAO_LUU' ? (
        <>
          {draft.holdMode === 'MOI' && (
            <TextField
              label="Ngày bắt đầu"
              required
              type="date"
              value={draft.holdStart}
              error={errors.holdStart ?? null}
              onChange={(e) => set({ holdStart: e.target.value })}
            />
          )}
          <TextField
            label={draft.holdMode === 'GIA_HAN' ? 'Ngày học lại mới' : 'Ngày học lại'}
            required
            type="date"
            value={draft.holdReturn}
            error={errors.holdReturn ?? null}
            onChange={(e) => set({ holdReturn: e.target.value })}
          />
          {holdArgs && (
            <p className="text-caption" aria-live="polite">
              {holdPreview.isPending
                ? 'Đang tính giờ giữ và buổi nghỉ…'
                : holdPreview.data
                  ? holdPreviewText(holdPreview.data, holdArgs.ret)
                  : 'Chưa tính được giờ giữ và buổi nghỉ.'}
            </p>
          )}
          {draft.holdMode === 'MOI' && legacyStart !== undefined && (
            <p className="text-caption text-fg-muted">
              {legacyStart
                ? `Em đang bảo lưu theo dữ liệu cũ từ ${formatDate(legacyStart)}: ngày bắt đầu đã điền sẵn ngày này, nhập ngày học lại.`
                : 'Em đang bảo lưu theo dữ liệu cũ, chưa có ngày: nhập ngày bắt đầu (không sau hôm nay) và ngày học lại.'}
            </p>
          )}
          <p className="text-caption text-fg-muted">
            Bảo lưu từ ngày bắt đầu tới trước ngày học lại; ngày bắt đầu lùi được về trước hôm nay
            nhưng không trước buổi gần nhất em có mặt. Giờ đã trừ trong khoảng lùi không tự hoàn,
            người duyệt xem và xử lý.
          </p>
        </>
      ) : (
        <>
          <Field label="Loại chuyển" required>
            {(f) => (
              <OptionalSelect
                label="Loại chuyển"
                value={draft.kindCode}
                onChange={(v) => set({ kindCode: v })}
                options={TRANSFER_KINDS.map((k) => ({ value: k.value, label: k.label }))}
                placeholder="Chọn loại chuyển"
                invalid={errors.kindCode !== undefined}
                {...f}
              />
            )}
          </Field>
          {errors.kindCode && (
            <p className="text-caption text-on-danger-subtle">{errors.kindCode}</p>
          )}
          {draft.kindCode === TRANSFER_BRANCH_KIND ? (
            <>
              <Field label="Cơ sở mới" required>
                {(f) => (
                  <OptionalSelect
                    label="Cơ sở mới"
                    value={draft.destBranchId}
                    onChange={(v) => set({ destBranchId: v })}
                    options={(branches.data ?? [])
                      .filter((b) => b.id !== ticketBranchId)
                      .map((b) => ({ value: b.id, label: `${b.code} ${b.name}` }))}
                    placeholder="Chọn cơ sở"
                    invalid={errors.destBranchId !== undefined}
                    {...f}
                  />
                )}
              </Field>
              {errors.destBranchId && (
                <p className="text-caption text-on-danger-subtle">{errors.destBranchId}</p>
              )}
              <p className="text-caption text-fg-muted">
                Chuyển cơ sở giữ nguyên số giờ. Trưởng cơ sở mới chọn lớp mới và buổi bắt đầu ở bước
                duyệt của họ.
              </p>
            </>
          ) : (
            <>
              <Field label="Lớp mới" required>
                {(f) => (
                  <OptionalSelect
                    label="Lớp mới"
                    value={draft.toClassId}
                    onChange={(v) => set({ toClassId: v, startDate: '' })}
                    options={classes.map((c) => ({ value: c.id, label: classOptionLabel(c) }))}
                    placeholder="Chọn lớp"
                    disabled={draft.enrollmentId === ''}
                    invalid={errors.toClassId !== undefined}
                    {...f}
                  />
                )}
              </Field>
              {errors.toClassId && (
                <p className="text-caption text-on-danger-subtle">{errors.toClassId}</p>
              )}
              <Field label="Hiệu lực từ buổi" required>
                {(f) => (
                  <OptionalSelect
                    label="Hiệu lực từ buổi"
                    value={draft.startDate}
                    onChange={(v) => set({ startDate: v })}
                    options={(newClass?.upcoming ?? []).map((u) => ({
                      value: u.date,
                      label: `Buổi ${u.session_no} · ${formatDate(u.date)}`,
                    }))}
                    placeholder="Chọn buổi"
                    disabled={newClass === undefined}
                    invalid={errors.startDate !== undefined}
                    {...f}
                  />
                )}
              </Field>
              {errors.startDate && (
                <p className="text-caption text-on-danger-subtle">{errors.startDate}</p>
              )}
            </>
          )}
        </>
      )}
      <TextAreaField
        label="Lý do"
        required
        value={draft.reason}
        error={errors.reason ?? null}
        onChange={(e) => set({ reason: e.target.value })}
      />
      <TaskRouteNote
        ticketId={ticketId}
        destBranchId={
          type === 'CHUYEN_LOP' && draft.kindCode === TRANSFER_BRANCH_KIND ? draft.destBranchId : ''
        }
        open={open}
      />
      <p className="text-caption text-fg-muted">
        «Tạo và gửi duyệt» đưa phiếu vào Chờ duyệt ngay; «Lưu nháp» giữ ở bước Nháp, gửi duyệt sau ở
        màn Phiếu nghiệp vụ.
      </p>
    </FormDialog>
  );
}
