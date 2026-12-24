// CSN-03 Tạo mới ticket (đề nghị, khiếu nại): biểu mẫu tiếp nhận. Ticket giáo viên do giáo viên tạo từ cổng Giáo viên, không ở đây.
// Mã cấp tự động khi lưu (AS-01); hạn phản hồi, hạn xử lý tính ở máy chủ lúc tạo (AS-07).

import { useEffect, useMemo, useState } from 'react';
import { useLocation, useNavigate, useSearchParams } from 'react-router';
import { useCrumbTail } from '../../layout/CrumbTail';
import { errorOf, useDb } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { DetailField, DetailSection, RecordDetail } from '../../record/Detail';
import { Alert, Spinner } from '../../ui/Feedback';
import { INPUT_CLASS, TEXTAREA_CLASS } from '../../ui/Field';
import { Combobox } from '../../ui/Inputs';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { useLeadCatalogs } from '../lead/useCatalogs';
import {
  EMPTY_TICKET_DRAFT,
  buildCreatePayload,
  groupsOf,
  subgroupsOf,
  validateTicketDraft,
  type TicketDraft,
} from './ticketCreate';
import { createTicket, useTicketCategories } from './useTicketData';
import { useNavigateFrom } from '../../layout/crumbTrail';
import {
  toEnrollmentOption,
  toPersonOption as toOption,
  toSenderOption,
  useSenderOptions,
  useParentChildren,
  usePeople,
  useStudentEnrollments,
} from './ticketPeople';
import { needsEnrollment, priorityPlaceholder } from './ticketCreate';
import { taskFeatureOffMessage } from '../phieu/taskFeature';
import { useAccess } from '../../nav/AccessContext';
import { useAuth } from '../../lib/auth/authContext';

