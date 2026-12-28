// KH-05 Học sinh (hồ sơ 360°, khuôn K06): thông tin, ghi danh và lớp, điểm danh, điểm kiểm tra, phiếu kiểm tra đầu vào; nút liên kết có số đếm;
// ghi chú và hoạt động (Chatter). Mọi tab bấm được và luôn hiện đủ cột (khung KH05_*). Không có Tạo tay (R-CRM-27). Sửa (KH-06) gọi update_student; cơ sở tiếp nhận chỉ xem (R-CRM-28). Tạo ticket chưa làm: hiện mờ kèm chú thích. Tài khoản app học sinh: xem StudentAccount.
// Giáo viên được phân công xem hồ sơ trong lớp mình nhưng không thấy SĐT phụ huynh (R-GV-13): máy chủ trả null.
import { useState } from 'react';
import { MergeDialog } from '../../features/merge/MergeDialog';
import { formatPhone } from '../lead/leadFormat';
import { Link, useNavigate, useParams } from 'react-router';
import { useCrumbTail } from '../../layout/CrumbTail';
import { Button } from '../../ui/Button';
import { HmtError, errorOf, rpc, useDb } from '../../lib/db';
import { useAccess } from '../../nav/AccessContext';
import { INPUT_CLASS, TextAreaField } from '../../ui/Field';
import { DateInput } from '../../ui/Inputs';
import { useToast } from '../../ui/toastContext';
import { dateToIso, isoToDate } from '../lead/leadRecord';
import { formatDate, formatDateTime } from '../../lib/format';
import { RecordChatter } from '../../features/chatter/RecordChatter';
import { RecordSummary } from '../../features/record360/RecordSummary';
import { engagementTag, type FlagTarget } from '../../features/record360/summaryLogic';
import { useRecordSummary } from '../../features/record360/useRecordSummary';
import type { ChatterFocus } from '../../ui/Chatter';
import { DetailField, RecordDetail, type DetailMode } from '../../record/Detail';
import { Tag } from '../../ui/Data';
import { Spinner, StateView } from '../../ui/Feedback';
import { CustTabs } from './CustTabs';
import { CustTickets } from './CustTickets';
import { AppointmentTab, UpsaleTab } from './FollowUpTabs';
import { LegacyAttendanceTab } from './LegacyAttendanceTab';
import { useOpportunityAppointments } from '../../features/appointments/useRecordAppointments';
import { useLeadCatalogs } from '../lead/useCatalogs';
import { STUDENT_STATUS_LABEL, type StudentRecord } from './custTypes';
import { OverviewBlock, OverviewGrid } from './OverviewBlocks';
import {
  StudentAttendanceTab,
  StudentCareTab,
  StudentExamTab,
  StudentStudyTab,
} from './StudentTabs';
import { useComplaintCount, useOpenTicketCount } from './useCustTickets';
import { gradeText, parentPath, studentPath } from './custConfig';
import { useStudentAccount } from './StudentAccount';
import { usePrefetchStudentRecord } from './studentRecordPrefetch';
import { useRefreshCustomers, useStudentRecord } from './useCustData';
import { FromLink } from '../../layout/FromLink';
import { useFromState } from '../../layout/crumbTrail';
import { maCuTheoVai } from '../../lib/maCu';

const FORMAT = {
  labels: {
    full_name: 'Họ tên',
    birth_date: 'Ngày sinh',
    birth_year: 'Năm sinh',
    school: 'Trường học',
    goal: 'Mục tiêu',
  },
};

type StudentDraft = {
  full_name: string;
  birth_date: string;
  birth_year: string;
  school: string;
  goal: string;
};

function toStudentDraft(r: StudentRecord): StudentDraft {
  return {
    full_name: r.full_name,
    birth_date: r.birth_date ?? '',
    birth_year: r.birth_year === null ? '' : String(r.birth_year),
    school: r.school ?? '',
    goal: r.goal ?? '',
  };
}

