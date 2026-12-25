// BH-05 Đơn hàng (bản ghi), phần XEM (UI-O2a): khuôn K06 nối get_order. Xem đơn ở mọi tình trạng: đầu bản ghi, thanh tình trạng, các nút
// theo khung, tab Dòng đơn (lưới K06c chỉ đọc), Thanh toán (lịch đóng tiền), Ghi danh (làm ở phân hệ sau), Ghi chú và hoạt động.
// UI-O2b: nút Trình duyệt (Nháp) và mục Huỷ đơn (R-TIEN-38, hộp K08 có lý do từ danh mục); Duyệt, Từ chối (UI-O2c) và sửa Nháp (UI-O3) có ở
// các PR sau. Giao diện KHÔNG tính tiền (R-TIEN-13): mọi con số do get_order trả. Đọc không bị chặn khi tắt Bán hàng (Đ181); Trình, Huỷ cần
// Bán hàng đang bật (Đ173), máy chủ kiểm lại. Điện thoại: sửa và trình Nháp được (B-27-09), ẩn Huỷ (Đ248).
import { useState } from 'react';
import { Link, Navigate, useNavigate, useParams } from 'react-router';
import type { FieldFormat } from '../../features/chatter/entries';
import { RecordChatter } from '../../features/chatter/RecordChatter';
import { useNavigateFrom } from '../../layout/crumbTrail';
import { useCrumbTail } from '../../layout/CrumbTail';
import { useAuth } from '../../lib/auth/authContext';
import { HmtError, errorOf, useDb, useIntSetting } from '../../lib/db';
import { formatDate, formatMoney, formatNumber } from '../../lib/format';
import { vnDayBounds } from '../../lib/vnDay';
import { useAccess } from '../../nav/AccessContext';
import { DetailField, RecordDetail } from '../../record/Detail';
import { Button } from '../../ui/Button';
import { Table, Tag, type TagTone } from '../../ui/Data';
import { LineTable, type LineColumn } from '../../ui/LineTable';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { depositWarning } from './depositWarning';
import { ReassignApproverDialog } from '../../features/approver-reassign/ReassignApproverDialog';
import { useReassignState } from '../../features/approver-reassign/useReassign';
import { ConfirmDialog, ReasonDialog } from '../../ui/Dialogs';
import { Select, Tabs, type MenuItem } from '../../ui/Overlays';
import type { StageStep } from '../../ui/Stage';
import { useToast } from '../../ui/toastContext';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { quantityText } from '../bao-gia/quoteRecord';
import { studentPath } from '../khach-hang/custConfig';
import { incompleteStudents } from './incompleteStudents';
import { percentText } from '../bao-gia/quotePreview';
import { percentChipText } from '../bao-gia/quoteRecord';
import { formatPhone } from '../lead/leadFormat';
import { useLeadCatalogs } from '../lead/useCatalogs';
import {
  approverLine,
  approvingOwnOrder,
  submittedNote,
  waitingApproverName,
  submitBlockOf,
  canCancelOrder,
  canSubmitOrder,
  editedSinceRejection,
  errorLineNumbers,
  lastRejection,
  orderSteps,
  orderTrail,
} from './orderRecord';
import type { OrderInstallment, OrderLine, OrderRecord } from './orderTypes';
import {
  cancelOrder,
  editOrder,
  setOrderDeposit,
  submitOrder,
  isOrderId,
  useOrder,
  useOrderEditOptions,
  useOrderIdByCode,
  useRefreshOrder,
} from './useOrderData';
import { OrderEditLines } from './OrderEditLines';
import { PayLaterDialog } from './PayLaterDialog';
import { useOrderPayLater } from './usePayLater';
import { UseBalanceDialog } from './UseBalanceDialog';
import { QuoteLineEditor } from '../bao-gia/QuoteLineEditor';
import { flexibleLimitIssues, type EditRow, type RowIssue } from '../bao-gia/quoteEdit';
import { orderEventEntries, reasonLine } from './orderEventEntries';
import {
  type LineDraft,
  type OrderDraft,
  addedRowsError,
  flexibleLimitError,
  allRemoved,
  buildEdits,
  draftOf,
  hasChanges,
  lineError,
} from './orderEdit';
import { ApproveOrderDialog, RejectOrderDialog } from './OrderApproveDialogs';
import { DepositFields } from './DepositFields';
import {
  NO_PICK,
  currentDeposit,
  depositAmountError,
  depositDaysError,
  depositTermOf,
  isEmptyPick,
  pickOf,
  samePick,
  type DepositPick,
} from './orderDeposit';
import { giftValueText } from '../bao-gia/quoteRecord';
import {
  capPercentText,
  orderCapText,
  overCapLines,
  roundOne,
  totalPercentText,
} from './orderApprove';
import { CreateReceiptDialog } from '../phieu-thu/CreateReceiptDialog';
import { suggestedReceiptAmount } from '../phieu-thu/suggestedAmount';
import { ChooseClassDialog, type ChooseClassTarget } from '../ghi-danh/ChooseClassDialog';
import { orderEnrollmentSmartItem, useOrderEnrollments } from '../ghi-danh/orderEnrollments';
import { setOrderLineClass, useOrderLineClasses } from '../ghi-danh/useEnrollmentData';
import { mergeLineClasses, type PendingClass, renumberPending } from './pendingClasses';
import { useOrderPayment, useReceiptPage } from '../phieu-thu/useReceiptData';
import { termLabel } from '../dieu-khoan/termLogic';
import { FromLink } from '../../layout/FromLink';
import { maCuHienThi } from '../../lib/maCu';

const ORDER_CHANGE_FORMAT = { labels: {} } satisfies FieldFormat;

const STATUS_TONE: Record<string, TagTone> = {
  NHAP: 'neutral',
  DA_TRINH: 'info',
  DA_DUYET: 'success',
  HUY: 'neutral',
};

/** Tên cột (get_order → nhật ký) hiện cho người dùng trong lịch sử thay đổi. */
export function OrderRecordPage() {
  const { id } = useParams<{ id: string }>();
  const query = useOrder(id);
  // Gõ mã đơn (DH-…) trên địa chỉ: tra mã thành id rồi chuyển sang địa chỉ chuẩn; không thấy thì rơi xuống «Không tìm thấy đơn hàng».
  const byCode = id !== undefined && !isOrderId(id);
  const resolved = useOrderIdByCode(id);
  if (byCode && resolved.isPending) return <Spinner label="Đang tìm đơn hàng…" />;
  if (byCode && resolved.data) return <Navigate to={`/crm/don-hang/${resolved.data}`} replace />;
  if (query.isPending) return <Spinner label="Đang tải đơn hàng…" />;
  if (query.isError) {
    const error = query.error;
    const forbidden = error instanceof HmtError && error.code === 'HMT_KHONG_CO_QUYEN';
    const missing = error instanceof HmtError && error.code === 'HMT_KHONG_TIM_THAY';
    return (
      <StateView
        kind={forbidden ? 'forbidden' : missing ? 'not-found' : 'error'}
        title={
          forbidden
            ? 'Bạn không có quyền xem đơn hàng này'
            : missing
              ? 'Không tìm thấy đơn hàng'
              : 'Không tải được đơn hàng'
        }
        actions={
          <>
            {/* duong-dan-menu: không tải được bản ghi, về danh sách chung */}
            <Link to="/crm/don-hang" className="font-medium text-link hover:underline">
              Về danh sách Đơn hàng
            </Link>
            {!forbidden && !missing && (
              <Button onClick={() => void query.refetch()}>Thử lại</Button>
            )}
          </>
        }
      >
        {errorOf(error).message}
      </StateView>
    );
  }
  return <OrderView key={query.data.id} record={query.data} />;
}

