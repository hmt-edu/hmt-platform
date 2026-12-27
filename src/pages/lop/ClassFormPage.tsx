// LOP-03 Tạo / sửa lớp (khuôn K07, khung RecordDetail): thông tin chung, thời gian và địa điểm, giáo viên và trợ giảng, CSKH, nhóm lớp (tuỳ chọn), Time Table
// chia tab theo thứ, cùng bảng với bản ghi lớp (mỗi thứ nhiều khung giờ; mỗi khung có giáo viên, trợ giảng, phòng, cách lặp, buổi đầu). Mã lớp tự cấp, không sửa các trường nằm trong mã.
// Nháp, Từ chối: sửa mọi trường được phép. Đã trình, Đã xác nhận, Đã duyệt: chỉ Time Table (Đã duyệt: áp dụng từ ngày, xem trước số buổi đổi).
// Lưu nháp xong bấm Trình ở màn lớp (R-LOP-02, R-LOP-03). Xếp phòng sai luật phòng học bị chặn (mig 1082, Q-176); trùng giờ giáo viên, trợ giảng bị chặn (R-LOP-08, 08/12/2026).
import { useCrumbTail } from '../../layout/CrumbTail';
import { useMemo, useState } from 'react';
import { Link, useLocation, useNavigate, useParams, useSearchParams } from 'react-router';
import { Button } from '../../ui/Button';
import { INPUT_CLASS } from '../../ui/Field';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { useAuth } from '../../lib/auth/authContext';
import { errorOf, rpc, useDb } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { useDebounced } from '../../lib/useDebounced';
import { useAccess } from '../../nav/AccessContext';
import { useToast } from '../../ui/toastContext';
import {
  DetailField,
  DetailSection,
  InfoTip,
  RecordDetail,
  type DetailMode,
} from '../../record/Detail';
import { ClassChatter } from './ClassChatter';
import { ClassTimeTable, type TimeTableCells } from './ClassTimeTable';
import { TimetableChangePreview } from './TimetableChangePreview';
import type { TimetablePreview } from './timetablePreview';
import { classPath } from './classConfig';
import {
  EMPTY_FORM,
  GROUP_SUBJECTS,
  legacyRefEditable,
  PRIVATE_TYPE,
  createPayload,
  defaultDayTab,
  errorSummary,
  firstDateOnOrAfter,
  formFromRecord,
  editSavePlan,
  groupChanged,
  infoPayload,
  newSlot,
  ORG_OPTIONS,
  PRIVATE_TYPE_NOTE,
  applyOrg,
  classTypeOptions,
  shownType,
  orgOf,
  type OrgMode,
  prefillFromParams,
  longSlotWarning,
  slotSummary,
  slotsChanged,
  teacherOptionLabel,
  slotsPayload,
  validateForm,
  type ClassFormState,
  type SlotDraft,
} from './classForm';
import {
  APPROVED_EDIT_SHORT,
  APPROVED_EDIT_TEXT,
  WEEKDAY_LABEL,
  recordSizeText,
} from './classLabels';
import { editKind } from './classTransitions';
import type { ClassRecord } from './classTypes';
import {
  useClassCatalogs,
  useClassEndPreview,
  useClassFormOptions,
  useCurriculumFrames,
  useCurriculumLessons,
  useClassRecord,
  useRefreshClasses,
} from './useClassData';
import { FromLink } from '../../layout/FromLink';
import { useNavigateFrom } from '../../layout/crumbTrail';
import { maCuHienThi } from '../../lib/maCu';

type Warnings = { message?: string }[];

export function ClassFormPage() {
  const { id } = useParams();
  const record = useClassRecord(id);
  if (id === undefined) return <FormView record={null} />;
  if (record.isPending) {
    return (
      <div className="flex min-h-40 items-center justify-center p-4">
        <Spinner />
      </div>
    );
  }
  if (record.isError) {
    return (
      <StateView
        kind="error"
        title="Không tải được lớp"
        actions={
          // duong-dan-menu: không tải được bản ghi, về danh sách chung
          <Link to="/crm/lop" className="font-medium text-link hover:underline">
            Về danh sách Lớp
          </Link>
        }
      >
        {errorOf(record.error).message}
      </StateView>
    );
  }
  return <FormView key={record.data.id} record={record.data} />;
}