export function StudentRecordPage() {
  const { id } = useParams();
  usePrefetchStudentRecord(id);
  const query = useStudentRecord(id);
  if (query.isPending) {
    return (
      <div className="flex min-h-40 items-center justify-center p-4">
        <Spinner />
      </div>
    );
  }
  if (query.isError) {
    const code = query.error instanceof HmtError ? query.error.code : '';
    return (
      <StateView
        kind={
          code === 'HMT_KHONG_CO_QUYEN'
            ? 'forbidden'
            : code === 'HMT_KHONG_TIM_THAY'
              ? 'not-found'
              : 'error'
        }
        title={
          code === 'HMT_KHONG_CO_QUYEN'
            ? 'Bạn không có quyền xem học sinh này'
            : code === 'HMT_KHONG_TIM_THAY'
              ? 'Không tìm thấy học sinh'
              : 'Không tải được học sinh'
        }
        actions={
          <>
            {/* duong-dan-menu: không tải được bản ghi, về danh sách chung */}
            <Link to="/crm/hoc-sinh" className="font-medium text-link hover:underline">
              Về danh sách Học sinh
            </Link>
            {code === '' && <Button onClick={() => void query.refetch()}>Thử lại</Button>}
          </>
        }
      >
        {errorOf(query.error).message}
      </StateView>
    );
  }
  return <StudentView key={query.data.id} record={query.data} />;
}

