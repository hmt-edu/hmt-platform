// CSN-03 Chi tiết ticket (đề nghị, khiếu nại, giáo viên): thông tin chỉ đọc, thanh trạng thái 7 bước, ghi chú và dòng thời gian.
// Đổi trạng thái gọi app.change_ticket_status (luật AS-02 ở hàm DB; giao diện chỉ hỏi thêm ghi chú, kết quả, mức hài lòng).
// Giao ticket (chọn đội, người phụ trách) và tạo mới làm ở lát sau: danh sách người giao cần mở rộng hàm máy chủ.
import { useQueryClient } from '@tanstack/react-query';
import { useMemo, useState } from 'react';
import { useParams } from 'react-router';
import { useCrumbTail } from '../../layout/CrumbTail';
import { errorOf, useDb, useIntSetting } from '../../lib/db';
import { formatDate, formatDateTime, formatDateTimeWeekday } from '../../lib/format';
import { useAccess } from '../../nav/AccessContext';
import { DetailBlock, DetailField, DetailSection, RecordDetail } from '../../record/Detail';
import { Chatter } from '../../ui/Chatter';
import { Tag } from '../../ui/Data';
import { FormDialog } from '../../ui/Dialogs';
import { Alert, Spinner } from '../../ui/Feedback';
import { QueryErrorView } from '../../ui/QueryErrorView';
import { Button, IconButton } from '../../ui/Button';
import { DropdownMenu, type MenuItem } from '../../ui/Overlays';
import { Field, INPUT_CLASS, TEXTAREA_CLASS, TextAreaField } from '../../ui/Field';
import { Combobox, DateInput } from '../../ui/Inputs';
import { fromIsoDate, toIsoDate } from '../../lib/dateText';
import type { DetailMode } from '../../record/Detail';
import { useDebounced } from '../../lib/useDebounced';
import { toPersonOption, usePeople } from './ticketPeople';
import { OptionalSelect } from '../../ui/OptionalSelect';
import type { StageStep } from '../../ui/Stage';
import { dueDistance, dueSpan, dueStopped, responseDue } from './ticketDue';
import { useToast } from '../../ui/toastContext';
import { useLeadCatalogs } from '../lead/useCatalogs';
import {
  EMPTY_TASK_DRAFT,
  buildTaskPayload,
  validateTaskDraft,
  type TaskDraft,
} from '../phieu/taskForm';
import { BusinessTaskDialog } from '../phieu/BusinessTaskDialog';
import { ScheduleTaskDialog } from '../phieu/ScheduleTaskDialog';
import { TaskRouteNote } from '../phieu/TaskRouteNote';
import { createTicketTask, submitTicketTask, useTaskFields } from '../phieu/useTaskCreate';
import { TASK_STATUS_LABEL, TASK_TYPE_LABEL } from '../phieu/taskLabels';
import { groupsOf, subgroupsOf } from './ticketCreate';
import { ticketNextSteps } from './ticketTransitions';
import {
  complaintOf,
  complaintPatch,
  saveErrorMessage,
  type ComplaintDraft,
} from './complaintEdit';
import { OPEN_TASK_STATUSES, statusBanner, statusDialogSpec } from './statusDialog';
import { taskFeatureOffMessage } from '../phieu/taskFeature';
import { ticketTimeline } from './ticketTimeline';
import {
  addTicketNote,
  assignTicket,
  changeTicketStatus,
  escalateTicket,
  reclassifyTicket,
  updateTicket,
  useTicketCategories,
  useTicketAssignees,
  useComplaintSubjects,
  useReclassDuePreview,
  updateTicketComplaint,
  useTicketRecord,
} from './useTicketData';
import { FromLink } from '../../layout/FromLink';
import { useNavigateFrom } from '../../layout/crumbTrail';

const TYPE_NAME = { DN: 'Đề nghị', KN: 'Khiếu nại', GV: 'Ticket giáo viên' } as const;