function OrderView({ record }: { record: OrderRecord }) {
  const openFrom = useNavigateFrom();
  const navigate = useNavigate();
  // Cơ hội, Phụ huynh mở từ đơn: đường dẫn luôn giữ Bán hàng / Đơn hàng / mã đơn.
  const relatedState = { from: orderTrail(record) };
  const openRelated = (to: string) => void navigate(to, { state: relatedState });
  const [tab, setTab] = useState('lines');
  const access = useAccess();
  const enrollments = useOrderEnrollments(record.id, access.can('ENROLLMENT', 'XEM'));
  const catalogs = useLeadCatalogs();
  const supabase = useDb();
  const { claims } = useAuth();
  const toast = useToast();
  const refresh = useRefreshOrder(record.id);
  // BH-08: mã lớp và ngày vào lớp của từng dòng; hộp Chọn lớp mở từ bảng Sửa.
  const lineClassQuery = useOrderLineClasses(record.id);
  const [classTarget, setClassTarget] = useState<ChooseClassTarget | null>(null);
  // Hộp đang mở cho dòng mới thêm (chưa có số dòng): giữ khoá của dòng; null là dòng đã có.
  const [addedIssues, setAddedIssues] = useState<RowIssue[]>([]);
  // Khung BH-08: lớp chọn trong lúc Sửa đơn chỉ nằm ở bản đang sửa (null = bỏ chọn lớp), lưu khi bấm Lưu đơn; huỷ Sửa thì bỏ.
  const [pendingClasses, setPendingClasses] = useState<Record<number, PendingClass>>({});
  const lineClasses = mergeLineClasses(lineClassQuery.data ?? [], pendingClasses);
  const phone = useMedia(NARROW_TABLE);
  const [submitting, setSubmitting] = useState(false);
  const [submitError, setSubmitError] = useState<{ message: string; retry: boolean } | null>(null);
  const [cancelOpen, setCancelOpen] = useState(false);
  const [receiptOpen, setReceiptOpen] = useState(false);
  const [payLaterOpen, setPayLaterOpen] = useState(false);
  const [approveOpen, setApproveOpen] = useState(false);
  const [rejectOpen, setRejectOpen] = useState(false);
  const [reassignOpen, setReassignOpen] = useState(false);
  // R-V2-44: Admin thấy «Chuyển người duyệt» khi đơn chờ quản lý (route QUAN_LY) và máy chủ báo người đã chốt không duyệt được.
  const reassign = useReassignState(
    'DON',
    record.id,
    Boolean(claims?.roles.includes('ADMIN')) &&
      record.status_code === 'DA_TRINH' &&
      record.approval_route === 'QUAN_LY',
  );
  const [editing, setEditing] = useState(false);
  const [saving, setSaving] = useState(false);
  const [editError, setEditError] = useState<string | null>(null);
  const [classSaveError, setClassSaveError] = useState<string | null>(null);
  const [draft, setDraft] = useState<OrderDraft | null>(null);
  const [confirmUnedited, setConfirmUnedited] = useState(false);
  // Đọc cả khi xem: cần biết điều khoản của đơn có phải loại cọc để hiện tiền cọc, hạn phần còn lại.
  const editOptions = useOrderEditOptions(true);
  const cap = useIntSetting('discount_total_cap_percent');
  const depositMin = useIntSetting('deposit_min_amount'); // tiền cọc tối thiểu để sinh ghi danh (R-GD-01)
  const paymentQuery = useOrderPayment(record.status_code === 'DA_DUYET' ? record.id : undefined);
  const receiptsQuery = useReceiptPage({ order_id: record.id }, 'created_desc', 0, 1);
  const receiptCount = receiptsQuery.data?.total ?? 0;
  const onlyReceiptId = receiptCount === 1 ? (receiptsQuery.data?.rows[0]?.id ?? null) : null;
  // Đơn đã chuyển phí: không còn phải thu, không nhận thêm tiền (máy chủ chặn lại).
  const feeTransferred = Boolean(record.fee_transferred_at);
  // Đơn đầu kỳ (migration 814): không thu tiền, không huỷ; máy chủ chặn lại.
  const isOpening = Boolean(record.is_opening);
  const canCreateReceipt =
    access.can('RECEIPT', 'TAO') &&
    access.featureOn('BAN_HANG') &&
    !phone &&
    !feeTransferred &&
    !isOpening;
  // BH-09 (R-GD-12): quản lý cơ sở (Đơn hàng · Duyệt) bật hoặc tắt «cho học trước» trên đơn đã duyệt; bật chỉ khi chưa thu tiền. Máy chủ kiểm lại, cờ tham số tắt mặc định.
  const payLaterQuery = useOrderPayLater(record.status_code === 'DA_DUYET' ? record.id : undefined);
  const payLaterOn = payLaterQuery.data === true;
  const canPayLater =
    record.status_code === 'DA_DUYET' &&
    access.can('SALES_ORDER', 'DUYET') &&
    access.featureOn('BAN_HANG') &&
    !phone &&
    !feeTransferred &&
    !isOpening &&
    (payLaterOn || (paymentQuery.data !== undefined && paymentQuery.data.paid === 0));
  // TC-16: Kế toán (Kế toán · Duyệt; Admin không có, R-HT-01) cấn số dư của phụ huynh vào đơn Đã duyệt còn thu. Máy chủ kiểm quyền, cờ, số tiền.
  const [balanceOpen, setBalanceOpen] = useState(false);
  const orderRemaining = paymentQuery.data?.remaining ?? 0;
  const canUseBalance =
    record.status_code === 'DA_DUYET' &&
    access.can('ACCOUNTING', 'DUYET') &&
    !phone &&
    !feeTransferred &&
    !isOpening &&
    orderRemaining > 0;
  const [cancelBusy, setCancelBusy] = useState(false);
  const [cancelError, setCancelError] = useState<string | null>(null);
  useCrumbTail(record.code);

  const statusName = (code: string) => catalogs.name('ORDER_STATUS', code) ?? code;
  const modeName = (code: string) => catalogs.name('STUDY_MODE', code) ?? code;
  const branchName =
    access.teachingBranches.find((b) => b.code === record.branch_code)?.name ?? undefined;
  const rejection = lastRejection(record);
  // Q-77: MỘT dòng cạnh nút Trình thay cho hai khối cũ; bị chặn thì nút mờ.
  const approverText = approverLine(record, (claims?.userId ?? '') === record.created_by);
  const ownSubmittedNote = submittedNote(record, claims?.userId);
  const submitBlocked = submitBlockOf(record) !== null;
  // Dòng thời gian bên phải (Q-48, Q-51): sự kiện của đơn, mỗi lần lưu một mục.
  const eventEntries = orderEventEntries(record.events, catalogs.name);
  const steps: StageStep[] = orderSteps(record).map((code) => ({ code, label: statusName(code) }));

  // Quyền đọc từ ma trận quyền (không viết cứng vai trò); công tắc Bán hàng kiểm ở đây, máy chủ kiểm lại (Đ173).
  const featureOn = access.featureOn('BAN_HANG');
  const canSubmit = canSubmitOrder(record, {
    edit: access.can('SALES_ORDER', 'SUA'),
    featureOn,
  });
  const canCancel =
    !isOpening &&
    canCancelOrder(record, {
      userId: claims?.userId ?? '',
      canCancel: access.can('SALES_ORDER', 'HUY'),
      featureOn,
      // Người duyệt thay khi vắng (Admin): máy chủ chốt, ở đây chỉ đoán theo quyền Quản trị để hiện mục.
      approvesInstead: access.can('ADMIN', 'XEM'),
      phone,
    });
  // Canvas BH05_huy_chan: đơn đã có phiếu thu hoặc còn ghi danh (cho học trước) thì «Huỷ đơn» mờ, nêu lý do và mời tạo ticket hoàn tiền (CS-05).
  const cancelBlock = record.cancel_block ?? null;
  const cancelBlockedText =
    cancelBlock === 'GHI_DANH'
      ? 'Đã bật cho học trước và học sinh đã học buổi: đi qua ticket hoàn tiền.'
      : cancelBlock === 'PHIEU_THU'
        ? 'Đơn đã có phiếu thu: đi qua ticket hoàn tiền.'
        : undefined;
  const canCreateRefundTicket = access.can('TICKET', 'TAO') && !phone;
  const cancelMenuItems: MenuItem[] = canCancel
    ? cancelBlockedText
      ? [
          {
            kind: 'action',
            label: 'Huỷ đơn',
            unavailable: cancelBlockedText,
            onSelect: () => undefined,
          },
          ...(canCreateRefundTicket
            ? [
                {
                  kind: 'action' as const,
                  label: 'Tạo ticket hoàn tiền',
                  onSelect: () =>
                    openFrom(
                      `/crm/ticket/moi?phu-huynh=${record.parent_id}&ma=${encodeURIComponent(record.parent_code)}&nhom=HOAN_TIEN`,
                    ),
                },
              ]
            : []),
        ]
      : [
          {
            kind: 'action',
            label: 'Huỷ đơn',
            onSelect: () => {
              setCancelError(null);
              setCancelOpen(true);
            },
          },
        ]
    : [];
  // BH-12: «In» đứng đầu như báo giá, in ở mọi tình trạng. TC-16: mục «Dùng số dư» đứng trước các mục huỷ đơn.
  const menuItems: MenuItem[] = [
    { kind: 'action', label: 'In', onSelect: () => openFrom(`/crm/don-hang/${record.id}/in`) },
    ...(canUseBalance
      ? [{ kind: 'action' as const, label: 'Dùng số dư', onSelect: () => setBalanceOpen(true) }]
      : []),
    ...cancelMenuItems,
  ];
  const errorLines = submitError ? errorLineNumbers(submitError.message) : [];

  // Đơn Nháp sửa được khi người xem có quyền Sửa (can_submit cùng điều kiện quyền, trạng thái, công tắc), cả trên điện thoại (B-27-09).
  const canEdit = record.status_code === 'NHAP' && record.can_submit;
  const fixedPolicyIds = new Set(
    (editOptions.data?.policies ?? []).filter((p) => p.fixed_value).map((p) => p.id),
  );
  const initialTermId =
    (editOptions.data?.terms ?? []).find((t) => t.name === record.payment_term_name)?.id ?? '';
  // Tiền cọc, hạn phần còn lại riêng (migration 780). pickDraft null = chưa đụng tới ô nào.
  const terms = editOptions.data?.terms ?? [];
  const shownTermId = editing && draft ? draft.termId : initialTermId;
  const depositTerm = depositTermOf(terms, shownTermId);
  const initialPick = pickOf(record.installments, depositTermOf(terms, initialTermId));
  const [pickDraft, setPickDraft] = useState<DepositPick | null>(null);
  const basePick = shownTermId === initialTermId ? initialPick : NO_PICK;
  const pick = depositTerm ? (pickDraft ?? basePick) : NO_PICK;
  const depositInvalid =
    depositTerm !== null &&
    (depositAmountError(pick.amount, depositMin) !== null ||
      depositDaysError(pick.days, depositTerm) !== null);
  const depositChanged = editing && !samePick(pick, basePick);
  const shownDeposit = depositTermOf(terms, initialTermId)
    ? currentDeposit(record.installments)
    : null;
  const todayKey = vnDayBounds().dateKey; // Ngày hôm nay theo giờ Việt Nam (R-HT-07), không theo UTC hay múi giờ máy
  const edited = editedSinceRejection(record);

  function startEdit() {
    setEditError(null);
    setClassSaveError(null);
    // Dải đỏ «Chưa trình được» là lỗi của lần trình trước; sửa đơn là để khắc phục nó nên bỏ dải khi bắt đầu sửa (T2-04).
    setSubmitError(null);
    setDraft(draftOf(record, initialTermId, fixedPolicyIds));
    setPickDraft(null);
    setEditing(true);
    setTab('lines');
  }
  const patchLine = (lineNo: number, patch: Partial<LineDraft>) =>
    setDraft((prev) =>
      prev
        ? { ...prev, lines: { ...prev.lines, [lineNo]: { ...prev.lines[lineNo]!, ...patch } } }
        : prev,
    );
  const setAddedRows = (rows: EditRow[]) =>
    setDraft((prev) => (prev ? { ...prev, added: rows } : prev));
  // Vượt hạn mức Ưu đãi linh hoạt: nút Lưu mờ (Q-151), chữ đỏ ở chip của dòng.
  const limitBlocked =
    draft !== null &&
    (Object.values(draft.lines).some(
      (l) =>
        !l.removed && flexibleLimitError(l.discounts, editOptions.data?.policies ?? []) !== null,
    ) ||
      flexibleLimitIssues(draft.added, editOptions.data?.policies ?? []).length > 0);
  const draftInvalid =
    draft !== null &&
    (Object.values(draft.lines).some((l) => lineError(l) !== null) ||
      addedRowsError(draft.added) !== null ||
      limitBlocked ||
      depositInvalid ||
      allRemoved(draft));
  const classesChanged = Object.keys(pendingClasses).length > 0;
  const dirty =
    draft !== null &&
    (hasChanges(record.lines, draft, initialTermId, fixedPolicyIds) ||
      classesChanged ||
      depositChanged);

  async function saveEdit() {
    if (!draft || saving || draftInvalid) return;
    setSaving(true);
    setEditError(null);
    let linesSaved = false;
    let restoreFailed = false;
    try {
      const edits = buildEdits(record.lines, draft, fixedPolicyIds);
      const termChanged = draft.termId !== initialTermId && draft.termId !== '';
      // Đổi điều khoản thì máy chủ tự bỏ số riêng cũ.
      const beforePick = termChanged ? NO_PICK : initialPick;
      const pickChanged = !samePick(pick, beforePick);
      if (edits.length === 0 && !termChanged && !classesChanged && !pickChanged) {
        setEditing(false);
        return;
      }
      // Bỏ số riêng cũ TRƯỚC khi lưu dòng: nếu không, tổng mới thấp hơn cọc cũ sẽ bị máy chủ chặn.
      const cleared = pickChanged && !isEmptyPick(beforePick);
      if (cleared) await setOrderDeposit(supabase, record.id, null, null);
      if (edits.length > 0 || termChanged) {
        try {
          await editOrder(supabase, record.id, edits, termChanged ? draft.termId : null);
        } catch (e) {
          // Dòng không lưu được thì trả lại số riêng vừa bỏ. Trả lại cũng lỗi thì số riêng đã mất: phải tải lại đơn và báo.
          if (cleared)
            await setOrderDeposit(supabase, record.id, beforePick.amount, beforePick.days).catch(
              () => {
                restoreFailed = true;
                linesSaved = true;
              },
            );
          throw e;
        }
        linesSaved = true;
      }
      if (cleared) linesSaved = true;
      if (pickChanged && !isEmptyPick(pick)) {
        await setOrderDeposit(supabase, record.id, pick.amount, pick.days);
        linesSaved = true;
      }
      // Lớp, ngày vào lớp của từng dòng (BH-08) lưu cùng lúc bấm Lưu đơn, sau khi dòng đơn đã lưu.
      const removed = new Set(
        edits.flatMap((e) => ('line_no' in e && e.remove ? [e.line_no] : [])),
      );
      const picks = renumberPending(
        pendingClasses,
        record.lines.map((l) => l.line_no),
        removed,
      );
      for (const [lineNo, pick] of Object.entries(picks)) {
        await setOrderLineClass(supabase, record.id, Number(lineNo), pick.classId, pick.date);
      }
      setPendingClasses({});
      void lineClassQuery.refetch();
      await refresh();
      // Đã lưu thay đổi (ví dụ chọn điều khoản thanh toán): lỗi trình cũ không còn đúng, bỏ dải đỏ.
      setSubmitError(null);
      setEditing(false);
      setDraft(null);
      toast({ title: 'Đã lưu đơn.' });
    } catch (e) {
      // Lỗi nghiệp vụ (HMT_*) hiện thẳng câu tiếng Việt của máy chủ, giữ nguyên bản đang sửa.
      if (!linesSaved) {
        setEditError(errorOf(e).message);
        return;
      }
      // Dòng đơn đã lưu, chỉ lớp lỗi: không giữ bản đang sửa, vì bấm Lưu lần nữa sẽ gửi lại các sửa dòng đã áp (thêm trùng, bỏ nhầm dòng).
      setClassSaveError(
        restoreFailed
          ? `${errorOf(e).message} Tiền cọc, hạn riêng cũ đã bị bỏ và chưa đặt lại được: lịch đóng tiền đang theo điều khoản.`
          : errorOf(e).message,
      );
      setPendingClasses({});
      void lineClassQuery.refetch();
      await refresh();
      setSubmitError(null);
      setEditing(false);
      setDraft(null);
    } finally {
      setSaving(false);
    }
  }

  // Q-29: đơn vừa bị từ chối mà chưa sửa gì thì hỏi lại trước khi trình; đã sửa hoặc chưa từng bị từ chối thì trình thẳng.
  function requestSubmit() {
    if (rejection && !edited) setConfirmUnedited(true);
    else void submit();
  }

  async function submit() {
    if (submitting) return;
    setSubmitting(true);
    setSubmitError(null);
    try {
      await submitOrder(supabase, record.id);
      await refresh();
      toast({ title: 'Đã trình đơn.' });
    } catch (e) {
      const error = errorOf(e);
      // Lỗi nghiệp vụ (HMT_*) hiện thẳng câu tiếng Việt, kèm dòng bị lỗi; lỗi mạng hoặc lỗi chung thì có nút Thử lại.
      setSubmitError({ message: error.message, retry: error.code === 'HMT_LOI' });
      setTab('lines');
    } finally {
      setSubmitting(false);
    }
  }

  const lineColumns: LineColumn<OrderLine>[] = [
    {
      key: 'student',
      header: 'Học sinh',
      cell: (l: OrderLine) =>
        l.student_name ? (
          <span className="flex flex-col">
            <span>
              {l.student_name}
              {l.student_birth_year ? ` · ${l.student_birth_year}` : ''}
            </span>
            {!l.student_complete && (
              <span className="text-caption text-on-warning-subtle">
                {l.student_birth_year ? 'thiếu họ tên' : 'thiếu năm sinh'}
              </span>
            )}
            {errorLines.includes(l.line_no) && (
              <span className="text-caption text-on-danger-subtle">
                {`Dòng ${l.line_no}: cần sửa, xem thông báo phía trên`}
              </span>
            )}
          </span>
        ) : (
          <span className="text-fg-muted">Chưa có học sinh</span>
        ),
    },
    {
      key: 'product',
      header: 'Sản phẩm',
      truncate: 'max-w-64',
      title: (l: OrderLine) => l.package_name,
      cell: (l: OrderLine) => l.package_name,
    },
    {
      key: 'mode',
      header: 'Hình thức',
      cell: (l: OrderLine) => (l.line_kind === 'GIFT' ? '—' : modeName(l.delivery_mode_code)),
    },
    // Lớp và ngày vào lớp (BH-08) hai cột riêng; chưa chọn thì "—" (ghi danh sẽ Chờ xếp lớp).
    {
      key: 'class',
      header: 'Lớp',
      cell: (l: OrderLine) => {
        const picked = lineClasses[l.line_no];
        return picked ? <span>{picked.class_code}</span> : <span className="text-fg-muted">—</span>;
      },
    },
    {
      key: 'class-date',
      header: 'Ngày vào lớp',
      cell: (l: OrderLine) => {
        const picked = lineClasses[l.line_no];
        return picked ? (
          <span className="tabular">{formatDate(picked.enrol_start_date)}</span>
        ) : (
          <span className="text-fg-muted">—</span>
        );
      },
    },
    {
      key: 'quantity',
      align: 'right',
      header: 'Số lượng',
      cell: (l: OrderLine) => <span className="tabular">{quantityText(l)}</span>,
    },
    {
      key: 'price',
      align: 'right',
      header: 'Đơn giá',
      cell: (l: OrderLine) => (
        <span className="tabular">
          {formatNumber(l.unit_price)}
          {giftValueText(l) !== '' && (
            <span className="block text-caption text-fg-muted">{giftValueText(l)}</span>
          )}
        </span>
      ),
    },
    {
      key: 'discount-type',
      header: 'Ưu đãi',
      // Chip một hàng (canvas BH05 xem): tên chính sách kèm mức đã áp; quà tặng ghi tên chính sách quà.
      cell: (l: OrderLine) => {
        const chips =
          l.line_kind === 'GIFT'
            ? [l.gift_policy_name ?? 'Quà tặng']
            : l.discounts.map((d) =>
                d.kind === 'GIFT_HOURS'
                  ? // Khung BH05_nhap_xem: chip giờ tặng ghi số giờ và % quy ra (máy chủ trả gift_percent): "Tên (2 giờ) 8,3%".
                    `${d.policy_name} (${percentText(d.applied_value)} giờ) ${percentText(roundOne(l.gift_percent))}%`
                  : percentChipText(d.policy_name, d.applied_value),
              );
        return chips.length === 0 ? (
          '—'
        ) : (
          <span className="flex items-center gap-1.5 whitespace-nowrap">
            {chips.map((c) => (
              <span key={c} className="rounded-tag bg-surface-subtle px-2 py-0.5 text-caption">
                {c}
              </span>
            ))}
          </span>
        );
      },
    },
    {
      key: 'discount',
      align: 'right',
      header: 'Tổng %',
      cell: (l: OrderLine) => {
        const text = totalPercentText(l);
        return text === '' ? '—' : text;
      },
    },
    {
      key: 'reduction',
      align: 'right',
      header: 'Giảm',
      cell: (l: OrderLine) => <span className="tabular">{formatNumber(l.discount_amount)}</span>,
    },
    {
      key: 'total',
      align: 'right',
      header: 'Thành tiền',
      cell: (l: OrderLine) => (
        <>
          <span className="tabular">{formatNumber(l.line_total)}</span>
          {l.opening_amount != null ? (
            <p className="text-caption text-fg-muted">
              Học phí còn dư đầu kỳ:{' '}
              <span className="tabular">{formatNumber(l.opening_amount)}</span>
            </p>
          ) : null}
        </>
      ),
    },
  ];

  const modeOptions = catalogs.options('STUDY_MODE');
  // Khung BH05_chip_vuot_tran, BH05_nhap_xem (Q-163): câu trần luôn hiện dưới bảng dòng ở cả Xem và Sửa; hộp vàng chỉ khi bản ĐÃ LƯU vượt trần
  // (Tổng % chỉ cập nhật khi Lưu, Q-157). N đọc từ tham số discount_total_cap_percent.
  const capNote = record.lines.some((l) => l.over_cap) ? (
    <Alert tone="warning">{orderCapText(cap)}</Alert>
  ) : (
    <p className="text-caption text-fg-muted">{orderCapText(cap)}</p>
  );
  const lines = (
    <div className="flex flex-col gap-3">
      {editing && draft && (
        <>
          {editError && (
            <Notice tone="danger" title="Chưa lưu được">
              {editError}
            </Notice>
          )}
          {record.quotation_code && (
            <Notice tone="warning">
              Đơn chuyển từ báo giá {record.quotation_code}: sửa số giờ, hình thức, ưu đãi, bỏ dòng,
              thêm dòng được. Lưu thì nhật ký ghi “Đơn đã sửa so với báo giá” kèm giá trị cũ, mới.
              Giá niêm yết giữ theo ngày của báo giá.
            </Notice>
          )}
          <OrderEditLines
            lines={record.lines}
            draft={draft}
            onChange={patchLine}
            policies={editOptions.data?.policies ?? []}
            modes={modeOptions}
            branchId={record.branch_id}
            today={todayKey}
            stale={dirty}
            lineClasses={lineClasses}
            onPickClass={(l) => {
              setClassTarget({
                orderId: record.id,
                lineNo: l.line_no,
                packageId: l.package_id,
                packageName: l.package_name,
                studentName: l.student_name ?? null,
                branchId: record.branch_id,
                deliveryModeCode: l.delivery_mode_code,
                current: lineClasses[l.line_no]
                  ? {
                      classId: lineClasses[l.line_no]?.class_id ?? '',
                      date: lineClasses[l.line_no]?.enrol_start_date ?? '',
                    }
                  : null,
              });
            }}
          />
          {record.opportunity_id && (
            <section className="flex min-w-0 flex-col gap-1">
              <h3 className="text-caption font-semibold tracking-wide text-fg-muted uppercase">
                Dòng thêm mới
              </h3>
              <QuoteLineEditor
                opportunityId={record.opportunity_id}
                rows={draft.added}
                onRowsChange={setAddedRows}
                issues={addedIssues}
                onIssuesChange={setAddedIssues}
                saveError={null}
                saving={saving}
                layout="tao"
                totalLabel="Tổng cộng dòng thêm mới"
                allowGift={false}
              />
              <p className="text-caption text-fg-muted">
                Chưa thấy học sinh? Thêm học sinh ở cơ hội. Lớp và ngày vào lớp chọn ở dòng sau khi
                Lưu.
              </p>
            </section>
          )}
          {capNote}
        </>
      )}
      {!(editing && draft) && (
        <LineTable<OrderLine>
          caption="Dòng đơn"
          scrollFocusable
          rows={record.lines}
          rowKey={(l) => l.id}
          columns={lineColumns}
          empty={<p className="px-4 py-6 text-center text-fg-muted">Đơn chưa có dòng nào.</p>}
        />
      )}
      {!(editing && draft) && capNote}
      <dl
        className={`ml-auto flex w-full max-w-sm flex-col gap-1 text-body ${editing && dirty ? 'opacity-50' : ''}`}
      >
        <TotalRow label="Tổng niêm yết" value={formatMoney(record.gross_total)} />
        <TotalRow
          label="Tổng ưu đãi"
          value={record.discount_total > 0 ? `− ${formatMoney(record.discount_total)}` : '0 đ'}
        />
        <TotalRow label="Thành tiền" value={formatMoney(record.total_amount)} strong />
        {/* Đ269: chưa có phiếu thu nên Đã thu, Còn phải thu hiện "—", không hiện 0. */}
        <TotalRow
          label="Đã thu"
          value={receiptCount > 0 && paymentQuery.data ? formatMoney(paymentQuery.data.paid) : '—'}
          muted={receiptCount === 0}
        />
        <TotalRow
          label="Còn phải thu"
          value={
            !feeTransferred && receiptCount > 0 && paymentQuery.data
              ? formatMoney(paymentQuery.data.remaining)
              : '—'
          }
          muted={feeTransferred || receiptCount === 0}
        />
      </dl>
    </div>
  );

  const payments = (
    <div className="flex flex-col gap-4">
      <section className="flex flex-col gap-1.5">
        <h3 className="text-caption font-semibold tracking-wide text-fg-muted uppercase">
          Lịch đóng tiền từng đợt (tự tính, chỉ đọc)
        </h3>
        {record.installments.length === 0 ? (
          <p className="text-fg-muted">
            Đơn chưa có lịch đóng tiền: chưa chọn điều khoản thanh toán hoặc đơn chưa có dòng.
          </p>
        ) : (
          <Table<OrderInstallment>
            caption="Lịch đóng tiền"
            rows={record.installments}
            rowKey={(i) => String(i.seq)}
            rowLabel={(i) => `Đợt ${i.seq}`}
            columns={[
              {
                key: 'seq',
                header: 'Đợt',
                cell: (i) => `Đợt ${i.seq}/${record.installments.length}`,
              },
              {
                key: 'due',
                header: 'Hạn đóng',
                cell: (i) =>
                  i.due_date ? formatDate(i.due_date) : `${i.due_days} ngày sau khi duyệt`,
              },
              {
                key: 'amount',
                header: 'Số tiền (đ)',
                numeric: true,
                cell: (i) => <span className="tabular">{formatNumber(i.amount)}</span>,
              },
              {
                key: 'paid',
                header: 'Đã đóng (đ)',
                numeric: true,
                cell: () => <span className="text-fg-muted">—</span>,
              },
            ]}
            empty={null}
          />
        )}
        <p className="text-caption text-fg-muted">
          Lịch tự tính từ Điều khoản thanh toán của đơn, chỉ đọc. Dùng để theo dõi công nợ và nhắc
          hạn, không chặn học.
        </p>
      </section>
      <section className="flex flex-col gap-1">
        <h3 className="text-caption font-semibold tracking-wide text-fg-muted uppercase">
          Phiếu thu
        </h3>
        <p className="text-fg-muted">
          {receiptCount === 0
            ? 'Chưa có phiếu thu. Đơn đã duyệt thì bấm Tạo phiếu thu để lập phiếu nháp.'
            : `Có ${receiptCount} phiếu thu. Bấm nút Phiếu thu ở đầu trang để xem.`}
        </p>
      </section>
    </div>
  );

  return (
    <>
      <RecordDetail
        kind="Đơn hàng"
        title={record.code}
        mode={editing ? 'edit' : 'view'}
        dirty={editing && dirty}
        saving={saving}
        saveDisabled={limitBlocked}
        onEdit={startEdit}
        onSave={() => void saveEdit()}
        onCancel={() => {
          setEditing(false);
          setDraft(null);
          setEditError(null);
          setPendingClasses({});
        }}
        readOnly
        showEdit={canEdit}
        editLabel="Sửa đơn"
        menuWhileEditing
        stageShowCode={false}
        stage={{
          steps,
          current: record.status_code,
          forwardOnly: true,
          onSelect: () => undefined,
        }}
        stageNote="Stage chỉ đọc, đổi bằng nút bên dưới."
        menu={{ label: 'Hành động', items: menuItems }}
        businessActions={
          <>
            {record.status_code === 'NHAP' && (
              <span className="flex flex-wrap items-center gap-2">
                {/* Q-49 (canvas BH05_nhap_xem, BH05_nhap_sua): Sửa đơn, Lưu, Huỷ, Hành động ở thanh tiêu đề; hàng này chỉ có nút chuyển giai đoạn.
                    Đang sửa: nút khoá, ghi "Lưu hoặc Huỷ rồi mới trình duyệt". Đơn đã bị từ chối: nút đổi chữ thành "Trình lại". */}
                {canSubmit && (
                  <Button
                    variant={editing ? 'secondary' : 'primary'}
                    loading={submitting}
                    disabled={editing}
                    // Q-77: bị chặn thì nút mờ (aria-disabled) nhưng vẫn bấm được để máy chủ nêu lý do bằng câu tiếng Việt; dòng bên cạnh đã nói trước.
                    aria-disabled={submitBlocked || undefined}
                    className={submitBlocked ? 'opacity-55' : undefined}
                    onClick={requestSubmit}
                  >
                    {rejection ? 'Trình lại' : 'Trình duyệt'}
                  </Button>
                )}
                {editing && canSubmit && (
                  <span className="text-caption text-fg-label">
                    Lưu hoặc Huỷ rồi mới trình duyệt.
                  </span>
                )}
                {!editing && rejection && canSubmit && (
                  <span className="text-caption text-fg-label">
                    Nhánh khác: Từ chối · bị từ chối thì về Nháp, sửa rồi trình lại
                  </span>
                )}
                {approverText && <span className="text-caption text-fg-label">{approverText}</span>}
              </span>
            )}
            {record.status_code === 'DA_TRINH' && (record.can_approve || record.can_reject) && (
              <span className="flex flex-wrap items-center gap-2">
                {/* Soi UX BH dòng 13: người lập vừa trình (có quyền duyệt thay) thấy chữ trạng thái ở chỗ nút Trình cũ, nút Duyệt lùi sang phải. */}
                {ownSubmittedNote && (
                  <span className="text-caption text-fg-label">{ownSubmittedNote}</span>
                )}
                {record.can_approve && (
                  <Button variant="primary" onClick={() => setApproveOpen(true)}>
                    Duyệt
                  </Button>
                )}
                {record.can_reject && <Button onClick={() => setRejectOpen(true)}>Từ chối</Button>}
                {reassign.data?.can && !phone && (
                  <Button onClick={() => setReassignOpen(true)}>Chuyển người duyệt</Button>
                )}
              </span>
            )}
            {record.status_code === 'DA_DUYET' && canCreateReceipt && (
              <Button variant="primary" onClick={() => setReceiptOpen(true)}>
                Tạo phiếu thu
              </Button>
            )}
            {canPayLater && (
              <Button onClick={() => setPayLaterOpen(true)}>
                {payLaterOn ? 'Tắt cho học trước' : 'Cho học trước'}
              </Button>
            )}
          </>
        }
        smart={[
          {
            key: 'co-hoi',
            label: 'Cơ hội',
            icon: 'recruit',
            count: record.opportunity_id ? 1 : 0,
            ...(record.opportunity_id
              ? { onOpen: () => openRelated(`/crm/co-hoi/${record.opportunity_id ?? ''}`) }
              : { unavailable: 'Đơn này không sinh từ cơ hội', onOpen: () => undefined }),
          },
          {
            key: 'phu-huynh',
            label: 'Phụ huynh',
            icon: 'user',
            count: 1,
            hidden: !access.can('PARENT', 'XEM'),
            onOpen: () => openRelated(`/crm/phu-huynh/${record.parent_id}`),
          },
          {
            key: 'bao-gia',
            label: 'Báo giá',
            icon: 'file',
            count: record.quotation_id ? 1 : 0,
            hidden: !access.can('QUOTATION', 'XEM'),
            ...(record.quotation_id
              ? { onOpen: () => openFrom(`/crm/bao-gia/${record.quotation_id ?? ''}`) }
              : { unavailable: 'Đơn này không sinh từ báo giá', onOpen: () => undefined }),
          },
          {
            key: 'phieu-thu',
            label: 'Phiếu thu',
            icon: 'payment',
            count: receiptCount,
            hidden: !access.can('RECEIPT', 'XEM'),
            onOpen: () =>
              openFrom(
                onlyReceiptId
                  ? `/crm/phieu-thu/${onlyReceiptId}`
                  : `/crm/phieu-thu?don=${record.id}&ma=${encodeURIComponent(record.code)}`,
              ),
          },
          orderEnrollmentSmartItem({
            orderId: record.id,
            orderCode: record.code,
            canView: access.can('ENROLLMENT', 'XEM'),
            data: enrollments.data,
            open: openFrom,
          }),
        ]}
        aside={
          <RecordChatter
            entityType="SALES_ORDER"
            entityId={record.id}
            createdText="Tạo đơn hàng."
            // Mọi thay đổi quan trọng của đơn (tình trạng, tổng tiền, điều khoản, lý do huỷ) đã có mục riêng từ sự kiện (Q-51): nhật ký thay đổi
            // không hiện trường nào nữa để khỏi lặp.
            format={ORDER_CHANGE_FORMAT}
            events={eventEntries}
            canWrite
          />
        }
      >
        <div className="flex flex-col gap-6">
          {(() => {
            const warn = depositWarning(record.status_code, record.installments, depositMin);
            return warn ? (
              <Notice tone="warning" title="Đợt 1 nhỏ hơn tiền cọc tối thiểu">
                Đợt 1 theo lịch là {formatMoney(warn.firstAmount)}, nhỏ hơn cọc tối thiểu{' '}
                {formatMoney(warn.depositMin)}: thu đủ đợt 1 thì đơn vẫn không sinh ghi danh cho tới
                khi tổng tiền đã vào đạt cọc tối thiểu. Chỉ cảnh báo, hệ thống không tự đổi tiền.
              </Notice>
            ) : null;
          })()}
          {record.status_code === 'DA_TRINH' && overCapLines(record.lines).length > 0 && (
            <Notice tone="warning" title={`Ưu đãi vượt trần ${capPercentText(cap)}`}>
              {overCapLines(record.lines)
                .map((l) => `Dòng ${l.line_no}: ${l.total_percent_text}%`)
                .join('; ')}
              . Chỉ cảnh báo, không chặn: người duyệt xem xét rồi Duyệt hoặc Từ chối.
            </Notice>
          )}
          {record.status_code === 'DA_TRINH' && (
            <Notice>
              Đơn đã trình, chờ {waitingApproverName(record) ?? 'người duyệt'} duyệt. Trong lúc chờ
              không sửa được dòng.
            </Notice>
          )}
          {record.status_code === 'HUY' && (
            <Notice>
              Đơn đã huỷ
              {record.cancel_reason ? `: ${record.cancel_reason}` : ''}
              {record.cancel_note ? ` · ${record.cancel_note}` : ''}. Chỉ còn xem.
            </Notice>
          )}
          {feeTransferred && (
            <Notice tone="warning" title="Đơn đã chuyển phí">
              Các đợt chưa thu không còn phải thu, không lập thêm phiếu thu vào đơn này
              {record.fee_transfer_ref ? ` (ticket ${record.fee_transfer_ref})` : ''}. Thu vào đơn
              mới.
            </Notice>
          )}
          {record.status_code === 'DA_DUYET' && (
            <Notice>
              Đơn đã duyệt và khoá: sửa sau này đi qua xếp lớp, chuyển lớp trên ghi danh.
            </Notice>
          )}
          {classSaveError && (
            <Notice tone="danger" title="Chưa lưu được hết thay đổi">
              {classSaveError} Xem lại đơn (lớp, tiền cọc), bấm Sửa đơn để nhập lại phần chưa lưu.
            </Notice>
          )}
          {submitError && (
            <Notice tone="danger" title="Chưa trình được">
              {submitError.message}
              {submitError.retry && (
                <Button className="ml-2" loading={submitting} onClick={() => void submit()}>
                  Thử lại
                </Button>
              )}
            </Notice>
          )}
          {record.status_code === 'NHAP' && record.has_incomplete_students && (
            <Notice tone="warning" title="Có học sinh chưa đủ thông tin">
              <IncompleteStudentsText lines={record.lines} />
            </Notice>
          )}
          {/* D4 (anh duyệt 02/12): bốn khối có tiêu đề, hai cột thẳng hàng (như hồ sơ học sinh), hẹp thì một cột. Không thêm trường. */}
          {/* Soát khổ 1280 (Chat 11:52 25/12): chia hai cột theo bề rộng khung, không theo khổ màn (cột trái hồ sơ ở 1280 ~585px: hai cột làm giá trị gãy dòng); khung từ 40rem mới chia hai cột. */}
          <div className="@container">
            <div className="grid grid-cols-1 gap-x-8 gap-y-4 @[40rem]:grid-cols-2">
              <section className="flex min-w-0 flex-col">
                <h3 className="mb-1 text-caption font-semibold tracking-wide text-fg-muted uppercase">
                  Khách hàng
                </h3>
                <dl className="flex min-w-0 flex-col">
                  <DetailField label="Phụ huynh" mode="view" value={record.parent_name} />
                  <DetailField label="Mã phụ huynh" mode="view" value={record.parent_code} />
                  <DetailField label="SĐT" mode="view" value={formatPhone(record.parent_phone)} />
                  {record.opportunity_id && (
                    <DetailField
                      label="Cơ hội"
                      mode="view"
                      value={
                        <Link
                          to={`/crm/co-hoi/${record.opportunity_id}`}
                          state={relatedState}
                          className="font-medium text-link hover:underline"
                        >
                          {record.opportunity_code}
                        </Link>
                      }
                    />
                  )}
                  {record.quotation_id && (
                    <DetailField
                      label="Báo giá"
                      mode="view"
                      value={
                        <FromLink
                          to={`/crm/bao-gia/${record.quotation_id}`}
                          className="font-medium text-link hover:underline"
                        >
                          {record.quotation_code}
                        </FromLink>
                      }
                    />
                  )}
                </dl>
              </section>
              <section className="flex min-w-0 flex-col">
                <h3 className="mb-1 text-caption font-semibold tracking-wide text-fg-muted uppercase">
                  Đơn và trạng thái
                </h3>
                <dl className="flex min-w-0 flex-col">
                  <DetailField
                    label="Mã đơn"
                    hint="cấp khi tạo, không sửa"
                    mode="view"
                    value={
                      <>
                        <span className="whitespace-nowrap">{record.code}</span>
                        {maCuHienThi(record.legacy_ref) && (
                          <span className="ml-2 text-caption text-fg-muted">
                            mã cũ {maCuHienThi(record.legacy_ref)}
                          </span>
                        )}
                      </>
                    }
                  />
                  <DetailField
                    label="Tình trạng"
                    mode="view"
                    value={
                      <Tag tone={STATUS_TONE[record.status_code] ?? 'neutral'} dot>
                        {record.status_code === 'DA_DUYET'
                          ? `${statusName('DA_DUYET')} · khoá`
                          : rejection
                            ? `${statusName('NHAP')} · bị từ chối`
                            : statusName(record.status_code)}
                      </Tag>
                    }
                  />
                  {record.is_opening ? (
                    <DetailField
                      label="Loại đơn"
                      mode="view"
                      value={<Tag tone="neutral">Đầu kỳ</Tag>}
                    />
                  ) : null}
                  <DetailField label="Ngày lập" mode="view" value={formatDate(record.created_at)} />
                </dl>
              </section>
              <section className="flex min-w-0 flex-col">
                <h3 className="mb-1 text-caption font-semibold tracking-wide text-fg-muted uppercase">
                  Người xử lý và cơ sở
                </h3>
                <dl className="flex min-w-0 flex-col">
                  <DetailField label="Người lập" mode="view" value={record.created_by_name ?? ''} />
                  <DetailField
                    label="Người duyệt"
                    mode="view"
                    value={
                      record.approved_at
                        ? `${record.approved_by_name ?? ''}${record.approved_on_behalf ? ' (duyệt thay)' : ''}`
                        : (waitingApproverName(record) ?? '')
                    }
                  />
                  {record.approved_at && (
                    <DetailField
                      label="Duyệt lúc"
                      mode="view"
                      value={formatDate(record.approved_at)}
                    />
                  )}
                  <DetailField
                    label="Cơ sở vận hành"
                    mode="view"
                    value={branchName ? `${record.branch_code} ${branchName}` : record.branch_code}
                  />
                </dl>
              </section>
              <section className="flex min-w-0 flex-col">
                <h3 className="mb-1 text-caption font-semibold tracking-wide text-fg-muted uppercase">
                  Thanh toán
                </h3>
                <dl className="flex min-w-0 flex-col">
                  <DetailField
                    label="Điều khoản thanh toán"
                    hint="danh mục cấu hình; lịch đợt ở tab Thanh toán"
                    mode={editing ? 'edit' : 'view'}
                    value={record.payment_term_name ?? 'Chưa chọn điều khoản'}
                    editor={
                      <Select
                        label="Kiểu thanh toán"
                        value={draft?.termId ?? ''}
                        placeholder="Chọn điều khoản"
                        onChange={(v) => {
                          setPickDraft(null);
                          setDraft((prev) => (prev ? { ...prev, termId: v } : prev));
                        }}
                        options={(editOptions.data?.terms ?? []).map((t) => ({
                          value: t.id,
                          label: termLabel(t),
                        }))}
                        className="w-full"
                      />
                    }
                  />
                  {editing && depositTerm && (
                    <DepositFields
                      term={depositTerm}
                      value={pick}
                      min={depositMin}
                      onChange={setPickDraft}
                    />
                  )}
                  {!editing && shownDeposit && (
                    <>
                      <DetailField
                        label="Tiền cọc"
                        mode="view"
                        value={formatMoney(shownDeposit.amount)}
                      />
                      <DetailField
                        label="Hạn phần còn lại"
                        mode="view"
                        value={`${shownDeposit.days} ngày sau khi duyệt`}
                      />
                    </>
                  )}
                </dl>
              </section>
            </div>
          </div>
          <Tabs
            label="Nội dung đơn"
            value={tab}
            onChange={setTab}
            items={[
              { value: 'lines', label: 'Dòng đơn', count: record.lines.length, content: lines },
              { value: 'payments', label: 'Thanh toán', content: payments },
              {
                value: 'enrol',
                label: 'Ghi danh',
                content: (
                  <p className="text-fg-muted">
                    Ghi danh sinh khi tiền đã vào đủ cọc tối thiểu
                    {depositMin !== null ? ` ${formatMoney(depositMin)}` : ''} (mỗi dòng đơn một ghi
                    danh). Xem ở màn{' '}
                    {/* duong-dan-menu: màn Ghi danh chung, không phải trang con */}
                    <Link to="/crm/ghi-danh" className="text-link hover:underline">
                      Ghi danh
                    </Link>
                    .
                  </p>
                ),
              },
            ]}
          />
        </div>
      </RecordDetail>
      <ChooseClassDialog
        target={classTarget}
        onClose={() => setClassTarget(null)}
        onPicked={(lineNo, pick, chosen) => {
          setPendingClasses((cur) => ({
            ...cur,
            [lineNo]: {
              classId: pick.classId,
              date: pick.classId ? pick.date : null,
              classCode: chosen?.code ?? null,
            },
          }));
        }}
        onSaved={() => {
          void lineClassQuery.refetch();
          void refresh();
        }}
      />
      <ConfirmDialog
        open={confirmUnedited}
        onOpenChange={setConfirmUnedited}
        title={`Trình lại đơn ${record.code}`}
        description="Đơn chưa sửa từ lần bị từ chối. Vẫn trình?"
        note={
          (rejection
            ? `Lần từ chối: ${formatDate(rejection.created_at)}, ${rejection.actor_name ?? 'Hệ thống'}, “${reasonLine(rejection, catalogs.name)}”. `
            : '') +
          'Không chặn: bấm Vẫn trình thì đơn đi lại như bình thường, lịch sử ghi “Trình lại, chưa sửa từ lần bị từ chối”.'
        }
        confirmLabel="Vẫn trình"
        cancelLabel="Quay lại sửa"
        onConfirm={() => {
          setConfirmUnedited(false);
          void submit();
        }}
      />
      <ApproveOrderDialog
        deposit={shownDeposit}
        record={record}
        approvingOwn={approvingOwnOrder(record, claims?.userId)}
        open={approveOpen}
        onOpenChange={setApproveOpen}
        onReject={() => {
          setApproveOpen(false);
          setRejectOpen(true);
        }}
        onDone={(message) => {
          void refresh();
          toast({ title: message });
        }}
      />
      {reassign.data?.can && (
        <ReassignApproverDialog
          open={reassignOpen}
          onOpenChange={setReassignOpen}
          kind="DON"
          id={record.id}
          subject={`đơn hàng ${record.code}`}
          state={reassign.data}
          onDone={async () => {
            await refresh();
            toast({ title: 'Đã chuyển người duyệt.' });
          }}
        />
      )}
      <RejectOrderDialog
        record={record}
        open={rejectOpen}
        onOpenChange={setRejectOpen}
        onDone={(message) => {
          void refresh();
          toast({ title: message });
        }}
      />
      <PayLaterDialog
        open={payLaterOpen}
        onOpenChange={setPayLaterOpen}
        orderId={record.id}
        orderCode={record.code}
        enabled={payLaterOn}
        onDone={() => void refresh()}
      />
      <UseBalanceDialog
        open={balanceOpen}
        onOpenChange={setBalanceOpen}
        orderId={record.id}
        orderCode={record.code}
        parentId={record.parent_id}
        remaining={orderRemaining}
        onDone={() => void refresh()}
      />
      <CreateReceiptDialog
        open={receiptOpen}
        onOpenChange={setReceiptOpen}
        orderId={record.id}
        orderCode={record.code}
        receivable={paymentQuery.data?.receivable ?? null}
        suggested={suggestedReceiptAmount(
          record.installments,
          paymentQuery.data?.paid ?? 0,
          paymentQuery.data?.receivable ?? null,
        )}
      />
      <ReasonDialog
        open={cancelOpen}
        onOpenChange={setCancelOpen}
        title="Huỷ đơn hàng"
        description={`Đơn ${record.code} sẽ chuyển sang Huỷ và chỉ còn xem; các dòng trả về báo giá. Chỉ huỷ được khi đơn chưa có phiếu thu.`}
        options={catalogs.options('ORDER_CANCEL_REASON').map((o) => ({
          ...o,
          needsNote: catalogs.requiresNote('ORDER_CANCEL_REASON', o.value),
        }))}
        confirmLabel="Xác nhận huỷ"
        cancelLabel="Đóng"
        busy={cancelBusy}
        error={cancelError}
        onConfirm={(result) => {
          setCancelBusy(true);
          setCancelError(null);
          void cancelOrder(
            supabase,
            record.id,
            result.option,
            result.note === '' ? null : result.note,
          )
            .then(refresh)
            .then(() => {
              setCancelOpen(false);
              toast({ title: 'Đã huỷ đơn.' });
            })
            // Bị chặn (chưa phải người được huỷ, đã có phiếu thu, tắt Bán hàng): hiện câu máy chủ trong hộp, không đóng.
            .catch((e: unknown) => setCancelError(errorOf(e).message))
            .finally(() => setCancelBusy(false));
        }}
      />
    </>
  );
}

