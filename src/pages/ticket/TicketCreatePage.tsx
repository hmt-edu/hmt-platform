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
import { toPersonOption as toOption, usePeople } from './ticketPeople';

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
  const parents = usePeople('list_parents', parentQ, true);
  const students = usePeople('list_students', studentQ, true);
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

  const parentOptions = useMemo(() => (parents.data?.rows ?? []).map(toOption), [parents.data]);
  const studentOptions = useMemo(() => (students.data?.rows ?? []).map(toOption), [students.data]);

  if (categories.isPending) return <Spinner label="Đang tải biểu mẫu…" />;

  const save = async () => {
    const found = validateTicketDraft(draft, category);
    setErrors(found);
    if (Object.keys(found).length > 0) return;
    setSaving(true);
    setFailure(null);
    try {
      const created = await createTicket(supabase, buildCreatePayload(draft));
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
                  options={parentOptions}
                  value={draft.parentId ? [draft.parentId] : []}
                  onChange={(v) => set('parentId', v[0] ?? '')}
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
              label="Học sinh"
              required={category?.requires_student === true}
              mode="create"
              value=""
              error={errors.studentId}
              editor={
                <Combobox
                  label="Học sinh"
                  options={studentOptions}
                  value={draft.studentId ? [draft.studentId] : []}
                  onChange={(v) => set('studentId', v[0] ?? '')}
                  onSearch={setStudentQuery}
                  loading={students.isFetching}
                  placeholder="Tìm học sinh theo tên, mã"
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
                  placeholder="Theo nhóm con"
                />
              }
            />
          </DetailSection>
        </div>
      </div>
    </RecordDetail>
  );
}