export function TicketRecordPage() {
  const { id } = useParams();
  const supabase = useDb();
  const access = useAccess();
  const warnPercent = useIntSetting('as_sla_warn_percent');
  const reopenDays = useIntSetting('complaint_reopen_max_days');
  const closeWaitDays = useIntSetting('as_close_wait_days');
  const toast = useToast();
  const queryClient = useQueryClient();
  const catalogs = useLeadCatalogs();
  const record = useTicketRecord(id);
  const [target, setTarget] = useState<string | null>(null);
  const [customerCancel, setCustomerCancel] = useState(false);
  const [note, setNote] = useState('');
  const [resolution, setResolution] = useState('');
  const [satisfaction, setSatisfaction] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [escalateOpen, setEscalateOpen] = useState(false);
  const [escalateReason, setEscalateReason] = useState('');
  // Phần riêng khiếu nại sửa chung chế độ Sửa của trang (Soi UX CSKH dòng 34); đặt lại mỗi lần bấm Sửa.
  const [complaint, setComplaint] = useState<ComplaintDraft>(() =>
    complaintOf({
      accused_user_id: null,
      complaint_date: null,
      customer_wish: null,
      root_cause: null,
      compensation_note: null,
    }),
  );
  const categories = useTicketCategories();
  const [reclassOpen, setReclassOpen] = useState(false);
  const [reclass, setReclass] = useState({ type: '', group: '', category: '', priority: '' });
  const openFrom = useNavigateFrom();
  const [taskOpen, setTaskOpen] = useState(false);
  const [taskDraft, setTaskDraft] = useState<TaskDraft>(EMPTY_TASK_DRAFT);
  const [taskShow, setTaskShow] = useState(false);
  const [assignOpen, setAssignOpen] = useState(false);
  const [team, setTeam] = useState('');
  const [assignee, setAssignee] = useState('');
  // CSN03: form sửa ticket (nút Sửa → Lưu), migration 765.
  const [mode, setMode] = useState<DetailMode>('view');
  const [draft, setDraft] = useState<EditDraft>(EMPTY_EDIT);
  const [saving, setSaving] = useState(false);
  const [saveError, setSaveError] = useState<string | null>(null);
  const [studentQuery, setStudentQuery] = useState('');
  const studentQ = useDebounced(studentQuery).trim();
  const students = usePeople('list_students', studentQ, mode === 'edit');
  const [reclassReason, setReclassReason] = useState('');
  const [subgroupOpen, setSubgroupOpen] = useState(false);
  const [subgroup, setSubgroup] = useState('');

  const ticket = record.data?.ticket;
  const taskFields = useTaskFields(taskOpen && ticket?.business_type === 'CAP_NHAT_HO_SO');
  const assignees = useTicketAssignees(ticket?.branch_id ?? null, assignOpen);
  // Mig 1035: người bị khiếu nại gồm giáo viên, trợ giảng (giáo viên của lớp học sinh xếp trước).
  // Soi UX CSKH dòng 34: phần riêng khiếu nại sửa chung với cả trang, danh sách người tải khi vào chế độ Sửa.
  const complaintSubjects = useComplaintSubjects(ticket?.id ?? null, mode === 'edit');
  const reclassDue = useReclassDuePreview(ticket?.id ?? null, reclass, reclassOpen);
  // Mig 1035: đội đã chọn khai vai trò (TICKET_TEAM.extra.roles) thì chỉ hiện người có vai trò đó; chưa khai thì hiện mọi người.
  const teamRoles = catalogs.rolesOf?.('TICKET_TEAM', team);
  const assigneeChoices = (assignees.data ?? []).filter(
    (p) =>
      teamRoles === undefined ||
      teamRoles.length === 0 ||
      p.role_codes.some((r) => teamRoles.includes(r)),
  );
  useCrumbTail(ticket?.code ?? '');
  const statusName = (code: string | null) => catalogs.name('TICKET_STATUS', code) ?? code ?? '';
  const steps: StageStep[] = useMemo(
    () =>
      catalogs
        .options('TICKET_STATUS')
        // Canvas CSN-03: Huỷ là nhánh khác (ghi ở dòng chú), không nằm trên thanh; ticket đã huỷ vẫn hiện bước của nó.
        .filter((o) => o.value !== 'DA_HUY' || record.data?.ticket.status_code === 'DA_HUY')
        // Soi UX CSKH dòng 7 (khung SOI2_CS02_*): dải trạng thái chỉ để xem; chuyển bước bằng nút bước kế trên thanh nút.
        .map((o) => ({ code: o.value, label: o.label })),
    [catalogs, record.data],
  );
  const entries = useMemo(
    () =>
      ticketTimeline(record.data?.events ?? [], statusName, (code) =>
        catalogs.name('TICKET_PRIORITY', code),
      ),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [record.data, catalogs],
  );

  if (record.isPending) return <Spinner label="Đang tải ticket…" />;
  if (record.isError || !ticket)
    return (
      <QueryErrorView
        error={record.error}
        subject="ticket này"
        onRetry={() => void record.refetch()}
        back={{ to: '/crm/ticket', label: 'Về danh sách ticket' }}
      />
    );

  const canEdit = access.can('TICKET', 'SUA');
  const canCreate = access.can('TICKET', 'TAO');
  const closed = ticket.status_code === 'DA_DONG' || ticket.status_code === 'DA_HUY';
  const refresh = () => queryClient.invalidateQueries({ queryKey: ['ticket-record', id] });
  const needResolution = target === 'DA_XU_LY' && !ticket.resolution;
  const needSatisfaction = target === 'DA_DONG' && ticket.ticket_type === 'KN';
  // Công tắc tính năng theo cơ sở của ticket (hàm DB cũng chặn): tắt thì khoá «Tạo phiếu» kèm câu rõ ràng, không để đi tới bước cuối mới lỗi.
  const taskFeatureOff = taskFeatureOffMessage(
    ticket.business_type ?? '',
    access.featureOnAt,
    ticket.branch_code,
  );
  const dialogSpec = statusDialogSpec({
    from: ticket.status_code,
    to: target ?? '',
    ticketType: ticket.ticket_type,
    businessType: ticket.business_type,
    customerCancel,
    closedAt: ticket.closed_at,
    reopenDays: reopenDays ?? null,
    openTasks: (record.data?.tasks ?? [])
      .filter((k) => OPEN_TASK_STATUSES.includes(k.status_code))
      .map((k) => k.code),
    featureOff: taskFeatureOff,
  });
  const needNote = dialogSpec.noteRequired;
  const satisfactionValue = Number(satisfaction);
  const canSubmit =
    (!needResolution || resolution.trim() !== '') &&
    (!needNote || note.trim() !== '') &&
    (!needSatisfaction || (satisfactionValue >= 1 && satisfactionValue <= 5));

  const close = () => {
    setTarget(null);
    setCustomerCancel(false);
    setNote('');
    setResolution('');
    setSatisfaction('');
    setError(null);
  };

  const submit = async () => {
    if (target === null) return;
    setBusy(true);
    setError(null);
    try {
      await changeTicketStatus(supabase, {
        id: ticket.id,
        to: target,
        // Khách huỷ: ghi rõ ở nhật ký để phân biệt với huỷ nội bộ (không thêm trạng thái mới).
        ...(note.trim() !== '' && {
          note: customerCancel ? `Khách huỷ: ${note.trim()}` : note.trim(),
        }),
        ...(resolution.trim() !== '' && { resolution: resolution.trim() }),
        ...(needSatisfaction && { satisfaction: satisfactionValue }),
      });
      close();
      toast({ tone: 'success', title: 'Đã đổi trạng thái ticket.' });
      await refresh();
    } catch (cause) {
      // CSN04_khach_huy_loi: lý do vừa nhập vẫn giữ nguyên (không đóng hộp thoại).
      setError(
        customerCancel ? `Chưa huỷ được ticket. ${errorOf(cause).message}` : errorOf(cause).message,
      );
    } finally {
      setBusy(false);
    }
  };

  const openReclass = () => {
    const all = categories.data ?? [];
    const current = all.find((c) => c.code === ticket.category_code);
    setReclass({
      type: ticket.ticket_type,
      group: current?.parent_code ?? '',
      category: ticket.category_code,
      priority: ticket.priority_code,
    });
    setError(null);
    setReclassReason('');
    setReclassOpen(true);
  };

  const submitReclass = async () => {
    setBusy(true);
    setError(null);
    try {
      const typeChanged = reclass.type !== ticket.ticket_type;
      await reclassifyTicket(supabase, {
        id: ticket.id,
        ...(typeChanged && { type: reclass.type, reason: reclassReason.trim() }),
        ...((typeChanged || reclass.category !== ticket.category_code) && {
          category: reclass.category,
        }),
        // Đổi loại đặt lại mức độ theo nhóm con mới; chỉ đổi riêng khi người dùng chọn khác và không đổi loại.
        ...(!typeChanged &&
          reclass.priority !== ticket.priority_code && { priority: reclass.priority }),
      });
      setReclassOpen(false);
      setReclassReason('');
      toast({ tone: 'success', title: 'Đã cập nhật phân loại ticket.' });
      await refresh();
    } catch (cause) {
      setError(errorOf(cause).message);
    } finally {
      setBusy(false);
    }
  };

  const initialDraft = toEditDraft(ticket);
  const initialComplaint = complaintOf(ticket);
  const isComplaint = ticket.ticket_type === 'KN';
  const editing = mode === 'edit';
  const mainDirty = JSON.stringify(draft) !== JSON.stringify(initialDraft);
  const complaintDirty = isComplaint && complaintPatch(initialComplaint, complaint) !== null;
  const dirty = editing && (mainDirty || complaintDirty);
  const setField = <K extends keyof EditDraft>(key: K, value: EditDraft[K]) =>
    setDraft((d) => ({ ...d, [key]: value }));
  const studentOptions = [
    ...(ticket.student_id && ticket.student_name
      ? [{ value: ticket.student_id, label: ticket.student_name }]
      : []),
    // Ticket có phụ huynh: chỉ gợi ý con của phụ huynh đó (máy chủ kiểm lại, kể cả hồ sơ phụ huynh cùng số điện thoại).
    ...(students.data?.rows ?? [])
      .filter((r) => !ticket.parent_id || r.parent_id === ticket.parent_id)
      .map(toPersonOption)
      .filter((o) => o.value !== ticket.student_id),
  ];
  const editError =
    draft.title.trim() === ''
      ? 'Nhập tiêu đề.'
      : draft.description.trim() === ''
        ? 'Nhập mô tả.'
        : draft.channel === ''
          ? 'Chọn kênh tiếp nhận.'
          : null;

  const save = async () => {
    if (editError) {
      setSaveError(editError);
      return;
    }
    setSaving(true);
    setSaveError(null);
    let mainSaved = false;
    try {
      // Một nút Lưu cho cả trang: phần chung rồi phần riêng khiếu nại (hai hàm DB có sẵn, chỉ gọi phần nào có đổi).
      if (mainDirty) {
        await updateTicket(supabase, ticket.id, editPayload(initialDraft, draft));
        mainSaved = true;
      }
      const patch = isComplaint ? complaintPatch(initialComplaint, complaint) : null;
      if (patch) await updateTicketComplaint(supabase, ticket.id, patch);
      await refresh();
      setMode('view');
      toast({ tone: 'success', title: 'Đã lưu ticket.' });
    } catch (cause) {
      // CSN03_loi_luu: giữ nguyên nội dung vừa nhập, báo lỗi trên trang.
      const message = errorOf(cause).message;
      // Phần chung đã lưu mà phần riêng lỗi (Tester 17:29): tải lại để trang đúng với máy chủ; lần Lưu sau chỉ gửi phần riêng còn đổi.
      setSaveError(saveErrorMessage(mainSaved, message));
      if (mainSaved) await refresh();
    } finally {
      setSaving(false);
    }
  };

  const gvSubgroups = (categories.data ?? []).filter(
    (c) => c.kind === 'SUBGROUP' && c.ticket_type === 'GV',
  );
  const groupName = (code: string | null) =>
    (categories.data ?? []).find((c) => c.code === code)?.name ?? '';
  const natureName = (code: string | null | undefined) =>
    code === 'HO_TRO' ? 'Cần hỗ trợ' : code === 'PHAN_ANH' ? 'Phản ánh' : '—';
  const submitSubgroup = async () => {
    setBusy(true);
    setError(null);
    try {
      await reclassifyTicket(supabase, { id: ticket.id, category: subgroup });
      setSubgroupOpen(false);
      toast({ tone: 'success', title: 'Đã đổi nhóm con.' });
      await refresh();
    } catch (cause) {
      setError(errorOf(cause).message);
    } finally {
      setBusy(false);
    }
  };
  const related = ticket.related_ticket ?? null;
  const createChildUrl = `/crm/ticket/moi?lien-quan=${ticket.id}${
    ticket.parent_id
      ? `&phu-huynh=${ticket.parent_id}&ma=${encodeURIComponent(ticket.parent_code ?? '')}`
      : ''
  }`;

  const nextEscalation =
    ticket.escalation_level === 'QUAN_LY_CO_SO' ? 'Ban giám đốc' : 'Quản lý cơ sở';
  const canEscalate = ticket.ticket_type === 'KN' && ticket.escalation_level !== 'BAN_GIAM_DOC';
  const openEscalate = () => {
    setEscalateReason('');
    setError(null);
    setEscalateOpen(true);
  };
  const submitEscalate = async () => {
    setBusy(true);
    setError(null);
    try {
      await escalateTicket(supabase, { id: ticket.id, reason: escalateReason.trim() });
      setEscalateOpen(false);
      toast({ tone: 'success', title: `Đã nâng cấp lên ${nextEscalation}.` });
      await refresh();
    } catch (cause) {
      setError(errorOf(cause).message);
    } finally {
      setBusy(false);
    }
  };

  const openTask = () => {
    setTaskDraft(EMPTY_TASK_DRAFT);
    setTaskShow(false);
    setError(null);
    setTaskOpen(true);
  };

  // Tạo phiếu; send = true thì gửi duyệt luôn (phiếu vào Chờ duyệt), false thì giữ ở Nháp. Tạo được mà gửi lỗi: phiếu còn ở Nháp, mở phiếu để gửi lại.
  const createAndMaybeSend = async (reason: string, payload: unknown, send: boolean) => {
    setBusy(true);
    setError(null);
    try {
      const created = await createTicketTask(supabase, {
        ticketId: ticket.id,
        type: ticket.business_type ?? '',
        reason,
        payload,
      });
      setTaskOpen(false);
      if (!send) {
        toast({ tone: 'success', title: 'Đã lưu phiếu ở bước Nháp.' });
      } else {
        try {
          await submitTicketTask(supabase, created.id);
          toast({ tone: 'success', title: 'Đã tạo phiếu và gửi duyệt.' });
        } catch (cause) {
          toast({
            tone: 'danger',
            title: `Đã tạo phiếu nhưng chưa gửi duyệt được: ${errorOf(cause).message} Mở phiếu để gửi lại.`,
          });
        }
      }
      openFrom(`/crm/phieu-nghiep-vu/${created.id}`);
    } catch (cause) {
      setError(errorOf(cause).message);
    } finally {
      setBusy(false);
    }
  };

  const createBusinessTask = (reason: string, payload: unknown, send: boolean) =>
    createAndMaybeSend(reason, payload, send);

  const submitTask = async (send: boolean) => {
    setTaskShow(true);
    const found = validateTaskDraft(taskDraft, taskFields.data ?? [], ticket.student_name !== null);
    if (Object.keys(found).length > 0) return;
    await createAndMaybeSend(
      taskDraft.reason.trim(),
      buildTaskPayload(taskDraft, taskFields.data ?? []),
      send,
    );
  };

  const openAssign = () => {
    setTeam(ticket.team_code ?? '');
    setAssignee('');
    setError(null);
    setAssignOpen(true);
  };

  const submitAssign = async () => {
    setBusy(true);
    setError(null);
    try {
      await assignTicket(supabase, { id: ticket.id, team, assignee });
      setAssignOpen(false);
      toast({ tone: 'success', title: 'Đã giao ticket.' });
      await refresh();
    } catch (cause) {
      setError(errorOf(cause).message);
    } finally {
      setBusy(false);
    }
  };

  // Chuyển bước từ nút bước kế: Mới → Đã giao đi qua hộp thoại Giao (chọn đội và người phụ trách).
  const goTo = (to: string) => {
    if (to === ticket.status_code) return;
    if (to === 'DA_GIAO' && ticket.status_code === 'MOI') {
      openAssign();
      return;
    }
    setTarget(to);
  };
  const nextSteps = ticketNextSteps(ticket.status_code, (code) => statusName(code));
  const moreItems: MenuItem[] = [
    // Mới: «Giao việc» đã là nút chính; trạng thái khác giao lại ở đây.
    ...(ticket.status_code !== 'MOI'
      ? [{ kind: 'action' as const, label: 'Giao ticket', onSelect: openAssign }]
      : []),
    ticket.ticket_type === 'GV'
      ? {
          kind: 'action' as const,
          label: 'Đổi nhóm con',
          onSelect: () => {
            setSubgroup('');
            setError(null);
            setSubgroupOpen(true);
          },
        }
      : { kind: 'action' as const, label: 'Phân loại lại', onSelect: openReclass },
    // Đã xử lý quay lại xử lý tiếp (AS-02 cho phép); ít dùng nên nằm trong menu.
    ...(ticket.status_code === 'DA_XU_LY'
      ? [{ kind: 'action' as const, label: 'Xử lý lại', onSelect: () => setTarget('DANG_XU_LY') }]
      : []),
    ...(ticket.ticket_type === 'DN'
      ? [
          {
            kind: 'action' as const,
            label: 'Khách huỷ',
            onSelect: () => {
              setCustomerCancel(true);
              setTarget('DA_HUY');
            },
          },
        ]
      : []),
    {
      kind: 'action' as const,
      label: 'Huỷ ticket',
      onSelect: () => {
        setCustomerCancel(false);
        setTarget('DA_HUY');
      },
    },
  ];

  return (
    <>
      <RecordDetail
        kind="Ticket"
        title={ticket.title}
        mode={mode}
        dirty={dirty}
        saving={saving}
        readOnly={!canEdit || closed}
        showEdit={canEdit && !closed}
        // Nút chính của thanh là bước kế (khung SOI2_CS02_*); Sửa là nút phụ như Lead, Cơ hội.
        quietEdit
        onEdit={() => {
          setDraft(initialDraft);
          setComplaint(initialComplaint);
          setSaveError(null);
          setMode('edit');
        }}
        onSave={() => void save()}
        onCancel={() => {
          setDraft(initialDraft);
          setComplaint(initialComplaint);
          setSaveError(null);
          setMode('view');
        }}
        onRefresh={() => refresh()}
        headerActions={
          canEdit && !closed ? (
            <>
              {/* Soi UX CSKH dòng 7 (khung SOI2_CS02_*): nút bước kế, chỉ cặp chuyển hợp lệ (AS-02); nút chính là bước tiến. */}
              {nextSteps.map((s) => (
                <Button
                  key={s.to}
                  variant={s.primary ? 'primary' : 'secondary'}
                  onClick={() => goTo(s.to)}
                >
                  {s.label}
                </Button>
              ))}
              {canEscalate && <Button onClick={openEscalate}>Nâng cấp</Button>}
              {[
                'CAP_NHAT_HO_SO',
                'BAO_LUU',
                'CHUYEN_LOP',
                'DUNG_HOC',
                'DOI_LICH',
                'CHUYEN_PHI',
                'HOAN_PHI',
              ].includes(ticket.business_type ?? '') &&
                !(record.data?.tasks ?? []).some((k) =>
                  ['NHAP', 'CHO_DUYET', 'DA_DUYET'].includes(k.status_code),
                ) && (
                  <Button disabled={taskFeatureOff !== null} onClick={openTask}>
                    Tạo phiếu
                  </Button>
                )}
              {/* Khung SOI2_CS02_menu_huy: thao tác ít dùng và Huỷ (nhánh khác) nằm trong menu ⋯. */}
              <DropdownMenu
                align="start"
                trigger={<IconButton icon="more" bordered label="Thêm thao tác" />}
                items={moreItems}
              />
            </>
          ) : canEdit && ticket.status_code === 'DA_DONG' ? (
            // Mở lại ticket đã đóng (R-CS-06, AS-03): quá số ngày cho phép thì DB báo lỗi, hộp thoại hiện lỗi đó.
            <Button onClick={() => setTarget('DANG_XU_LY')}>Mở lại</Button>
          ) : undefined
        }
        stage={{
          steps,
          current: ticket.status_code,
          forwardOnly: false,
          readOnly: true,
          onSelect: () => undefined,
        }}
        stageShowCode={false}
        stageNoteLabel="Cách chuyển bước"
        stageNote="Chuyển bước bằng nút trên thanh nút. Nhánh khác: Huỷ (menu ⋯, kèm lý do). Ticket không tự đóng."
        aside={
          <Chatter
            entries={entries}
            // Soi UX CSKH 22/12 dòng 35: ticket mở dòng thời gian ở «Tất cả» để thấy ngay sự kiện hệ thống (nâng cấp, cập nhật).
            initialFilter="all"
            status="ready"
            canWrite={
              canEdit && ticket.status_code !== 'DA_HUY' && ticket.status_code !== 'DA_DONG'
            }
            onSend={async (body) => {
              await addTicketNote(supabase, ticket.id, body);
              await refresh();
            }}
            searchPeople={() => Promise.resolve([])}
          />
        }
      >
        {saveError && editing && (
          <div className="mb-4">
            <Alert tone="danger">
              <b>Chưa lưu được ticket.</b> {saveError} Nội dung vừa nhập vẫn còn trên màn hình.
            </Alert>
          </div>
        )}
        {statusBanner(ticket, closeWaitDays, reopenDays) && (
          <div className="mb-4">
            <Alert tone="info">{statusBanner(ticket, closeWaitDays, reopenDays)}</Alert>
          </div>
        )}
        {taskFeatureOff && ticket.business_type && !closed && (
          <div className="mb-4">
            <Alert tone="warning">{taskFeatureOff}</Alert>
          </div>
        )}
        {/* Hai cột chỉ khi thân bản ghi đủ rộng (theo khung chứa, không theo màn): có cột phải 380 px thì ở 1294 px thân chỉ ~600 px, một cột. */}
        <div className="@container">
          <div className="grid grid-cols-1 gap-x-10 gap-y-6 @3xl:grid-cols-2">
            <DetailSection title="Tiếp nhận">
              <DetailField
                label="Mã"
                hint="Cấp tự động, không sửa được."
                mode="view"
                value={ticket.code}
              />
              <DetailField
                label="Loại"
                hint="Đổi loại khi tiếp nhận được, có ghi nhật ký."
                mode="view"
                value={TYPE_NAME[ticket.ticket_type]}
              />
              <DetailField
                label="Tiêu đề"
                required
                mode={mode}
                value={ticket.title}
                editor={
                  <input
                    aria-label="Tiêu đề"
                    value={draft.title}
                    onChange={(e) => setField('title', e.target.value)}
                    className={INPUT_CLASS}
                  />
                }
              />
              <DetailField
                label="Kênh"
                required
                mode={mode}
                value={catalogs.name('TICKET_CHANNEL', ticket.channel_code) ?? ticket.channel_code}
                editor={
                  <OptionalSelect
                    label="Kênh"
                    value={draft.channel}
                    onChange={(v) => setField('channel', v)}
                    // Kênh hệ thống chỉ do hệ thống ghi (như form tạo): không cho chọn tay, giữ kênh đang có.
                    options={[
                      ...catalogs.optionsFor('TICKET_CHANNEL', 'TICKET_TAY'),
                      ...(catalogs
                        .optionsFor('TICKET_CHANNEL', 'TICKET_TAY')
                        .some((o) => o.value === ticket.channel_code)
                        ? []
                        : [
                            {
                              value: ticket.channel_code,
                              label:
                                catalogs.name('TICKET_CHANNEL', ticket.channel_code) ??
                                ticket.channel_code,
                            },
                          ]),
                    ]}
                    placeholder="Chọn kênh"
                  />
                }
              />
              <DetailField
                label="Người gửi"
                hint="Nhân viên tạo hộ vẫn ghi người gửi thật."
                mode="view"
                value={ticket.sender_name ?? ''}
              />
              <DetailField
                label="Cơ sở"
                mode="view"
                value={access.branchName(ticket.branch_code) ?? ticket.branch_code}
              />
              <DetailField label="Nhóm" mode="view" value={ticket.group_name ?? ''} />
              <DetailField label="Nhóm con" mode="view" value={ticket.category_name ?? ''} />
              {ticket.nature_code && (
                <DetailField
                  label="Tính chất"
                  mode="view"
                  hint="Tự theo nhóm con. Đổi nhóm con khi tiếp nhận thì tính chất đổi theo, có ghi nhật ký."
                  value={ticket.nature_code === 'HO_TRO' ? 'Cần hỗ trợ' : 'Phản ánh'}
                />
              )}
              <DetailField
                label="Mô tả"
                required
                mode={mode}
                value={ticket.description}
                editor={
                  <textarea
                    aria-label="Mô tả"
                    value={draft.description}
                    onChange={(e) => setField('description', e.target.value)}
                    className={TEXTAREA_CLASS}
                  />
                }
              />
            </DetailSection>
            <DetailSection title="Liên kết">
              <DetailField
                label="Học sinh"
                mode={mode}
                // Soi UX CSKH 22/12 dòng 8: học sinh, ghi danh trong Liên kết bấm được.
                value={
                  ticket.student_id && ticket.student_name ? (
                    <FromLink
                      className="text-link underline"
                      to={`/crm/hoc-sinh/${ticket.student_id}`}
                    >
                      {ticket.student_name}
                    </FromLink>
                  ) : (
                    (ticket.student_name ?? '')
                  )
                }
                editor={
                  <Combobox
                    label="Học sinh"
                    options={studentOptions}
                    value={draft.studentId ? [draft.studentId] : []}
                    onChange={(v) => setField('studentId', v[0] ?? '')}
                    onSearch={setStudentQuery}
                    loading={students.isFetching}
                    placeholder="Tìm học sinh theo tên, mã"
                  />
                }
              />
              <DetailField label="Lớp" mode="view" value={ticket.class_code ?? ''} />
              <DetailField
                label="Ghi danh"
                mode="view"
                value={
                  ticket.enrollment_id && ticket.enrollment_code ? (
                    <FromLink
                      className="text-link underline"
                      to={`/crm/ghi-danh/${ticket.enrollment_id}`}
                    >
                      {ticket.enrollment_code}
                    </FromLink>
                  ) : (
                    (ticket.enrollment_code ?? '')
                  )
                }
              />
              {!(related && related.ticket_type === 'KN' && ticket.ticket_type === 'DN') && (
                <DetailField
                  label="Ticket khác"
                  mode="view"
                  value={
                    related ? (
                      <FromLink className="text-link underline" to={`/crm/ticket/${related.id}`}>
                        {related.code}
                      </FromLink>
                    ) : (
                      (ticket.related_ticket_code ?? '')
                    )
                  }
                />
              )}
              {/* Canvas CSN03 khối Liên kết có «Phiếu nghiệp vụ»; soi UX CSKH 22/12 dòng 19: trước nằm cuối trang, dễ bỏ sót. */}
              {(record.data?.tasks.length ?? 0) > 0 && (
                <DetailField
                  label={`Phiếu nghiệp vụ (${record.data?.tasks.length ?? 0})`}
                  mode="view"
                  value={
                    <ul className="flex flex-col gap-1">
                      {record.data?.tasks.map((k) => (
                        <li key={k.id}>
                          <FromLink
                            className="text-link underline"
                            to={`/crm/phieu-nghiep-vu/${k.id}`}
                          >
                            {k.code}
                          </FromLink>{' '}
                          {TASK_TYPE_LABEL[k.task_type] ?? k.task_type} ·{' '}
                          {TASK_STATUS_LABEL[k.status_code] ?? k.status_code}
                        </li>
                      ))}
                    </ul>
                  }
                />
              )}
            </DetailSection>
            <DetailSection title="Xử lý">
              <DetailField
                label="Đội"
                hint="Bắt buộc từ bước Đã giao."
                mode="view"
                value={catalogs.name('TICKET_TEAM', ticket.team_code) ?? 'Chưa chọn'}
              />
              <DetailField
                label="Người phụ trách"
                hint="Bắt buộc từ bước Đã giao."
                mode="view"
                value={ticket.assignee_name ?? 'Chưa giao'}
              />
              <DetailField
                label="Mức độ"
                hint="Đổi mức độ thì hạn tính lại từ lúc tạo."
                mode="view"
                value={catalogs.name('TICKET_PRIORITY', ticket.priority_code) ?? ''}
              />
              <DetailField
                label="Hạn phản hồi"
                mode="view"
                value={(() => {
                  // Soi UX CSKH dòng 7: không lặp chữ của nhãn; quá hạn thì báo đỏ như ô Hạn xử lý.
                  const now = new Date();
                  const due = responseDue(ticket, now);
                  if (due.kind === 'done') return `Đã phản hồi ${formatDateTime(due.at)}`;
                  // Dòng 46: có thứ và còn, quá bao lâu.
                  if (due.kind === 'overdue')
                    return (
                      <Tag tone="danger">
                        Quá hạn {dueSpan(due.at, now)} · {formatDateTimeWeekday(due.at)}
                      </Tag>
                    );
                  if (due.kind === 'stopped') return formatDateTimeWeekday(due.at);
                  return due.kind === 'due'
                    ? `${formatDateTimeWeekday(due.at)} · ${dueDistance(due.at, now)}`
                    : '';
                })()}
              />
              <DetailField
                label="Hạn xử lý"
                hint={
                  warnPercent !== null
                    ? `Theo loại, mức độ, nhóm con. Còn dưới ${warnPercent}% thời gian thì Sắp quá hạn.`
                    : undefined
                }
                mode="view"
                value={
                  ticket.resolved_at ? (
                    `Xử lý xong ${formatDateTime(ticket.resolved_at)}`
                  ) : ticket.resolve_due_at && dueStopped(ticket.status_code) ? (
                    // moi-codea-1704: ticket đã huỷ, đã đóng chỉ ghi hạn, không đếm «còn, quá».
                    formatDateTimeWeekday(ticket.resolve_due_at)
                  ) : ticket.resolve_due_at ? (
                    // Canvas CSN-03: «Sắp quá hạn · …», «Quá hạn …»; còn hạn thì chỉ ghi ngày (nhãn đã là «Hạn xử lý», Soi UX CSKH dòng 7).
                    // Soi UX CSKH dòng 46: có thứ trong tuần và «còn N giờ / quá N giờ»; quá hạn vẫn theo sla_state của máy chủ.
                    ticket.sla_state === 'QUA_HAN' ? (
                      <Tag tone="danger">
                        Quá hạn {dueSpan(ticket.resolve_due_at, new Date())} ·{' '}
                        {formatDateTimeWeekday(ticket.resolve_due_at)}
                      </Tag>
                    ) : ticket.sla_state === 'SAP_QUA_HAN' ? (
                      <Tag tone="warning">
                        Sắp quá hạn · {dueDistance(ticket.resolve_due_at, new Date())} ·{' '}
                        {formatDateTimeWeekday(ticket.resolve_due_at)}
                      </Tag>
                    ) : (
                      `${formatDateTimeWeekday(ticket.resolve_due_at)} · ${dueDistance(ticket.resolve_due_at, new Date())}`
                    )
                  ) : (
                    ''
                  )
                }
              />
              <DetailField
                label="Phương án"
                mode={mode}
                value={ticket.solution_plan ?? ''}
                editor={
                  <textarea
                    aria-label="Phương án"
                    value={draft.plan}
                    onChange={(e) => setField('plan', e.target.value)}
                    className={TEXTAREA_CLASS}
                  />
                }
              />
              <DetailField label="Kết quả" mode="view" value={ticket.resolution ?? ''} />
              {/* CSN03_de_nghi_con: đề nghị sinh từ khiếu nại hiện khiếu nại gốc và nút mở. */}
              {related && related.ticket_type === 'KN' && ticket.ticket_type === 'DN' && (
                <DetailField
                  label="Ticket liên kết"
                  mode="view"
                  value={
                    <span className="flex flex-wrap items-center gap-2">
                      <span>
                        Sinh từ khiếu nại {related.code}
                        {related.category_name ? ` · ${related.category_name}` : ''} ·{' '}
                        {statusName(related.status_code)}
                      </span>
                      <Button onClick={() => openFrom(`/crm/ticket/${related.id}`)}>
                        Mở khiếu nại
                      </Button>
                    </span>
                  }
                />
              )}
              {ticket.cancel_reason && (
                <DetailField label="Lý do huỷ" mode="view" value={ticket.cancel_reason} />
              )}
            </DetailSection>
          </div>
        </div>
        {ticket.ticket_type === 'KN' && (
          <div className="mt-6">
            <DetailSection title="Riêng Khiếu nại">
              <DetailField
                label="Mức nâng cấp"
                mode="view"
                value={
                  ticket.escalation_level === 'BAN_GIAM_DOC'
                    ? 'Ban giám đốc'
                    : ticket.escalation_level === 'QUAN_LY_CO_SO'
                      ? 'Quản lý cơ sở'
                      : 'Chưa nâng cấp'
                }
              />
              <DetailField
                label="Người bị khiếu nại"
                mode={mode}
                value={ticket.accused_name ?? ''}
                editor={
                  <OptionalSelect
                    label="Người bị khiếu nại"
                    value={complaint.accused}
                    onChange={(v) => setComplaint((c) => ({ ...c, accused: v }))}
                    options={[
                      // Người đang gắn luôn có trong danh sách, kể cả khi danh sách chưa tải xong.
                      ...(ticket.accused_user_id &&
                      !(complaintSubjects.data ?? []).some((p) => p.id === ticket.accused_user_id)
                        ? [{ value: ticket.accused_user_id, label: ticket.accused_name ?? '' }]
                        : []),
                      ...(complaintSubjects.data ?? []).map((p) => ({
                        value: p.id,
                        label: [
                          p.display_name,
                          p.role_names.join(', '),
                          p.teaches_student ? 'dạy em' : '',
                        ]
                          .filter((x) => x !== '')
                          .join(' · '),
                      })),
                    ]}
                    placeholder={complaintSubjects.isPending ? 'Đang tải…' : 'Chưa chọn'}
                  />
                }
              />
              <DetailField
                label="Ngày xảy ra"
                mode={mode}
                value={ticket.complaint_date ? formatDate(ticket.complaint_date) : ''}
                editor={
                  // Bộ chọn ngày chung (gõ dd/mm/yyyy hoặc chọn trên lịch); ô ngày trình duyệt cũ gõ sai không báo.
                  <DateInput
                    label="Ngày xảy ra"
                    compact
                    value={complaint.date === '' ? null : fromIsoDate(complaint.date)}
                    onChange={(d) => setComplaint((c) => ({ ...c, date: d ? toIsoDate(d) : '' }))}
                  />
                }
              />
              <DetailField
                label="Mong muốn của khách"
                mode={mode}
                value={ticket.customer_wish ?? ''}
                editor={
                  <textarea
                    aria-label="Mong muốn của khách"
                    className={TEXTAREA_CLASS}
                    value={complaint.wish}
                    onChange={(e) => setComplaint((c) => ({ ...c, wish: e.target.value }))}
                  />
                }
              />
              <DetailField
                label="Nguyên nhân gốc"
                mode={mode}
                value={ticket.root_cause ?? ''}
                editor={
                  <textarea
                    aria-label="Nguyên nhân gốc"
                    className={TEXTAREA_CLASS}
                    value={complaint.cause}
                    onChange={(e) => setComplaint((c) => ({ ...c, cause: e.target.value }))}
                  />
                }
              />
              <DetailField
                label="Bồi hoàn"
                hint="Ghi bằng chữ; không nhập số tiền, ticket không tự sinh phiếu chi."
                mode={mode}
                value={ticket.compensation_note ?? ''}
                editor={
                  <textarea
                    aria-label="Bồi hoàn"
                    className={TEXTAREA_CLASS}
                    value={complaint.compensation}
                    onChange={(e) => setComplaint((c) => ({ ...c, compensation: e.target.value }))}
                  />
                }
              />
              <DetailField
                label="Mức hài lòng 1–5"
                hint="Bắt buộc khi đóng khiếu nại."
                mode="view"
                value={ticket.satisfaction ?? ''}
              />
            </DetailSection>
          </div>
        )}
        {/* CSN03_khieu_nai_co_con: khiếu nại luôn có mục ticket đề nghị liên quan (bảng 4 cột) và nút tạo đề nghị con. */}
        {(ticket.ticket_type === 'KN' || (record.data?.children.length ?? 0) > 0) && (
          <div className="mt-6">
            <DetailBlock title={`Ticket đề nghị liên quan (${record.data?.children.length ?? 0})`}>
              {(record.data?.children.length ?? 0) > 0 ? (
                <>
                  <table aria-label="Ticket đề nghị liên quan" className="mb-2 w-full text-body">
                    <thead>
                      <tr className="text-left text-caption text-fg-muted">
                        <th className="py-1 pr-3 font-medium">Ticket con</th>
                        <th className="py-1 pr-3 font-medium">Nhóm con</th>
                        <th className="py-1 pr-3 font-medium">Trạng thái</th>
                        <th className="py-1 font-medium">Người phụ trách</th>
                      </tr>
                    </thead>
                    <tbody>
                      {record.data?.children.map((c) => (
                        <tr key={c.id} className="border-t border-border">
                          <td className="py-1 pr-3">
                            <FromLink className="text-link underline" to={`/crm/ticket/${c.id}`}>
                              {c.code}
                            </FromLink>
                          </td>
                          <td className="py-1 pr-3">{c.category_name}</td>
                          <td className="py-1 pr-3">{statusName(c.status_code)}</td>
                          <td className="py-1">{c.assignee_name ?? 'Chưa giao'}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                  <p className="text-caption text-fg-muted">
                    Đóng khiếu nại không tự đóng ticket con, và ngược lại.
                  </p>
                </>
              ) : (
                <p className="text-body text-fg-muted">
                  Chưa có. Cần đổi giáo viên hoặc đổi lớp thì tạo ticket Đề nghị con.
                </p>
              )}
              {ticket.ticket_type === 'KN' && canCreate && !closed && (
                <Button className="mt-2" onClick={() => openFrom(createChildUrl)}>
                  {(record.data?.children.length ?? 0) > 0
                    ? 'Tạo thêm ticket đề nghị'
                    : 'Tạo ticket đề nghị'}
                </Button>
              )}
            </DetailBlock>
          </div>
        )}
      </RecordDetail>
      {(ticket.business_type === 'BAO_LUU' ||
        ticket.business_type === 'CHUYEN_LOP' ||
        ticket.business_type === 'DUNG_HOC' ||
        ticket.business_type === 'CHUYEN_PHI' ||
        ticket.business_type === 'HOAN_PHI') && (
        <BusinessTaskDialog
          type={ticket.business_type}
          ticketId={ticket.id}
          ticketCode={ticket.code}
          ticketBranchId={ticket.branch_id}
          ticketEnrollmentId={ticket.enrollment_id ?? null}
          hasStudent={ticket.student_name !== null}
          open={taskOpen}
          onOpenChange={setTaskOpen}
          busy={busy}
          error={error}
          onCreate={(reason, payload, send) => void createBusinessTask(reason, payload, send)}
        />
      )}
      <FormDialog
        open={taskOpen && ticket.business_type === 'CAP_NHAT_HO_SO'}
        onOpenChange={setTaskOpen}
        title="Tạo phiếu Cập nhật hồ sơ"
        subtitle={ticket.code}
        confirmLabel="Tạo và gửi duyệt"
        secondaryLabel="Lưu nháp"
        onSecondary={() => void submitTask(false)}
        canSubmit={
          !taskShow ||
          Object.keys(
            validateTaskDraft(taskDraft, taskFields.data ?? [], ticket.student_name !== null),
          ).length === 0
        }
        busy={busy}
        error={error}
        onSubmit={() => void submitTask(true)}
      >
        <Field label="Hồ sơ cần sửa">
          {(f) => (
            <OptionalSelect
              label="Hồ sơ cần sửa"
              value={taskDraft.entity}
              onChange={(v) =>
                setTaskDraft((d) => ({ ...d, entity: v === 'PARENT' ? 'PARENT' : 'STUDENT' }))
              }
              options={[
                { value: 'STUDENT', label: 'Học sinh' },
                { value: 'PARENT', label: 'Phụ huynh' },
              ]}
              placeholder="Chọn hồ sơ"
              {...f}
            />
          )}
        </Field>
        {(taskFields.data ?? [])
          .filter((f) => f.entity === taskDraft.entity)
          .map((f) => (
            <label key={f.field_code} className="flex flex-col gap-1">
              <span className="text-caption font-semibold text-fg-label">
                {f.label} (giá trị mới)
              </span>
              <input
                aria-label={f.label}
                value={taskDraft.values[f.field_code] ?? ''}
                onChange={(e) =>
                  setTaskDraft((d) => ({
                    ...d,
                    values: { ...d.values, [f.field_code]: e.target.value },
                  }))
                }
                className={INPUT_CLASS}
              />
            </label>
          ))}
        {taskShow &&
          validateTaskDraft(taskDraft, taskFields.data ?? [], ticket.student_name !== null)
            .values && (
            <p className="text-caption text-on-danger-subtle">
              {
                validateTaskDraft(taskDraft, taskFields.data ?? [], ticket.student_name !== null)
                  .values
              }
            </p>
          )}
        <TextAreaField
          label="Lý do"
          required
          value={taskDraft.reason}
          error={
            taskShow
              ? validateTaskDraft(taskDraft, taskFields.data ?? [], ticket.student_name !== null)
                  .reason
              : null
          }
          onChange={(e) => setTaskDraft((d) => ({ ...d, reason: e.target.value }))}
        />
        <TaskRouteNote
          ticketId={ticket.id}
          open={taskOpen && ticket.business_type === 'CAP_NHAT_HO_SO'}
        />
        <p className="text-caption text-fg-muted">
          Ô để trống là giữ nguyên. «Tạo và gửi duyệt» đưa phiếu vào Chờ duyệt ngay; «Lưu nháp» giữ
          ở bước Nháp, gửi duyệt sau ở màn Phiếu nghiệp vụ.
        </p>
      </FormDialog>
      {ticket.business_type === 'DOI_LICH' && (
        <ScheduleTaskDialog
          ticketId={ticket.id}
          ticketCode={ticket.code}
          hasStudent={ticket.student_name !== null}
          open={taskOpen}
          onOpenChange={setTaskOpen}
          busy={busy}
          error={error}
          onCreate={(reason, payload, send) => void createBusinessTask(reason, payload, send)}
        />
      )}
      <FormDialog
        open={escalateOpen}
        onOpenChange={setEscalateOpen}
        title="Nâng cấp khiếu nại"
        subtitle={ticket.code}
        confirmLabel={`Nâng cấp lên ${nextEscalation}`}
        canSubmit={escalateReason.trim() !== ''}
        busy={busy}
        error={error}
        onSubmit={() => void submitEscalate()}
      >
        <p className="text-caption text-fg-muted">
          {ticket.escalation_level === 'QUAN_LY_CO_SO'
            ? 'Khiếu nại đang ở Quản lý cơ sở. Nâng cấp sẽ chuyển lên Ban giám đốc.'
            : 'Khiếu nại sẽ được nâng cấp lên Quản lý cơ sở. Nâng thêm một mức nữa là Ban giám đốc.'}
        </p>
        <TextAreaField
          label="Lý do nâng cấp"
          required
          value={escalateReason}
          onChange={(e) => setEscalateReason(e.target.value)}
        />
      </FormDialog>
      <FormDialog
        open={reclassOpen}
        onOpenChange={setReclassOpen}
        title="Phân loại lại ticket"
        subtitle={ticket.code}
        confirmLabel="Lưu"
        canSubmit={
          reclass.category !== '' &&
          (reclass.type === ticket.ticket_type || reclassReason.trim() !== '')
        }
        busy={busy}
        error={error}
        onSubmit={() => void submitReclass()}
      >
        <Field label="Loại">
          {(f) => (
            <OptionalSelect
              label="Loại"
              value={reclass.type}
              onChange={(v) => setReclass((r) => ({ ...r, type: v, group: '', category: '' }))}
              options={
                ['DN', 'KN'].includes(ticket.ticket_type) &&
                ['MOI', 'DA_GIAO'].includes(ticket.status_code)
                  ? [
                      { value: 'DN', label: 'Đề nghị' },
                      { value: 'KN', label: 'Khiếu nại' },
                    ]
                  : [{ value: ticket.ticket_type, label: TYPE_NAME[ticket.ticket_type] }]
              }
              placeholder="Chọn loại"
              {...f}
            />
          )}
        </Field>
        <Field label="Nhóm">
          {(f) => (
            <OptionalSelect
              label="Nhóm"
              value={reclass.group}
              onChange={(v) => setReclass((r) => ({ ...r, group: v, category: '' }))}
              options={groupsOf(categories.data ?? [], reclass.type).map((c) => ({
                value: c.code,
                label: c.name,
              }))}
              placeholder="Chọn nhóm"
              {...f}
            />
          )}
        </Field>
        <Field label="Nhóm con">
          {(f) => (
            <OptionalSelect
              label="Nhóm con"
              value={reclass.category}
              onChange={(v) => setReclass((r) => ({ ...r, category: v }))}
              options={subgroupsOf(categories.data ?? [], reclass.group).map((c) => ({
                value: c.code,
                label: c.name,
              }))}
              placeholder="Chọn nhóm con"
              disabled={reclass.group === ''}
              {...f}
            />
          )}
        </Field>
        <Field label="Mức độ">
          {(f) => (
            <OptionalSelect
              label="Mức độ"
              value={reclass.priority}
              onChange={(v) => setReclass((r) => ({ ...r, priority: v }))}
              options={catalogs.options('TICKET_PRIORITY', ticket.priority_code)}
              placeholder="Chọn mức độ"
              {...f}
            />
          )}
        </Field>
        {reclassDue.data && (
          // Mig 1035 (Soi UX CSKH dòng 39): xem trước hạn mới trước khi lưu (cùng công thức với lúc lưu).
          <p className="text-caption text-fg-muted">
            Hạn phản hồi mới: {formatDateTime(reclassDue.data.response_due_at)} · Hạn xử lý mới:{' '}
            {formatDateTime(reclassDue.data.resolve_due_at)}
          </p>
        )}
        {reclass.type !== ticket.ticket_type && (
          <TextAreaField
            label="Lý do"
            required
            help="Bắt buộc khi đổi loại. Ghi vào nhật ký ticket."
            value={reclassReason}
            onChange={(e) => setReclassReason(e.target.value)}
          />
        )}
        <p className="text-caption text-fg-muted">
          Đổi mức độ hoặc nhóm con thì hạn tính lại từ lúc tạo. Đổi loại đặt lại mức độ theo nhóm
          con mới.
        </p>
        {reclass.type !== ticket.ticket_type && (
          <p className="text-caption text-fg-muted">
            Mã ticket giữ nguyên (không đổi tiền tố). Báo cáo lọc theo trường Loại, không theo mã.
            Việc đổi loại và nhóm được ghi vào nhật ký. SLA tính lại theo loại mới.
          </p>
        )}
      </FormDialog>
      {/* CSN04_doi_nhom_con: ticket giáo viên đổi nhóm con; tính chất đi theo nhóm con. */}
      <FormDialog
        open={subgroupOpen}
        onOpenChange={setSubgroupOpen}
        title="Đổi nhóm con (Ticket giáo viên)"
        subtitle={ticket.code}
        confirmLabel="Đổi nhóm con"
        cancelLabel="Quay lại"
        canSubmit={subgroup !== '' && subgroup !== ticket.category_code}
        busy={busy}
        error={error}
        onSubmit={() => void submitSubgroup()}
      >
        <Field label="Nhóm con mới">
          {(f) => (
            <OptionalSelect
              label="Nhóm con mới"
              value={subgroup}
              onChange={setSubgroup}
              options={gvSubgroups.map((c) => ({
                value: c.code,
                label: `${groupName(c.parent_code)} · ${c.name}`,
              }))}
              placeholder="Chọn nhóm con"
              {...f}
            />
          )}
        </Field>
        {subgroup !== '' && (
          <p className="text-body">
            Tính chất: {natureName(ticket.nature_code)} →{' '}
            {natureName(gvSubgroups.find((c) => c.code === subgroup)?.nature_code)}
          </p>
        )}
        <p className="text-caption text-fg-muted">
          Tính chất đổi theo nhóm con, người dùng không chọn tay. Thay đổi ghi vào nhật ký (ai đổi,
          lúc nào, từ gì sang gì).
        </p>
      </FormDialog>
      <FormDialog
        open={assignOpen}
        onOpenChange={setAssignOpen}
        title="Giao ticket"
        subtitle={ticket.code}
        confirmLabel="Giao"
        canSubmit={team !== '' && assignee !== ''}
        busy={busy}
        error={error}
        onSubmit={() => void submitAssign()}
      >
        <Field label="Đội">
          {(f) => (
            <OptionalSelect
              label="Đội"
              value={team}
              onChange={(v) => {
                setTeam(v);
                // Danh sách người đổi theo đội: bỏ người đã chọn để không giao nhầm người ngoài đội.
                setAssignee('');
              }}
              options={catalogs.options('TICKET_TEAM', ticket.team_code)}
              placeholder="Chưa chọn"
              {...f}
            />
          )}
        </Field>
        <Field label="Người phụ trách">
          {(f) => (
            <OptionalSelect
              label="Người phụ trách"
              value={assignee}
              onChange={setAssignee}
              options={assigneeChoices.map(assigneeOption)}
              placeholder={assignees.isPending ? 'Đang tải…' : 'Chưa giao'}
              {...f}
            />
          )}
        </Field>
      </FormDialog>
      <FormDialog
        open={target !== null}
        onOpenChange={(open) => !open && close()}
        title={dialogSpec.title ?? `Chuyển sang «${statusName(target)}»`}
        subtitle={ticket.code}
        confirmLabel={dialogSpec.confirmLabel}
        cancelLabel="Quay lại"
        canSubmit={canSubmit}
        busy={busy}
        error={error}
        onSubmit={() => void submit()}
      >
        {dialogSpec.intro && <p className="text-body text-fg-muted">{dialogSpec.intro}</p>}
        {needResolution && (
          <TextAreaField
            label="Kết quả"
            required
            value={resolution}
            onChange={(e) => setResolution(e.target.value)}
          />
        )}
        {needSatisfaction && (
          // CSN04_dong_khieu_nai: 5 nút 1–5 thay ô nhập số.
          <fieldset className="flex flex-col gap-1">
            <legend className="text-caption font-semibold text-fg-label">
              Mức độ hài lòng của phụ huynh *
            </legend>
            <div className="flex gap-2">
              {['1', '2', '3', '4', '5'].map((v) => (
                <Button
                  key={v}
                  variant={satisfaction === v ? 'primary' : 'secondary'}
                  aria-pressed={satisfaction === v}
                  onClick={() => setSatisfaction(v)}
                >
                  {v}
                </Button>
              ))}
            </div>
            <span className="text-caption text-fg-muted">
              1 là rất không hài lòng, 5 là rất hài lòng. Bắt buộc khi đóng khiếu nại.
            </span>
          </fieldset>
        )}
        <TextAreaField
          label={dialogSpec.noteLabel}
          required={needNote}
          help={dialogSpec.hint}
          value={note}
          onChange={(e) => setNote(e.target.value)}
        />
      </FormDialog>
    </>
  );
}

type EditDraft = {
  title: string;
  description: string;
  channel: string;
  studentId: string;
  plan: string;
};
const EMPTY_EDIT: EditDraft = { title: '', description: '', channel: '', studentId: '', plan: '' };

function toEditDraft(t: {
  title: string;
  description: string;
  channel_code: string;
  student_id?: string | null;
  solution_plan?: string | null;
}): EditDraft {
  return {
    title: t.title,
    description: t.description,
    channel: t.channel_code,
    studentId: t.student_id ?? '',
    plan: t.solution_plan ?? '',
  };
}

/** Chỉ gửi ô đã đổi (app.update_ticket chỉ sửa khoá có trong dữ liệu). */
function editPayload(before: EditDraft, after: EditDraft) {
  return {
    ...(after.title.trim() !== before.title && { title: after.title.trim() }),
    ...(after.description.trim() !== before.description && {
      description: after.description.trim(),
    }),
    ...(after.channel !== before.channel && { channel_code: after.channel }),
    // Đổi học sinh thì bỏ ghi danh cũ (ghi danh phải của học sinh đã chọn; form chưa có ô ghi danh).
    ...(after.studentId !== before.studentId && { student_id: after.studentId, enrollment_id: '' }),
    ...(after.plan.trim() !== before.plan && { solution_plan: after.plan.trim() }),
  };
}

/** Người phụ trách hiện kèm vai trò («Tên · CSKH»), để chọn đúng người khi danh sách lẫn nhiều bộ phận (Soi UX CS-02). */
function assigneeOption(p: { id: string; display_name: string; role_names: string[] }) {
  return {
    value: p.id,
    label:
      p.role_names.length > 0 ? `${p.display_name} · ${p.role_names.join(', ')}` : p.display_name,
  };
}