export function TicketCreatePage() {
  const supabase = useDb();
  const navigate = useNavigate();
  const location = useLocation();
  const openFrom = useNavigateFrom();
  const catalogs = useLeadCatalogs();
  const categories = useTicketCategories();
  // Mở từ nút «Tạo ticket hoàn tiền» của Đơn hàng (BH05_huy_chan): điền sẵn phụ huynh (tìm theo mã) và nhóm Hoàn tiền; người dùng sửa được.
  const [query] = useSearchParams();
  const [draft, setDraft] = useState<TicketDraft>(() => ({
    ...EMPTY_TICKET_DRAFT,
    parentId: query.get('phu-huynh') ?? '',
    groupCode: query.get('nhom') ?? '',
    // Mở từ nút «Tạo ticket đề nghị» của khiếu nại (CSN03_khieu_nai_co_con): đề nghị con gắn khiếu nại gốc.
    ...(query.get('lien-quan')
      ? { type: 'DN' as const, relatedTicketId: query.get('lien-quan') ?? '' }
      : {}),
  }));
  const [errors, setErrors] = useState<ReturnType<typeof validateTicketDraft>>({});
  const [saving, setSaving] = useState(false);
  const [failure, setFailure] = useState<string | null>(null);
  // Id ticket vừa tạo: có thì bỏ cờ "chưa lưu" rồi mới chuyển trang (không hỏi Rời trang).
  const [createdId, setCreatedId] = useState<string | null>(null);
  const [parentQuery, setParentQuery] = useState(query.get('ma') ?? '');
  const [studentQuery, setStudentQuery] = useState('');
  const parentQ = useDebounced(parentQuery).trim();
  const studentQ = useDebounced(studentQuery).trim();
  const parents = useSenderOptions(parentQ);
  // Đã chọn phụ huynh thì ô Học sinh chỉ gợi ý con của phụ huynh đó; chưa chọn thì tìm mọi học sinh (soi UX CSKH 22/12, dòng 12).
  const children = useParentChildren(draft.parentId);
  const students = usePeople('list_students', studentQ, draft.parentId === '');
  const childList = children.data?.children;
  // Phụ huynh chỉ có một con: tự điền học sinh (dòng 12). Suy ra từ dữ liệu, không ghi đè lựa chọn của người dùng.
  const onlyChild = draft.parentId !== '' && childList?.length === 1 ? childList[0]?.id : undefined;
  const studentId = draft.studentId !== '' ? draft.studentId : (onlyChild ?? '');
  const form: TicketDraft = { ...draft, studentId };
  const enrollments = useStudentEnrollments(studentId);
  const access = useAccess();
  const { claims } = useAuth();
  // Ticket lấy cơ sở của người tạo (app.create_ticket: app.current_branch_id()); hiện trước khi lưu (dòng 13).
  const branchCode = claims?.branchCode ?? null;
  useCrumbTail('Tạo mới');
  useEffect(() => {
    // Trang vừa tạo thay chỗ biểu mẫu trên đường dẫn: giữ nguyên đường dẫn gốc.
    if (createdId !== null)
      void navigate(`/crm/ticket/${createdId}`, { state: location.state as unknown });
  }, [createdId, navigate, location.state]);

  const all = categories.data ?? [];
  const category = all.find((c) => c.code === draft.categoryCode) ?? null;
  const set = <K extends keyof TicketDraft>(key: K, value: TicketDraft[K]) =>
    setDraft((d) => ({ ...d, [key]: value }));

  const parentOptions = useMemo(
    () => (parents.data?.rows ?? []).map(toSenderOption),
    [parents.data],
  );
  const studentOptions = useMemo(
    () =>
      draft.parentId !== ''
        ? (childList ?? []).map(toOption)
        : (students.data?.rows ?? []).map(toOption),
    [draft.parentId, childList, students.data],
  );
  const enrollmentRows = enrollments.data?.rows;
  const enrollmentOptions = useMemo(
    () => (enrollmentRows ?? []).map(toEnrollmentOption),
    [enrollmentRows],
  );
  const pickStudent = (id: string) =>
    setDraft((d) => ({ ...d, studentId: id, enrollmentId: '', classId: '' }));
  const pickEnrollment = (id: string) =>
    setDraft((d) => ({
      ...d,
      enrollmentId: id,
      classId: enrollmentRows?.find((e) => e.id === id)?.class_id ?? '',
    }));

  // Nhóm con có nghiệp vụ mà phân hệ đang tắt ở cơ sở: báo ngay khi chọn, không đợi lưu xong (dòng 14).
  const featureOff = category?.business_type
    ? taskFeatureOffMessage(category.business_type, access.featureOnAt, branchCode)
    : null;

  if (categories.isPending) return <Spinner label="Đang tải biểu mẫu…" />;

  const save = async () => {
    const found = validateTicketDraft(form, category);
    setErrors(found);
    if (Object.keys(found).length > 0) return;
    setSaving(true);
    setFailure(null);
    try {
      const created = await createTicket(supabase, buildCreatePayload(form));
      setCreatedId(created.id);
    } catch (cause) {
      setFailure(errorOf(cause).message);
    } finally {
      setSaving(false);
    }
  };

  return (
    <RecordDetail
      kind="Ticket"
      title=""
      mode="create"
      dirty={createdId === null && JSON.stringify(draft) !== JSON.stringify(EMPTY_TICKET_DRAFT)}
      saving={saving}
      onEdit={() => undefined}
      onSave={() => void save()}
      onCancel={() => openFrom('/crm/ticket')}
      aside={null}
    >
      {failure && <Alert tone="danger">{failure}</Alert>}
      {/* Hai cột chỉ khi thân bản ghi đủ rộng (theo khung chứa, không theo màn): có cột phải 380 px thì ở 1294 px thân chỉ ~600 px, một cột. */}
      <div className="@container">
        <div className="grid grid-cols-1 gap-x-10 gap-y-6 @3xl:grid-cols-2">
          <DetailSection title="Thông tin ticket">
            <DetailField
              label="Mã"
              mode="create"
              value=""
              editor={<span className="text-fg-muted">Cấp tự động, không sửa được.</span>}
            />
            <DetailField
              label="Loại"
              hint="Đổi loại khi tiếp nhận được, có ghi nhật ký."
              required
              mode="create"
              value=""
              editor={
                <OptionalSelect
                  label="Loại"
                  value={draft.type}
                  onChange={(v) =>
                    setDraft((d) => ({
                      ...d,
                      type: v === 'KN' ? 'KN' : 'DN',
                      groupCode: '',
                      categoryCode: '',
                    }))
                  }
                  options={[
                    { value: 'DN', label: 'Đề nghị' },
                    { value: 'KN', label: 'Khiếu nại' },
                  ]}
                  placeholder="Chọn loại"
                />
              }
            />
            <DetailField
              label="Tiêu đề"
              required
              mode="create"
              value=""
              error={errors.title}
              editor={
                <input
                  aria-label="Tiêu đề"
                  value={draft.title}
                  onChange={(e) => set('title', e.target.value)}
                  className={INPUT_CLASS}
                />
              }
            />
            <DetailField
              label="Kênh"
              required
              mode="create"
              value=""
              error={errors.channel}
              editor={
                <OptionalSelect
                  label="Kênh"
                  value={draft.channel}
                  onChange={(v) => set('channel', v)}
                  // Kênh hệ thống (vd «Phụ huynh không đồng ý») chỉ do hệ thống ghi: không cho chọn tay (cột applies_to không có TICKET_TAY).
                  options={catalogs.optionsFor('TICKET_CHANNEL', 'TICKET_TAY')}
                  placeholder="Chọn kênh"
                />
              }
            />
            <DetailField
              label="Người gửi"
              hint="Nhân viên tạo hộ vẫn ghi người gửi thật."
              required
              mode="create"
              value=""
              error={errors.parentId}
              editor={
                <Combobox
                  label="Phụ huynh"
                  // Kiểm staging 23/12: nhãn trái của dòng đã ghi; nhãn nhỏ trên ô lặp lại («Học sinh» hai lần).
                  compact
                  // Soi UX CSKH dòng 47: chọn xong vẫn thấy mã, cơ sở, con (phụ huynh trùng tên).
                  showSelectedHint
                  options={parentOptions}
                  value={draft.parentId ? [draft.parentId] : []}
                  onChange={(v) =>
                    setDraft((d) => ({
                      ...d,
                      parentId: v[0] ?? '',
                      studentId: '',
                      enrollmentId: '',
                      classId: '',
                    }))
                  }
                  onSearch={setParentQuery}
                  loading={parents.isFetching}
                  placeholder="Tìm phụ huynh theo tên, số điện thoại, mã"
                />
              }
            />
            <DetailField
              label="Nhóm"
              required
              mode="create"
              value=""
              editor={
                <OptionalSelect
                  label="Nhóm"
                  value={draft.groupCode}
                  onChange={(v) => setDraft((d) => ({ ...d, groupCode: v, categoryCode: '' }))}
                  options={groupsOf(all, draft.type).map((c) => ({ value: c.code, label: c.name }))}
                  placeholder="Chọn nhóm"
                />
              }
            />
            <DetailField
              label="Nhóm con"
              required
              mode="create"
              value=""
              error={errors.categoryCode}
              editor={
                <OptionalSelect
                  label="Nhóm con"
                  value={draft.categoryCode}
                  onChange={(v) => set('categoryCode', v)}
                  options={subgroupsOf(all, draft.groupCode).map((c) => ({
                    value: c.code,
                    label: c.name,
                  }))}
                  placeholder="Chọn nhóm con"
                  disabled={draft.groupCode === ''}
                />
              }
            />
            {featureOff && (
              <Alert tone="warning">
                {featureOff} Ticket vẫn tạo được; nghiệp vụ sẽ phải đóng làm tay.
              </Alert>
            )}
            <DetailField
              label="Mô tả"
              required
              mode="create"
              value=""
              error={errors.description}
              editor={
                <textarea
                  aria-label="Mô tả"
                  rows={4}
                  value={draft.description}
                  onChange={(e) => set('description', e.target.value)}
                  className={TEXTAREA_CLASS}
                />
              }
            />
          </DetailSection>
          <DetailSection title="Liên kết và mức độ">
            <DetailField
              label="Cơ sở"
              hint="Cơ sở của người tạo ticket."
              mode="view"
              value={access.branchName(branchCode) ?? '—'}
            />
            <DetailField
              label="Học sinh"
              required={category?.requires_student === true}
              mode="create"
              value=""
              error={errors.studentId}
              editor={
                <Combobox
                  label="Học sinh"
                  // Kiểm staging 23/12: nhãn trái của dòng đã ghi; nhãn nhỏ trên ô lặp lại («Học sinh» hai lần).
                  compact
                  options={studentOptions}
                  value={studentId ? [studentId] : []}
                  onChange={(v) => pickStudent(v[0] ?? '')}
                  {...(draft.parentId === '' ? { onSearch: setStudentQuery } : {})}
                  loading={draft.parentId === '' ? students.isFetching : children.isFetching}
                  placeholder={
                    draft.parentId === '' ? 'Tìm học sinh theo tên, mã' : 'Chọn con của phụ huynh'
                  }
                />
              }
            />
            <DetailField
              label="Ghi danh"
              hint={
                studentId === ''
                  ? 'Chọn học sinh trước.'
                  : needsEnrollment(category) && !draft.enrollmentId
                    ? 'Nên chọn: phiếu nghiệp vụ của nhóm con này cần ghi danh.'
                    : undefined
              }
              mode="create"
              value=""
              error={errors.enrollmentId}
              editor={
                <Combobox
                  label="Ghi danh"
                  // Kiểm staging 23/12: nhãn trái của dòng đã ghi; nhãn nhỏ trên ô lặp lại («Học sinh» hai lần).
                  compact
                  options={enrollmentOptions}
                  value={draft.enrollmentId ? [draft.enrollmentId] : []}
                  onChange={(v) => pickEnrollment(v[0] ?? '')}
                  loading={enrollments.isFetching}
                  disabled={studentId === ''}
                  placeholder="Chọn ghi danh"
                />
              }
            />
            <DetailField
              label="Mức độ"
              hint={
                category?.default_priority
                  ? `mặc định ${catalogs.name('TICKET_PRIORITY', category.default_priority) ?? ''}`
                  : undefined
              }
              mode="create"
              value=""
              editor={
                <OptionalSelect
                  label="Mức độ"
                  value={draft.priority}
                  onChange={(v) => set('priority', v)}
                  options={catalogs.options('TICKET_PRIORITY')}
                  // Soi UX CS-03 dòng 15: «Theo nhóm con» không nói là mức gì; ghi luôn mức suy ra.
                  placeholder={priorityPlaceholder(
                    category?.default_priority
                      ? catalogs.name('TICKET_PRIORITY', category.default_priority)
                      : null,
                  )}
                />
              }
            />
          </DetailSection>
        </div>
      </div>
    </RecordDetail>
  );
}