function TotalRow({
  label,
  value,
  strong = false,
  muted = false,
}: {
  label: string;
  value: string;
  strong?: boolean;
  muted?: boolean;
}) {
  return (
    <div className="flex items-baseline justify-between gap-4">
      <dt className={muted ? 'text-fg-muted' : 'text-fg-label'}>{label}</dt>
      <dd className={`tabular ${strong ? 'font-semibold' : ''} ${muted ? 'text-fg-muted' : ''}`}>
        {value}
      </dd>
    </div>
  );
}

function Notice({
  tone = 'neutral',
  title,
  children,
}: {
  tone?: 'neutral' | 'danger' | 'warning';
  title?: string;
  children: React.ReactNode;
}) {
  const color =
    tone === 'danger'
      ? 'bg-danger-subtle text-on-danger-subtle'
      : tone === 'warning'
        ? 'bg-warning-subtle text-on-warning-subtle'
        : 'bg-surface-subtle text-fg';
  return (
    <p role="status" className={`rounded-control px-3 py-2 ${color}`}>
      {title && <b className="mr-1">{title}.</b>}
      {children}
    </p>
  );
}

/** Lý do của một sự kiện: tên lý do trong danh mục kèm ghi chú. */

/** Câu trong khung «Có học sinh chưa đủ thông tin»: chỉ đúng chỗ bổ sung của từng dòng (mig 1105). */
function IncompleteStudentsText({ lines }: { lines: OrderLine[] }) {
  const { profile, opportunity } = incompleteStudents(lines);
  return (
    <span className="flex flex-col gap-1">
      <span>Mỗi học sinh cần họ tên và năm sinh trước khi trình.</span>
      {profile.map((p) => (
        <span key={p.line_no}>
          Dòng {p.line_no}:{' '}
          <Link to={studentPath(p.student_id)} className="font-medium text-link hover:underline">
            {p.label}
          </Link>{' '}
          thiếu {p.missing}, bổ sung ở hồ sơ học sinh rồi quay lại.
        </span>
      ))}
      {opportunity.length > 0 && (
        <span>Dòng {opportunity.join(', ')}: bổ sung ở danh sách em của cơ hội rồi quay lại.</span>
      )}
    </span>
  );
}