function StudentView({ record }: { record: StudentRecord }) {
  const refresh = useRefreshCustomers();
  const navigate = useNavigate();
  const fromState = useFromState();
  const [tab, setTab] = useState('overview');
  const [focus, setFocus] = useState<ChatterFocus | undefined>();
  useCrumbTail(`${record.full_name} · ${record.code}`);
  const merged = record.record_status === 'DA_GOP';
  const access = useAccess();
  const supabase = useDb();
  const toast = useToast();
  const canEdit = access.can('STUDENT', 'SUA') && !merged;
  const canTickets = access.can('TICKET', 'XEM');
  const openTickets = useOpenTicketCount({ key: 'student_id', id: record.id }, canTickets);
  const complaints = useComplaintCount(record.id, canTickets);
  const [ticketType, setTicketType] = useState<string | undefined>();
  const account = useStudentAccount(record);
  const summary = useRecordSummary('STUDENT', record.id).data;
  const engagement =
    summary && 'engagement' in summary && summary.engagement
      ? engagementTag(summary.engagement)
      : null;
  const catalogs = useLeadCatalogs();
  const appointments = useOpportunityAppointments({
    opportunityId: '',
    branchId: '',
    label: `${record.code} · ${record.full_name}`,
    catalogs,
    canEdit: access.can('APPOINTMENT', 'SUA') && !merged,
    canCancel: access.can('APPOINTMENT', 'HUY') && !merged,
    refresh: async () => {
      await refresh();
    },
    upcomingOfCustomer: { key: 'student_id', id: record.id },
  });
  // Gộp trùng dùng quyền Duyệt (R-CRM-25); bản đã gộp chỉ đọc.
  const canMerge = access.can('STUDENT', 'DUYET') && !merged;
  const [mergeOpen, setMergeOpen] = useState(false);
  const [mode, setMode] = useState<DetailMode>('view');
  const [draft, setDraft] = useState<StudentDraft>(() => toStudentDraft(record));
  const [errors, setErrors] = useState<Partial<Record<keyof StudentDraft, string>>>({});
  const [saving, setSaving] = useState(false);
  const editing = mode !== 'view';
  const dirty = editing && JSON.stringify(draft) !== JSON.stringify(toStudentDraft(record));

  function startEdit() {
    setDraft(toStudentDraft(record));
    setErrors({});
    setMode('edit');
  }
  function set<K extends keyof StudentDraft>(key: K, value: StudentDraft[K]) {
    setDraft((d) => ({ ...d, [key]: value }));
  }
  async function save() {
    // Luật R-CRM-03, Đ165: họ tên và năm sinh bắt buộc; ngày sinh không bắt buộc.
    const found: Partial<Record<keyof StudentDraft, string>> = {};
    if (draft.full_name.trim() === '') found.full_name = 'Bắt buộc nhập họ tên';
    // Mig 1105: em nạp thiếu năm sinh (cờ của tệp) lưu được các trường khác khi năm sinh vẫn trống.
    if (draft.birth_year.trim() === '' && draft.birth_date === '' && !record.birth_year_missing)
      found.birth_year = 'Bắt buộc nhập năm sinh';
    setErrors(found);
    if (Object.keys(found).length > 0) return;
    setSaving(true);
    try {
      await rpc<null>(supabase, 'update_student', {
        p_id: record.id,
        p_data: {
          full_name: draft.full_name,
          birth_date: draft.birth_date === '' ? null : draft.birth_date,
          birth_year: draft.birth_year.trim() === '' ? null : Number(draft.birth_year),
          school: draft.school,
          goal: draft.goal,
        },
      });
      await refresh();
      setMode('view');
      toast({ title: 'Đã lưu.' });
    } catch (e) {
      const error = errorOf(e);
      if (error.code === 'HMT_HOC_SINH_TRUNG' || error.code === 'HMT_THIEU_HOC_SINH')
        setErrors((x) => ({ ...x, full_name: error.message }));
      else if (error.code === 'HMT_NAM_SINH_SAI')
        setErrors((x) => ({ ...x, birth_year: error.message }));
      else toast({ tone: 'danger', title: error.message });
    } finally {
      setSaving(false);
    }
  }

  function openChatter(target: 'note' | 'contacts') {
    setFocus((f) => ({ target, seq: (f?.seq ?? 0) + 1 }));
  }
  function openFlag(t: Exclude<FlagTarget, 'contacts'>) {
    // Học sinh không có tab Tài chính: nợ nằm ở hồ sơ phụ huynh.
    if (t === 'finance' && record.parent) {
      void navigate(parentPath(record.parent.id));
      return;
    }
    setTicketType(undefined);
    // «Cần kiểm giờ» mở tab Học tập (nhãn ở từng ghi danh).
    setTab(t === 'tickets' || t === 'upsale' || t === 'study' ? t : 'attendance');
  }

  return (
    <>
      <RecordDetail
        kind="Học sinh"
        title={`${record.full_name} · ${record.code}`}
        mode={mode}
        dirty={dirty}
        saving={saving}
        readOnly={!canEdit}
        onEdit={startEdit}
        onSave={() => void save()}
        onCancel={() => {
          setErrors({});
          setMode('view');
        }}
        onRefresh={() => refresh()}
        menu={{
          label: 'Hành động',
          items: [
            {
              kind: 'action',
              label: 'Sửa',
              onSelect: startEdit,
              ...(canEdit
                ? {}
                : {
                    unavailable: merged
                      ? 'Hồ sơ đã gộp chỉ xem được'
                      : 'Bạn không có quyền sửa học sinh',
                  }),
            },
            {
              kind: 'action',
              label: 'Gộp',
              onSelect: () => setMergeOpen(true),
              ...(canMerge
                ? {}
                : {
                    unavailable: merged
                      ? 'Hồ sơ đã gộp chỉ xem được'
                      : 'Bạn không có quyền gộp (cần quyền Duyệt)',
                  }),
            },
            {
              kind: 'action',
              label: 'Tạo ticket',
              onSelect: () => undefined,
              unavailable: 'Ticket chăm sóc làm sau',
            },
          ],
        }}
        summary={
          <RecordSummary
            entityType="STUDENT"
            entityId={record.id}
            readOnly={merged}
            onFlag={openFlag}
            onChatter={openChatter}
          />
        }
        smart={[
          {
            key: 'ghi-danh',
            label: 'Ghi danh',
            icon: 'training',
            count: record.counts.enrollments,
            hidden: !access.can('ENROLLMENT', 'XEM'),
            onOpen: () => setTab('study'),
          },
          {
            key: 'lop',
            label: 'Lớp',
            icon: 'classes',
            count: record.counts.classes,
            hidden: !access.can('CLASS', 'XEM'),
            onOpen: () => setTab('study'),
          },
          // Soi UX 22/12 (KH dòng 11, mig 981): lối sang cơ hội đang chăm sóc em; mở cơ hội gần nhất.
          {
            key: 'co-hoi',
            label: 'Cơ hội',
            icon: 'recruit',
            count: record.counts.opportunities ?? 0,
            hidden: !access.can('OPPORTUNITY', 'XEM'),
            ...(record.last_opportunity_id
              ? {
                  onOpen: () =>
                    void navigate(`/crm/co-hoi/${record.last_opportunity_id ?? ''}`, {
                      state: fromState,
                    }),
                }
              : { unavailable: 'Em chưa có cơ hội nào', onOpen: () => undefined }),
          },
          {
            key: 'phieu-test',
            label: 'Phiếu test',
            icon: 'examFlag',
            count: record.counts.tests,
            hidden: !access.can('STUDENT_TEST', 'XEM'),
            onOpen: () => setTab('exam'),
          },
          {
            key: 'ticket-mo',
            label: 'Ticket mở',
            icon: 'headset',
            count: openTickets ?? 0,
            hidden: openTickets === undefined,
            onOpen: () => {
              setTicketType(undefined);
              setTab('tickets');
            },
          },
          {
            key: 'khieu-nai',
            label: 'Khiếu nại',
            icon: 'warning',
            count: complaints ?? 0,
            hidden: complaints === undefined,
            onOpen: () => {
              setTicketType('KN');
              setTab('tickets');
            },
          },
          {
            key: 'phu-huynh',
            label: 'Phụ huynh',
            icon: 'user',
            count: record.parent ? 1 : 0,
            hidden: !record.parent || !access.can('PARENT', 'XEM'),
            onOpen: () => {
              if (record.parent) void navigate(parentPath(record.parent.id));
            },
          },
        ]}
        aside={
          <RecordChatter
            entityType="STUDENT"
            entityId={record.id}
            format={FORMAT}
            createdText="Tạo học sinh."
            canWrite={!merged}
            focus={focus}
            upcoming={access.can('APPOINTMENT', 'XEM') ? appointments.upcoming : undefined}
          />
        }
        asideLabel="Ghi chú và hoạt động"
      >
        {merged && (
          <p role="status" className="rounded-control bg-canvas p-3">
            Hồ sơ này đã gộp vào hồ sơ khác.{' '}
            {record.merged_into_id && (
              <FromLink
                className="font-medium text-link hover:underline"
                to={`/crm/hoc-sinh/${record.merged_into_id}`}
              >
                Mở hồ sơ đích
              </FromLink>
            )}
          </p>
        )}
        <div className="flex flex-wrap items-center gap-2">
          <Tag tone={record.status === 'DANG_HOC' ? 'success' : 'neutral'}>
            {STUDENT_STATUS_LABEL[record.status]}
          </Tag>
          {engagement && (
            <>
              <Tag tone={engagement.tone}>{engagement.label}</Tag>
              {engagement.reasons.length === 0 && (
                <span className="text-caption text-fg-muted">không có cảnh báo được tính</span>
              )}
              {engagement.reasons.map((r) => (
                <Button
                  key={r.target}
                  size="sm"
                  variant="text"
                  onClick={() =>
                    r.target === 'contacts' ? openChatter('contacts') : openFlag(r.target)
                  }
                >
                  {r.label}
                </Button>
              ))}
            </>
          )}
        </div>
        <CustTabs
          active={tab}
          onChange={setTab}
          tabs={[
            { key: 'overview', label: 'Tổng quan' },
            { key: 'study', label: 'Học tập' },
            { key: 'attendance', label: 'Điểm danh' },
            // Chat 12:16 25/12 mục 2: tên tab ngắn; tên đủ ở đầu nội dung tab (khung SOI2_KH05_diem_danh_cu).
            { key: 'legacy-attendance', label: 'Điểm danh cũ' },
            { key: 'exam', label: 'Điểm kiểm tra' },
            { key: 'care', label: 'Chăm sóc' },
            { key: 'tickets', label: 'Đề nghị & khiếu nại' },
            { key: 'upsale', label: 'Tái tục' },
            { key: 'appointments', label: 'Lịch hẹn' },
          ]}
        />
        {tab === 'overview' && (
          <OverviewGrid
            left={
              <>
                <OverviewBlock title="Thông tin cá nhân" mode={mode} order="order-1">
                  <DetailField
                    mode={mode}
                    label="Họ tên"
                    required
                    value={record.full_name}
                    error={errors.full_name ?? null}
                    editor={
                      <input
                        aria-label="Họ tên"
                        value={draft.full_name}
                        onChange={(e) => set('full_name', e.target.value)}
                        aria-invalid={errors.full_name ? true : undefined}
                        className={INPUT_CLASS}
                      />
                    }
                  />
                  <DetailField
                    mode={mode}
                    label="Ngày sinh"
                    value={record.birth_date ? formatDate(record.birth_date) : ''}
                    editor={
                      <DateInput
                        label="Ngày sinh"
                        value={isoToDate(draft.birth_date)}
                        onChange={(d) =>
                          setDraft((x) => ({
                            ...x,
                            birth_date: dateToIso(d),
                            birth_year: d ? String(d.getFullYear()) : x.birth_year,
                          }))
                        }
                      />
                    }
                  />
                  <DetailField
                    mode={mode}
                    label="Năm sinh"
                    required
                    value={record.birth_year ?? ''}
                    error={errors.birth_year ?? null}
                    editor={
                      <input
                        aria-label="Năm sinh"
                        inputMode="numeric"
                        value={draft.birth_year}
                        onChange={(e) => set('birth_year', e.target.value.replace(/\D/g, ''))}
                        aria-invalid={errors.birth_year ? true : undefined}
                        className={INPUT_CLASS}
                      />
                    }
                  />
                </OverviewBlock>
                <OverviewBlock title="Phụ huynh và liên hệ" mode={mode} order="order-3">
                  <DetailField
                    mode="view"
                    label="Phụ huynh"
                    value={
                      record.parent ? (
                        <FromLink
                          className="font-medium text-link hover:underline"
                          to={`/crm/phu-huynh/${record.parent.id}`}
                        >
                          {record.parent.full_name}
                        </FromLink>
                      ) : (
                        ''
                      )
                    }
                  />
                  <DetailField
                    mode="view"
                    label="SĐT phụ huynh"
                    value={formatPhone(record.parent?.phone ?? '')}
                  />
                </OverviewBlock>
                <OverviewBlock title="Hệ thống" mode={mode} order="order-5">
                  <DetailField
                    mode="view"
                    label="Mã cũ (Sheet)"
                    hint="chỉ xem, Admin sửa được"
                    value={maCuTheoVai(record.legacy_ref, access.isAdmin === true) ?? ''}
                  />
                  <DetailField
                    mode="view"
                    label="Cập nhật lần cuối"
                    value={formatDateTime(record.updated_at)}
                  />
                </OverviewBlock>
              </>
            }
            right={
              <>
                <OverviewBlock title="Học tập tại HMT" mode={mode} order="order-2">
                  <DetailField
                    mode="view"
                    label="Tình trạng"
                    hint="hệ thống tự đổi theo ghi danh"
                    value={STUDENT_STATUS_LABEL[record.status]}
                  />
                  <DetailField
                    mode="view"
                    label="Cơ sở tiếp nhận"
                    hint="chỉ Admin sửa"
                    value={record.branch_code}
                  />
                  <DetailField
                    mode="view"
                    label="Đang học tại"
                    hint="tự tính từ các lớp"
                    value={record.studying_at.join(', ')}
                  />
                  {/* Q-124 (mig 950, 951): khối tính từ năm sinh, chỉ xem. Mig 1103: em chưa có năm sinh thì khối theo file nạp. */}
                  <DetailField
                    mode="view"
                    label="Khối"
                    hint={
                      record.birth_year_missing
                        ? 'theo file nạp, bổ sung năm sinh'
                        : 'tự tính từ năm sinh'
                    }
                    value={
                      record.grade || record.birth_year_missing
                        ? gradeText(record.grade, record.birth_year_missing)
                        : ''
                    }
                  />
                  <DetailField
                    mode={mode}
                    label="Trường học"
                    value={record.school ?? ''}
                    editor={
                      <input
                        aria-label="Trường học"
                        value={draft.school}
                        onChange={(e) => set('school', e.target.value)}
                        className={INPUT_CLASS}
                      />
                    }
                  />
                  <DetailField
                    mode={mode}
                    label="Mục tiêu"
                    value={record.goal ?? ''}
                    editor={
                      <TextAreaField
                        label="Mục tiêu"
                        value={draft.goal}
                        onChange={(e) => set('goal', e.target.value)}
                      />
                    }
                  />
                </OverviewBlock>
                <div className="order-4 min-w-0">{account.section}</div>
              </>
            }
          />
        )}
        {tab === 'study' && <StudentStudyTab record={record} />}
        {tab === 'attendance' && <StudentAttendanceTab record={record} />}
        {tab === 'legacy-attendance' && <LegacyAttendanceTab studentId={record.id} />}
        {tab === 'exam' && <StudentExamTab record={record} />}
        {tab === 'care' && <StudentCareTab />}
        {tab === 'upsale' && <UpsaleTab owner={{ key: 'student_id', id: record.id }} />}
        {tab === 'appointments' && <AppointmentTab owner={{ key: 'student_id', id: record.id }} />}
        {tab === 'tickets' && (
          <CustTickets
            owner={{ key: 'student_id', id: record.id }}
            ticketType={ticketType}
            onTypeChange={setTicketType}
          />
        )}
      </RecordDetail>
      {account.dialogs}
      {appointments.dialogs}
      {canMerge && (
        <MergeDialog
          open={mergeOpen}
          onOpenChange={setMergeOpen}
          entity="STUDENT"
          current={{
            id: record.id,
            code: record.code,
            label: record.full_name,
            phone: formatPhone(record.parent?.phone ?? ''),
          }}
          onMerged={(keepId, keepCode) => {
            toast({ title: `Đã gộp vào ${keepCode}.` });
            if (keepId === record.id) void refresh();
            else void navigate(studentPath(keepId), { replace: true });
          }}
        />
      )}
    </>
  );
}