function FormView({ record }: { record: ClassRecord | null }) {
  const supabase = useDb();
  const access = useAccess();
  const { claims } = useAuth();
  const toast = useToast();
  const navigate = useNavigate();
  const location = useLocation();
  const openFrom = useNavigateFrom();
  const refresh = useRefreshClasses();
  const [searchParams] = useSearchParams();
  useCrumbTail(record ? `${record.code} · Sửa` : 'Tạo lớp mới');
  const catalogs = useClassCatalogs();
  const editing = record !== null;
  const kind = record ? editKind(record.status_code) : 'FULL';
  const full = kind === 'FULL';
  const approvedEdit = record?.status_code === 'DA_DUYET';
  // R-LOP-02: các trường thông tin mở ở Nháp, Từ chối và Đã duyệt; Đã trình, Đã xác nhận khoá. Ngày khai giảng, tổng số buổi chỉ mở khi `full`.
  const infoOpen = full || approvedEdit;
  const initial = useMemo<ClassFormState>(() => {
    if (record) return formFromRecord(record);
    // Cơ sở mặc định: cơ sở đang chọn; chưa chọn thì cơ sở của người dùng (R-LOP-06: nhân sự chỉ mở lớp cơ sở mình).
    const own = access.allBranches.find((b) => b.code === claims?.branchCode)?.id;
    const branch =
      access.selectedBranch !== 'all'
        ? access.selectedBranch
        : (own ?? access.allBranches[0]?.id ?? '');
    // «Tạo lớp còn lại cho nhóm này»: nhóm, cơ sở, năm, khối, phân loại điền sẵn từ địa chỉ; môn, giáo viên, lịch để trống.
    return { ...EMPTY_FORM, branchId: branch, ...prefillFromParams(searchParams) };
  }, [record, access, claims?.branchCode, searchParams]);
  const [form, setForm] = useState<ClassFormState>(initial);
  // Hình thức tổ chức chọn trước khi có phân loại (Lớp chung chưa chọn Cơ bản/Nâng cao); có phân loại thì suy từ đó.
  const [orgPick, setOrgPick] = useState<OrgMode | ''>('');
  const org = orgOf(form.typeCode, orgPick);
  const [dayTab, setDayTab] = useState(() => defaultDayTab(initial.slots));
  const [tried, setTried] = useState(false);
  const [busy, setBusy] = useState(false);
  const [saveError, setSaveError] = useState<string | null>(null);
  const [warnings, setWarnings] = useState<Warnings>([]);
  const [preview, setPreview] = useState<TimetablePreview | null>(null);
  const options = useClassFormOptions(form.branchId);
  const opt = options.data;
  const timetableChanged = slotsChanged(initial, form);
  const errors = validateForm(
    form,
    full,
    approvedEdit,
    initial.curriculumRef !== '',
    timetableChanged,
    !editing,
  );
  const dirty = JSON.stringify(form) !== JSON.stringify(initial);
  const set = <K extends keyof ClassFormState>(key: K, value: ClassFormState[K]) =>
    setForm((f) => ({ ...f, [key]: value }));
  const err = (key: string) => (tried ? errors[key] : undefined);

  const years = useMemo(() => {
    const y = new Date().getFullYear();
    return [y - 1, y, y + 1].map((a) => ({
      value: `${String(a).slice(2)}${String(a + 1).slice(2)}`,
      label: `${a}-${a + 1}`,
    }));
  }, []);

  function setSlot(key: string, patch: Partial<SlotDraft>) {
    setForm((f) => ({ ...f, slots: f.slots.map((s) => (s.key === key ? { ...s, ...patch } : s)) }));
  }

  async function save() {
    setTried(true);
    // Lỗi khung giờ nằm ở thứ đang khuất thì mở tab thứ đó.
    const badSlots = form.slots.filter((x) => errors[`slot-${x.key}`] !== undefined);
    if (badSlots.length > 0 && !badSlots.some((x) => String(x.weekday) === dayTab))
      setDayTab(defaultDayTab(badSlots));
    if (Object.keys(errors).length > 0) {
      // Soi UX 22/12 (UX-G03): lỗi nằm phía trên khi đang ở giữa biểu mẫu thì cuộn tới và đặt con trỏ vào ô lỗi đầu tiên.
      requestAnimationFrame(() => {
        const first = document.querySelector<HTMLElement>('[aria-invalid="true"]');
        first?.scrollIntoView({ block: 'center' });
        first?.focus();
      });
      return;
    }
    if (busy) return;
    setBusy(true);
    setSaveError(null);
    try {
      let classId = record?.id ?? '';
      let warn: Warnings = [];
      if (!editing) {
        let groupId: string | null = form.groupMode === 'EXISTING' ? form.groupId : null;
        if (form.groupMode === 'NEW') {
          groupId = await rpc<string>(supabase, 'create_class_group', {
            p_branch_id: form.branchId,
            p_grade_code: form.gradeCode,
            p_display_name: form.groupName.trim() || null,
          });
        }
        const created = await rpc<{ id: string; warnings?: Warnings }>(supabase, 'create_class', {
          p_data: createPayload(form, groupId),
        });
        classId = created.id;
        warn = created.warnings ?? [];
      } else {
        const plan = editSavePlan(record.status_code, timetableChanged);
        if (plan.info) {
          let groupId: string | null | undefined;
          if (groupChanged(initial, form)) {
            if (form.groupMode === 'NEW')
              groupId = await rpc<string>(supabase, 'create_class_group', {
                p_branch_id: form.branchId,
                p_grade_code: form.gradeCode,
                p_display_name: form.groupName.trim() || null,
              });
            else groupId = form.groupMode === 'EXISTING' ? form.groupId : null;
          }
          await rpc<null>(supabase, 'save_class_info', {
            p_id: record.id,
            p_data: infoPayload(form, record.status_code, groupId),
          });
        }
        if (plan.timetable !== 'NONE') {
          const result = await rpc<{ warnings?: Warnings }>(supabase, 'save_class_timetable', {
            p_id: record.id,
            p_slots: slotsPayload(form.slots),
            p_apply_from: plan.timetable === 'FROM' ? form.applyFrom : null,
            p_preview: false,
          });
          warn = result.warnings ?? [];
        }
      }
      void refresh();
      setWarnings(warn);
      toast({ title: editing ? 'Đã lưu lớp.' : 'Đã lưu nháp. Bấm Trình ở màn lớp để gửi duyệt.' });
      if (warn.length === 0)
        void navigate(classPath(classId), { state: location.state as unknown });
      else setForm(initial);
    } catch (e) {
      setSaveError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  }

  async function previewChange() {
    if (!record || !form.applyFrom || busy) return;
    setBusy(true);
    setSaveError(null);
    try {
      // Soi UX Đào tạo dòng 118 (mig 1041): máy chủ tính buổi bị thay, buổi sẽ sinh và số buổi sinh mới (chỉ đọc).
      const r = await rpc<TimetablePreview>(supabase, 'preview_class_timetable_change', {
        p_id: record.id,
        p_slots: slotsPayload(form.slots),
        p_apply_from: form.applyFrom,
      });
      setPreview(r);
    } catch (e) {
      setSaveError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  }

  const opts = (catalog: string) => catalogs.options(catalog);
  const groupsForGrade = (opt?.groups ?? []).filter((g) => g.grade_code === form.gradeCode);

  const summary = slotSummary(form.slots, opt);
  // Xem trước ngày kết thúc dự kiến từ khung giờ đang nhập (chưa lưu): hàm đọc ở máy chủ, gọi sau khi ngừng gõ. Lớp đã có buổi thì hiện ngày đã lưu.
  const slotsReady =
    form.slots.length > 0 && form.slots.every((x) => x.start && x.end && x.firstDate);
  const previewKey = useDebounced(
    JSON.stringify({
      branchId: form.branchId,
      startDate: form.startDate,
      totalSessions: Number(form.totalSessions),
      slots: slotsPayload(form.slots),
    }),
  );
  const previewArgs = useMemo(
    () =>
      JSON.parse(previewKey) as {
        branchId: string;
        startDate: string;
        totalSessions: number;
        slots: unknown[];
      },
    [previewKey],
  );
  const endPreview = useClassEndPreview({ ...previewArgs, enabled: full && slotsReady });
  const endText = !full
    ? record?.expected_end_date
      ? formatDate(record.expected_end_date)
      : ''
    : endPreview.isError
      ? errorOf(endPreview.error).message
      : endPreview.data
        ? formatDate(endPreview.data)
        : endPreview.isFetching
          ? 'Đang tính…'
          : 'Nhập ngày bắt đầu, số buổi và khung giờ để xem trước';
  // Khung chương trình khớp môn, khối, phân loại, năm học; giá trị cũ ngoài danh sách vẫn hiện để không mất dữ liệu.
  const frames = useCurriculumFrames(
    form.subjectCode,
    form.gradeCode,
    form.typeCode,
    form.yearCode,
  );
  const frameList = frames.data ?? [];
  const frameId = frameList.find((f) => f.code === form.curriculumRef)?.id ?? '';
  const lessons = useCurriculumLessons(frameId);
  const keepOld = (value: string, list: { value: string; label: string }[]) =>
    value !== '' && !list.some((o) => o.value === value)
      ? [...list, { value, label: `${value} (giá trị cũ)` }]
      : list;
  const frameOptions = keepOld(
    form.curriculumRef,
    frameList.map((f) => ({ value: f.code, label: `${f.code} · bản ${f.version}` })),
  );
  const lessonOptions = keepOld(
    form.startLesson,
    (lessons.data ?? []).map((l) => ({ value: l.code, label: `${l.code} · ${l.title}` })),
  );
  const mode: DetailMode = editing ? 'edit' : 'create';
  const saveLabel = editing ? 'Lưu thay đổi' : 'Lưu nháp';
  const summaryText = tried ? errorSummary(errors, form.slots, saveLabel) : null;
  // Lớp bị từ chối: lý do lấy từ sự kiện từ chối mới nhất (khung LOP03_sua).
  const rejected =
    record?.status_code === 'TU_CHOI'
      ? record.events
          .filter((e) => e.event_code === 'TU_CHOI')
          .sort((a, b) => b.created_at.localeCompare(a.created_at))[0]
      : undefined;
  const nameOf = (list: { value: string; label: string }[], value: string) =>
    list.find((o) => o.value === value)?.label ?? value;
  // Soi UX Đào tạo dòng 109 (phụ, Chat 12:22): ô Cơ sở xếp theo mã (CS2 trước CS10) như ô cơ sở ở Ngày nghỉ (#1728).
  const branchOptions = [...access.allBranches]
    .sort((a, b) => a.code.localeCompare(b.code, 'vi', { numeric: true }))
    .map((b) => ({ value: b.id, label: `${b.code} ${b.name}` }));
  const select = (p: {
    label: string;
    value: string;
    options: { value: string; label: string }[];
    onChange: (v: string) => void;
    required?: boolean;
    errorKey?: string;
    locked?: boolean;
    disabled?: boolean;
    placeholder?: string;
    hint?: string;
  }) => (
    <DetailField
      mode={p.locked ? 'view' : mode}
      label={p.label}
      hint={p.hint}
      required={p.required}
      value={p.value === '' ? '' : nameOf(p.options, p.value)}
      error={p.errorKey ? (err(p.errorKey) ?? null) : null}
      editor={
        <select
          aria-label={p.label}
          aria-invalid={p.errorKey && err(p.errorKey) ? true : undefined}
          className={INPUT_CLASS}
          value={p.value}
          disabled={p.disabled}
          onChange={(e) => p.onChange(e.target.value)}
        >
          <option value="">{p.placeholder ?? '— Chọn —'}</option>
          {p.options.map((o) => (
            <option key={o.value} value={o.value}>
              {o.label}
            </option>
          ))}
        </select>
      }
    />
  );
  // Lớp chung mà môn, khối, phân loại, năm học đã chọn chưa có khung nào: nói rõ và chỉ nơi tạo, không để biểu mẫu kẹt im lặng.
  const missingFrame =
    infoOpen &&
    form.typeCode !== PRIVATE_TYPE &&
    frames.data !== undefined &&
    frameList.length === 0 &&
    form.curriculumRef === '';
  const input = (p: {
    label: string;
    value: string;
    onChange: (v: string) => void;
    type?: 'text' | 'number' | 'date';
    min?: number;
    required?: boolean;
    errorKey?: string;
    locked?: boolean;
    hint?: string;
  }) => (
    <DetailField
      mode={p.locked ? 'view' : mode}
      label={p.label}
      hint={p.hint}
      required={p.required}
      value={p.type === 'date' && p.value ? formatDate(p.value) : p.value}
      error={p.errorKey ? (err(p.errorKey) ?? null) : null}
      editor={
        <input
          aria-label={p.label}
          aria-invalid={p.errorKey && err(p.errorKey) ? true : undefined}
          type={p.type ?? 'text'}
          min={p.min}
          className={INPUT_CLASS}
          value={p.value}
          onChange={(e) => p.onChange(e.target.value)}
        />
      }
    />
  );
  const readOnly = (label: string, value: string) => (
    <DetailField mode="view" label={label} value={value} />
  );

  return (
    <RecordDetail
      kind="Lớp"
      title={editing ? record.code : 'Tạo lớp mới'}
      mode={mode}
      dirty={dirty && !busy}
      saving={busy}
      saveLabel={saveLabel}
      stickyHeader
      onEdit={() => undefined}
      onSave={() => void save()}
      onCancel={() => openFrom(editing ? classPath(record.id) : '/crm/lop')}
      aside={editing ? <ClassChatter record={record} /> : null}
      asideLabel="Ghi chú và hoạt động"
    >
      <div className="flex flex-col gap-5">
        <p className="text-caption text-fg-muted">
          {editing ? record.status_name : 'Nháp'}. Mã lớp tự cấp khi lưu.
        </p>
        {rejected && (
          <Alert
            tone="warning"
            title={`Lớp bị từ chối${rejected.actor_name ? ` bởi ${rejected.actor_name}` : ''}`}
          >
            {rejected.note ? `Lý do: ${rejected.note}. ` : ''}Sửa rồi bấm {saveLabel}; ở màn lớp bấm
            «Đưa về Nháp» rồi trình lại.
          </Alert>
        )}
        {summaryText && <Alert tone="danger">{summaryText}</Alert>}
        {saveError && <Alert tone="danger">{saveError}</Alert>}
        {warnings.length > 0 && (
          <Alert tone="warning" title="Đã lưu, có cảnh báo (không chặn)">
            <ul className="list-disc pl-5">
              {warnings.map((w, i) => (
                <li key={i}>{w.message}</li>
              ))}
            </ul>
            <Button
              size="sm"
              className="mt-2"
              onClick={() =>
                void navigate(classPath(record?.id ?? ''), { state: location.state as unknown })
              }
              disabled={!record}
            >
              Về hồ sơ lớp
            </Button>
          </Alert>
        )}
        {/* Soi UX Đào tạo dòng 118 (Chat 22:20): lớp Đã duyệt chỉ một câu ngắn, danh sách trường mở/khoá thu vào (i). */}
        {!full && kind !== null && (
          <Alert tone="info">
            {approvedEdit ? (
              <span className="inline-flex flex-wrap items-center gap-x-2">
                {APPROVED_EDIT_SHORT}
                <InfoTip label="Trường nào sửa được" text={APPROVED_EDIT_TEXT} />
              </span>
            ) : (
              'Lớp đang chờ duyệt: chỉ sửa được Time Table.'
            )}
          </Alert>
        )}

        {missingFrame && (
          <Alert tone="warning">
            Môn/khối này chưa có khung chương trình, tạo ở{' '}
            <FromLink
              to="/crm/cau-hinh/khung-chuong-trinh"
              className="font-medium text-link hover:underline"
            >
              Cấu hình › Khung chương trình
            </FromLink>
            .
          </Alert>
        )}

        <div className="grid grid-cols-1 gap-x-10 gap-y-6 lg:grid-cols-2">
          <DetailSection title="Thông tin chung">
            {readOnly('Mã lớp', record?.code ?? 'Tự cấp khi lưu')}
            {/* Mã cũ có phần cá nhân (lớp riêng): chỉ hiện phần mã, khoá ô; giá trị gốc giữ nguyên khi lưu (khoá nạp lại). */}
            {!legacyRefEditable(form.legacyRef, access.isAdmin === true)
              ? readOnly('Mã lớp cũ (Sheet)', maCuHienThi(form.legacyRef) ?? '')
              : input({
                  label: 'Mã lớp cũ (Sheet)',
                  value: form.legacyRef,
                  locked: !infoOpen,
                  onChange: (v) => set('legacyRef', v),
                })}
            {select({
              label: 'Cơ sở',
              required: true,
              errorKey: 'branchId',
              locked: editing,
              value: form.branchId,
              options: branchOptions,
              onChange: (v) =>
                setForm({
                  ...form,
                  branchId: v,
                  cskhId: '',
                  groupId: '',
                  slots: form.slots.map((s) => ({
                    ...s,
                    teacherId: '',
                    assistantId: '',
                    roomId: '',
                  })),
                }),
            })}
            {select({
              label: 'Năm học',
              required: true,
              errorKey: 'yearCode',
              locked: editing,
              value: form.yearCode,
              options: years,
              onChange: (v) => set('yearCode', v),
            })}
            {select({
              label: 'Môn học',
              required: true,
              errorKey: 'subjectCode',
              locked: editing,
              value: form.subjectCode,
              options: opts('SUBJECT'),
              onChange: (v) => set('subjectCode', v),
            })}
            {select({
              label: 'Khối',
              required: true,
              errorKey: 'gradeCode',
              locked: editing,
              value: form.gradeCode,
              options: opts('GRADE'),
              onChange: (v) => setForm({ ...form, gradeCode: v, groupId: '' }),
            })}
            {/* Anh Trường 01/12: «Phân loại» chỉ Cơ bản / Nâng cao cho MỌI lớp (lớp riêng lưu ở private_type_code, mig 771);
                Lớp riêng chọn ở «Hình thức tổ chức». */}
            {select({
              label: 'Phân loại',
              required: true,
              errorKey: 'typeCode',
              locked: editing,
              value: shownType(form),
              options: classTypeOptions(opts('CLASS_TYPE')),
              ...(org === 'RIENG' ? { hint: PRIVATE_TYPE_NOTE } : {}),
              onChange: (v) =>
                setForm(
                  org === 'RIENG' ? { ...form, privateTypeCode: v } : { ...form, typeCode: v },
                ),
            })}
            {form.typeCode !== PRIVATE_TYPE &&
              select({
                label: 'Trình độ',
                required: true,
                errorKey: 'levelCode',
                locked: editing,
                value: form.levelCode,
                options: opts('LEVEL'),
                onChange: (v) => set('levelCode', v),
              })}
            {select({
              label: 'Hình thức học',
              required: true,
              errorKey: 'deliveryModeCode',
              locked: !infoOpen,
              value: form.deliveryModeCode,
              options: opts('CLASS_DELIVERY'),
              onChange: (v) => set('deliveryModeCode', v),
            })}
            {/* Anh Trường 01/12 (thay «Tổ chức lớp» tự suy của 20/11): ô chọn Lớp chung / Lớp riêng. */}
            {select({
              label: 'Hình thức tổ chức',
              required: true,
              locked: editing,
              value: org,
              options: ORG_OPTIONS,
              onChange: (v) => {
                const next = v === 'RIENG' || v === 'CHUNG' ? v : '';
                setOrgPick(next);
                setForm({ ...form, ...applyOrg(form, next) });
              },
            })}
          </DetailSection>

          <div className="flex min-w-0 flex-col gap-6">
            <DetailSection title="Thời gian và địa điểm">
              {select({
                label: 'Khung chương trình',
                errorKey: 'curriculumRef',
                locked: !infoOpen,
                value: form.curriculumRef,
                options: frameOptions,
                // Q-158 (anh chốt 23/12): tạm thời khung chương trình không bắt buộc.
                hint: 'Không bắt buộc. Chọn môn, khối, phân loại, năm học trước; khung lấy ở Cấu hình, Khung chương trình.',
                onChange: (v) => setForm({ ...form, curriculumRef: v, startLesson: '' }),
              })}
              {select({
                label: 'Bài bắt đầu',
                locked: !infoOpen,
                disabled: frameId === '',
                value: form.startLesson,
                options: lessonOptions,
                onChange: (v) => set('startLesson', v),
              })}
              {input({
                label: 'Tổng số buổi',
                required: true,
                errorKey: 'totalSessions',
                type: 'number',
                min: 1,
                locked: !full,
                value: form.totalSessions,
                onChange: (v) => set('totalSessions', v),
              })}
              {input({
                label: 'Ngày bắt đầu',
                required: true,
                errorKey: 'startDate',
                type: 'date',
                locked: !full,
                value: form.startDate,
                onChange: (v) =>
                  setForm({
                    ...form,
                    startDate: v,
                    slots: form.slots.map((s) => ({
                      ...s,
                      firstDate: firstDateOnOrAfter(v, s.weekday) || s.firstDate,
                    })),
                  }),
              })}
              {readOnly('Kết thúc dự kiến', endText)}
              {readOnly('Lịch học', summary.schedule)}
              {readOnly('Phòng học', summary.rooms)}
            </DetailSection>
            <DetailSection title="Giáo viên và trợ giảng">
              {readOnly('Giáo viên', summary.teachers)}
              {readOnly('Trợ giảng', summary.assistants)}
            </DetailSection>
            <DetailSection title="Vận hành và chăm sóc khách hàng">
              {select({
                label: 'CSKH phụ trách',
                locked: !infoOpen,
                value: form.cskhId,
                options: (opt?.cskh ?? []).map((u) => ({ value: u.id, label: u.name })),
                placeholder: '— Chọn CSKH —',
                onChange: (v) => set('cskhId', v),
              })}
              {input({
                label: 'Sĩ số tối đa',
                locked: !infoOpen,
                type: 'number',
                min: 0,
                errorKey: 'maxStudents',
                hint: '0 hoặc để trống là không giới hạn',
                value: form.maxStudents,
                onChange: (v) => set('maxStudents', v),
              })}
              {readOnly('Sĩ số hiện tại', recordSizeText(record?.students ?? []))}
            </DetailSection>
          </div>
        </div>

        {(!editing ||
          (infoOpen && (GROUP_SUBJECTS.includes(form.subjectCode) || initial.groupId !== ''))) && (
          <section aria-labelledby="lop3-group" className="flex flex-col gap-2">
            <h3
              id="lop3-group"
              className="text-caption font-semibold tracking-wide text-fg-muted uppercase"
            >
              Nhóm lớp (tuỳ chọn)
            </h3>
            <div role="radiogroup" aria-label="Nhóm lớp" className="flex flex-wrap gap-3">
              {(
                [
                  ['NONE', 'Không thuộc nhóm'],
                  ['EXISTING', 'Gắn vào nhóm có sẵn'],
                  ['NEW', 'Tạo nhóm mới'],
                ] as const
              )
                // Tạo nhóm mới cần quyền Lớp · Tạo (app.create_class_group).
                .filter(([value]) => value !== 'NEW' || access.can('CLASS', 'TAO'))
                .map(([value, label]) => (
                  <label key={value} className="flex items-center gap-1.5">
                    <input
                      type="radio"
                      name="group-mode"
                      checked={form.groupMode === value}
                      onChange={() => set('groupMode', value)}
                    />
                    {label}
                  </label>
                ))}
            </div>
            {err('groupMode') && (
              <p role="alert" className="text-caption text-on-danger-subtle">
                {err('groupMode')}
              </p>
            )}
            <dl className="max-w-2xl">
              {form.groupMode === 'EXISTING' &&
                select({
                  label: 'Nhóm có sẵn (cùng cơ sở, cùng khối)',
                  errorKey: 'groupId',
                  value: form.groupId,
                  options: groupsForGrade.map((g) => ({
                    value: g.id,
                    label: g.name ?? 'Nhóm chưa đặt tên chung',
                  })),
                  placeholder: '— Chọn nhóm —',
                  onChange: (v) => set('groupId', v),
                })}
              {form.groupMode === 'NEW' &&
                input({
                  label: 'Tên chung của nhóm',
                  hint: 'Không bắt buộc. Chỉ là tham chiếu (ví dụ tên cũ 9M1), hiện nhỏ dưới mã lớp.',
                  value: form.groupName,
                  onChange: (v) => set('groupName', v),
                })}
            </dl>
            <p className="text-caption text-fg-muted">
              Nhóm không có mã riêng; chỉ môn {GROUP_SUBJECTS.join(', ')} (Đại, Hình). Mỗi lớp trong
              nhóm vẫn độc lập.
            </p>
          </section>
        )}

        <section aria-labelledby="lop3-tt" className="flex flex-col gap-3">
          <h3
            id="lop3-tt"
            className="text-caption font-semibold tracking-wide text-fg-muted uppercase"
          >
            Time Table
          </h3>
          {approvedEdit && (
            <div className="flex flex-wrap items-end gap-3">
              <dl className="w-full max-w-2xl">
                {input({
                  label: 'Áp dụng thay đổi Time Table từ ngày',
                  required: timetableChanged,
                  hint: 'Chỉ cần chọn khi đổi khung giờ, giáo viên, trợ giảng, phòng hoặc cách lặp.',
                  errorKey: 'applyFrom',
                  type: 'date',
                  value: form.applyFrom,
                  onChange: (v) => {
                    set('applyFrom', v);
                    setPreview(null);
                  },
                })}
              </dl>
              <p className="w-full text-caption text-fg-muted">
                Buổi trước ngày này và buổi đã diễn ra giữ nguyên. Buổi đã chỉnh lẻ tay cũng giữ.
              </p>
              <Button onClick={() => void previewChange()} disabled={!form.applyFrom || busy}>
                Xem trước số buổi đổi
              </Button>
              {preview && <TimetableChangePreview preview={preview} />}
            </div>
          )}
          <ClassTimeTable
            rows={form.slots}
            day={dayTab}
            onDayChange={setDayTab}
            rowKey={(x) => x.key}
            cells={slotCells(opt, setSlot)}
            action={(x) => (
              <Button
                size="sm"
                onClick={() =>
                  setForm((f) => ({ ...f, slots: f.slots.filter((y) => y.key !== x.key) }))
                }
              >
                Xoá
              </Button>
            )}
            below={(x) =>
              err(`slot-${x.key}`) || longSlotWarning(x.start, x.end) ? (
                <SlotNote slot={x} error={err(`slot-${x.key}`)} />
              ) : null
            }
            errorCount={(day) =>
              form.slots.filter((x) => x.weekday === day && err(`slot-${x.key}`) !== undefined)
                .length
            }
            footer={(day) => (
              <Button
                size="sm"
                icon="plus"
                aria-label={`Thêm khung giờ ${WEEKDAY_LABEL[day] ?? ''}`}
                onClick={() =>
                  setForm((f) => ({ ...f, slots: [...f.slots, newSlot(day, f.startDate)] }))
                }
              >
                Thêm khung giờ
              </Button>
            )}
          />
          <p className="text-caption text-fg-muted">
            {/* Soi UX Đào tạo dòng 118: câu «Lưu nháp xong, bấm Trình» chỉ đúng khi lớp chưa trình (tạo mới, Nháp, Từ chối). */}
            {(!record || record.status_code === 'NHAP' || record.status_code === 'TU_CHOI') &&
              'Lưu nháp xong, bấm Trình ở màn lớp. Trình lớp bắt buộc có Time Table. '}
            Khung lặp mỗi 2 tuần thì «Buổi đầu» quyết định tuần nào có buổi.
          </p>
        </section>
      </div>
    </RecordDetail>
  );
}

type SlotOptions = Parameters<typeof PersonCell>[0]['people'];

/** Ô sửa ngay trong dòng của Time Table; tên đọc của ô gắn thứ để phân biệt giữa các tab. */
function slotCells(
  opt: { teachers: SlotOptions; assistants: SlotOptions; rooms: SlotOptions } | undefined,
  setSlot: (key: string, patch: Partial<SlotDraft>) => void,
): TimeTableCells<SlotDraft> {
  const label = (s: SlotDraft, field: string) => `${WEEKDAY_LABEL[s.weekday] ?? ''} ${field}`;
  const input = (
    s: SlotDraft,
    name: string,
    type: 'time' | 'date',
    value: string,
    patch: (v: string) => Partial<SlotDraft>,
  ) => (
    <input
      type={type}
      className={INPUT_CLASS}
      value={value}
      onChange={(e) => setSlot(s.key, patch(e.target.value))}
      aria-label={label(s, name)}
    />
  );
  const person = (
    s: SlotDraft,
    name: string,
    value: string,
    people: SlotOptions,
    patch: (v: string) => Partial<SlotDraft>,
  ) => (
    <div className="w-44">
      <PersonCell
        label={label(s, name)}
        value={value}
        people={people}
        onChange={(v) => setSlot(s.key, patch(v))}
      />
    </div>
  );
  return {
    time: (s) => (
      <div className="flex items-center gap-1">
        <div className="w-28">
          {input(s, 'giờ bắt đầu', 'time', s.start, (start) => ({ start }))}
        </div>
        <span aria-hidden="true">–</span>
        <div className="w-28">{input(s, 'giờ kết thúc', 'time', s.end, (end) => ({ end }))}</div>
      </div>
    ),
    teacher: (s) =>
      person(s, 'giáo viên', s.teacherId, opt?.teachers ?? [], (teacherId) => ({ teacherId })),
    assistant: (s) =>
      person(s, 'trợ giảng', s.assistantId, opt?.assistants ?? [], (assistantId) => ({
        assistantId,
      })),
    room: (s) => person(s, 'phòng', s.roomId, opt?.rooms ?? [], (roomId) => ({ roomId })),
    repeat: (s) => (
      <span className="flex items-center gap-1">
        Mỗi
        <span className="w-16">
          <input
            type="number"
            min={1}
            className={INPUT_CLASS}
            value={s.repeatWeeks}
            onChange={(e) => setSlot(s.key, { repeatWeeks: e.target.value })}
            aria-label={label(s, 'cách lặp (tuần)')}
          />
        </span>
        tuần
      </span>
    ),
    first: (s) => (
      <div className="w-40">
        {input(s, 'buổi đầu', 'date', s.firstDate, (firstDate) => ({ firstDate }))}
      </div>
    ),
  };
}

function SlotNote({ slot, error }: { slot: SlotDraft; error: string | undefined }) {
  if (error)
    return (
      <span role="alert" className="text-on-danger-subtle">
        {error}
      </span>
    );
  const warning = longSlotWarning(slot.start, slot.end);
  if (!warning) return null;
  return (
    <span role="status" className="text-on-warning-subtle">
      {warning}
    </span>
  );
}

function PersonCell({
  label,
  value,
  people,
  onChange,
}: {
  label: string;
  value: string;
  people: {
    id: string;
    name: string;
    has_profile?: boolean | undefined;
    subject_names?: string[] | undefined;
    grade_names?: string[] | undefined;
  }[];
  onChange: (v: string) => void;
}) {
  return (
    <select
      className={INPUT_CLASS}
      aria-label={label}
      value={value}
      onChange={(e) => onChange(e.target.value)}
    >
      <option value="">— Chọn —</option>
      {people.map((p) => (
        <option key={p.id} value={p.id}>
          {teacherOptionLabel(p)}
        </option>
      ))}
    </select>
  );
}
