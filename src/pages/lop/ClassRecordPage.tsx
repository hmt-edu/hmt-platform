// LOP-02 Lớp (bản ghi, khuôn K06): thanh duyệt, thông tin, thời khoá biểu, học sinh (dòng xếp lớp), buổi, lịch sử, cảnh báo phòng hoặc giáo viên (luật phòng mig 1082).
// Thao tác trong menu Hành động theo tình trạng duyệt (LOP-05: Trình, Xác nhận, Duyệt, Từ chối, Đưa về Nháp, Huỷ; LOP-06: Đóng, Huỷ,
// bị chặn thì hộp thoại hiện lý do máy chủ trả, có tên học sinh). Sửa dẫn tới LOP-03. Quyền thật do máy chủ kiểm.
import { useState } from 'react';
import { Link, useParams } from 'react-router';
import { useCrumbTail } from '../../layout/CrumbTail';
import { ClassChatter } from './ClassChatter';
import { Button } from '../../ui/Button';
import { HmtError, errorOf, useDb } from '../../lib/db';
import { formatDate, formatDateWeekday } from '../../lib/format';
import { useAccess } from '../../nav/AccessContext';
import { DetailField, DetailSection, RecordDetail } from '../../record/Detail';
import { Tag } from '../../ui/Data';
import { ConfirmDialog, FormDialog } from '../../ui/Dialogs';
import { TextAreaField } from '../../ui/Field';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import type { MenuItem } from '../../ui/Overlays';
import { useToast } from '../../ui/toastContext';
import { editKind, transitionsFrom, type Transition } from './classTransitions';
import { CloseClassDialog } from './CloseClassDialog';
import {
  NO_GROUP_TEXT,
  classDisplayName,
  classNotes,
  classTeacherText,
  classStageCodes,
  recordSlotSummary,
  sessionCountText,
  timeText,
  totalSessionsText,
  classSizeFromStudents,
  classSizeText,
} from './classLabels';
import { editClassPath } from './classConfig';
import { PRIVATE_TYPE, organizationText, remainingClassPath } from './classForm';
import { OPERATING_LABEL, type ClassRecord } from './classTypes';
import { ClassTimeTable } from './ClassTimeTable';
import { defaultDayTab } from './classForm';
import {
  transitionClass,
  useClassCancelPreview,
  useClassRecord,
  useRefreshClasses,
} from './useClassData';
import { FromLink } from '../../layout/FromLink';
import { CustTabs } from '../khach-hang/CustTabs';
import { ClassSessionsTab, ClassStudentsTab } from './ClassRecordTabs';
import { expiringCount, useClassStudentsTab } from './classRecordTabsLogic';
import { useNavigateFrom } from '../../layout/crumbTrail';
import { maCuHienThi } from '../../lib/maCu';

export function ClassRecordPage() {
  const { id } = useParams();
  const query = useClassRecord(id);
  if (query.isPending) {
    return (
      <div className="flex min-h-40 items-center justify-center p-4">
        <Spinner />
      </div>
    );
  }
  if (query.isError) {
    const error = query.error;
    const forbidden = error instanceof HmtError && error.code === 'HMT_KHONG_CO_QUYEN';
    return (
      <StateView
        kind={forbidden ? 'forbidden' : 'error'}
        title={forbidden ? 'Bạn không có quyền xem lớp này' : 'Không tải được lớp'}
        actions={
          <>
            {/* duong-dan-menu: không tải được bản ghi, về danh sách chung */}
            <Link to="/crm/lop" className="font-medium text-link hover:underline">
              Về danh sách Lớp
            </Link>
            {!forbidden && <Button onClick={() => void query.refetch()}>Thử lại</Button>}
          </>
        }
      >
        {errorOf(error).message}
      </StateView>
    );
  }
  return <ClassView key={query.data.id} record={query.data} />;
}

function ClassView({ record }: { record: ClassRecord }) {
  const supabase = useDb();
  const toast = useToast();
  const access = useAccess();
  const openFrom = useNavigateFrom();
  const refresh = useRefreshClasses();
  const [pending, setPending] = useState<Transition | null>(null);
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  // Mig 943: hộp Huỷ lớp nêu hậu quả (số buổi sẽ huỷ, số học sinh đang xếp trong lớp).
  const cancelPreview = useClassCancelPreview(record.id, pending?.to === 'HUY');
  useCrumbTail(record.code);

  const edit = editKind(record.status_code);
  const allowed = (action: Transition['action']) => access.can('CLASS', action);
  const menu: MenuItem[] = [
    // BUOI-09, BUOI-07, BUOI-08: yêu cầu học bổ trợ (R-BUOI-05), học bù (R-BUOI-03) và củng cố (R-BUOI-04) tạo từ lớp đã duyệt; có quyền tạo yêu cầu buổi và phân hệ YEU_CAU_BUOI bật ở cơ sở của lớp.
    ...(record.status_code === 'DA_DUYET' &&
    access.can('SESSION', 'TAO') &&
    // Soi UX YC-03: công tắc theo cơ sở CỦA LỚP (như app.require_feature), không theo «có cơ sở nào trong phạm vi bật».
    access.featureOnAt('YEU_CAU_BUOI', record.branch_code)
      ? [
          {
            kind: 'action' as const,
            label: 'Yêu cầu bổ trợ',
            onSelect: () => openFrom(`/crm/yeu-cau-buoi/tao-bo-tro?lop=${record.id}`),
          },
          {
            kind: 'action' as const,
            label: 'Yêu cầu học bù',
            onSelect: () => openFrom(`/crm/yeu-cau-buoi/tao-hoc-bu?lop=${record.id}`),
          },
          {
            kind: 'action' as const,
            label: 'Yêu cầu củng cố',
            onSelect: () =>
              openFrom(`/crm/yeu-cau-buoi/tao-cung-co?lop=${record.id}&ma=${record.code}`),
          },
        ]
      : []),
    ...transitionsFrom(record.status_code, record.self_approval_blocked === true)
      .filter((t) => allowed(t.action))
      .map((t) => ({
        kind: 'action' as const,
        label: t.label,
        onSelect: () => {
          setNote('');
          setError(null);
          setPending(t);
        },
      })),
  ];

  async function run() {
    if (!pending || busy) return;
    setBusy(true);
    setError(null);
    try {
      const result = await transitionClass(
        supabase,
        record.id,
        pending.to,
        note.trim() === '' ? null : note.trim(),
      );
      void refresh();
      setPending(null);
      toast({
        title:
          result.sessions_created && result.sessions_created > 0
            ? `${pending.label} xong. Đã sinh ${result.sessions_created} buổi.`
            : `${pending.label} xong.`,
      });
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  }

  const clash = Array.isArray(record.clash_warnings) ? record.clash_warnings : [];
  const sessionCount = sessionCountText(record.session_counts);
  const size = classSizeFromStudents(record.students);
  const notes = classNotes(record.status_code, record.slots.length);
  const summary = recordSlotSummary(record.slots);
  const [dayTab, setDayTab] = useState(() => defaultDayTab(record.slots));
  // Khung SOI2_LOP02_*: ba tab Tổng quan, Học sinh (kèm số em sắp hết giờ), Buổi học ngay trong bản ghi.
  const [tab, setTab] = useState('overview');
  const studentsTab = useClassStudentsTab(record.id);
  const expiring = expiringCount(studentsTab.data?.rows);

  return (
    <>
      <RecordDetail
        // Soi UX LOP-02 dòng 23 (khung SOI2_LOP02_tong_quan): đầu trang là mã lớp, dưới thanh duyệt là tên lớp; «Hành động» cạnh nút Sửa.
        kind={record.code}
        title={classDisplayName(record)}
        menuBesideEdit
        mode="view"
        readOnly
        showEdit={Boolean(edit) && allowed('SUA')}
        editLabel="Sửa"
        onEdit={() => openFrom(editClassPath(record.id))}
        onSave={() => undefined}
        onCancel={() => undefined}
        onRefresh={() => refresh()}
        menu={menu.length > 0 ? { label: 'Hành động', items: menu } : undefined}
        asideLabel="Ghi chú và hoạt động"
        aside={<ClassChatter record={record} />}
        smart={[
          {
            key: 'hoc-sinh',
            label: 'Học sinh',
            icon: 'training',
            // Q-205 (mig 1123): sĩ số không tính em Bảo lưu, có em bảo lưu thì ghi riêng.
            count: size.active,
            countText: size.onHold > 0 ? classSizeText(size.active, size.onHold) : undefined,
            onOpen: () => openFrom(`/crm/lop/${record.id}/hoc-sinh`),
          },
          {
            key: 'buoi-hoc',
            label: 'Buổi học',
            icon: 'calendar',
            count: sessionCount.total,
            countText: sessionCount.text,
            onOpen: () => openFrom(`/crm/buoi-hoc?lop=${record.id}`),
          },
        ]}
        stageShowCode={false}
        stage={{
          steps: classStageCodes(record.status_code).map((code) => ({
            code,
            label: STEP_LABEL[code] ?? code,
          })),
          current: record.status_code === 'TU_CHOI' ? 'NHAP' : record.status_code,
          // Thanh duyệt chỉ đọc, đổi bằng menu Hành động (khung LOP-02: «Stage chỉ đọc, đổi bằng nút bên dưới»).
          onSelect: () => undefined,
        }}
      >
        {notes.top && (
          <Alert tone={notes.top.tone} className="mb-4">
            {notes.top.text}
          </Alert>
        )}
        {/* Q-158 (anh chốt 23/12): khung chương trình tạm không bắt buộc, bỏ cảnh báo «Lớp chung chưa có khung chương trình». */}
        {clash.length > 0 && (
          <Alert tone="warning" title="Cảnh báo phòng hoặc giáo viên">
            Có buổi xếp phòng sai luật phòng học hoặc trùng giờ giáo viên với lớp khác. Buổi mới
            hoặc buổi đổi ngày, giờ, phòng mà sai luật phòng học hay trùng giờ giáo viên, trợ giảng
            thì không lưu được; buổi đã lưu từ trước chỉ được báo ở đây.
          </Alert>
        )}
        <div className="mb-6">
          <CustTabs
            active={tab}
            onChange={setTab}
            tabs={[
              { key: 'overview', label: 'Tổng quan' },
              {
                key: 'students',
                label: 'Học sinh',
                badge: expiring > 0 ? `${expiring} sắp hết giờ` : undefined,
              },
              { key: 'sessions', label: 'Buổi học' },
            ]}
          />
        </div>
        {tab === 'students' && <ClassStudentsTab classId={record.id} />}
        {tab === 'sessions' && <ClassSessionsTab classId={record.id} />}
        {tab === 'overview' && (
          <>
            {/* Soát khổ 1280 (Chat 13:19 25/12): chia hai cột theo bề rộng khung (từ 40rem), không theo khổ màn; ở 1280 cột trái
                hẹp thì một cột, nhãn và giá trị không gãy dòng («Thứ 7 18:00–⏎19:30»). Như khối Thông tin Báo giá, Đơn hàng (#1980). */}
            <div className="@container">
              <div className="grid gap-x-8 gap-y-4 @[40rem]:grid-cols-2">
                <DetailSection title="Thông tin chung">
                  <DetailField
                    mode="view"
                    label="Mã cũ (Sheet)"
                    value={maCuHienThi(record.legacy_ref) ?? ''}
                  />
                  <DetailField
                    mode="view"
                    label="Tình trạng duyệt"
                    value={<Tag>{record.status_name ?? record.status_code}</Tag>}
                  />
                  <DetailField
                    mode="view"
                    label="Vận hành"
                    value={record.operating_status ? OPERATING_LABEL[record.operating_status] : ''}
                  />
                  <DetailField
                    mode="view"
                    label="Cơ sở"
                    value={access.branchName(record.branch_code) ?? record.branch_code}
                  />
                  <DetailField
                    mode="view"
                    label="Môn"
                    value={record.subject_name ?? record.subject_code}
                  />
                  <DetailField
                    mode="view"
                    label="Khối"
                    value={record.grade_code.replace(/^K0?/, '')}
                  />
                  {/* Anh Trường 01/12: Phân loại chỉ Cơ bản / Nâng cao; lớp riêng ghi ở «Hình thức tổ chức». */}
                  <DetailField
                    mode="view"
                    label="Phân loại"
                    value={
                      record.class_type_code === PRIVATE_TYPE
                        ? (record.private_type_name ?? '')
                        : (record.class_type_name ?? '')
                    }
                  />
                  <DetailField mode="view" label="Trình độ" value={record.level_name ?? ''} />
                  <DetailField
                    mode="view"
                    label="Hình thức học"
                    value={record.delivery_mode_name ?? record.delivery_mode_code ?? ''}
                  />
                  <DetailField
                    mode="view"
                    label="Hình thức tổ chức"
                    value={organizationText(record.class_type_code)}
                  />
                  <DetailField
                    mode="view"
                    label="Nhóm lớp"
                    value={
                      record.group_id === null
                        ? NO_GROUP_TEXT
                        : (record.group_name ?? 'Nhóm chưa đặt tên chung')
                    }
                  />
                </DetailSection>
                <DetailSection title="Thời gian và địa điểm">
                  <DetailField
                    mode="view"
                    label="Khai giảng"
                    value={formatDateWeekday(record.start_date)}
                  />
                  <DetailField
                    mode="view"
                    label="Kết thúc dự kiến"
                    value={
                      record.expected_end_date
                        ? formatDateWeekday(record.expected_end_date)
                        : record.slots.length === 0
                          ? 'chưa tính (chưa có thời khoá biểu)'
                          : 'chưa tính'
                    }
                  />
                  <DetailField mode="view" label="Lịch học" value={summary.schedule} />
                  <DetailField mode="view" label="Phòng học" value={summary.rooms} />
                  <DetailField
                    mode="view"
                    label="Giáo viên"
                    value={
                      // Mig 1080: máy chủ chỉ trả tên phụ trách khi lớp không có khung giờ đang dùng.
                      record.planned_teacher_name
                        ? classTeacherText(null, record.planned_teacher_name, summary.teachers)
                        : summary.teachers
                    }
                  />
                  <DetailField mode="view" label="Trợ giảng" value={summary.assistants} />
                  <DetailField mode="view" label="Tổng số buổi" value={totalSessionsText(record)} />
                  <DetailField
                    mode="view"
                    label="Sĩ số tối đa"
                    value={record.max_students > 0 ? record.max_students : 'Không giới hạn'}
                  />
                  <DetailField
                    mode="view"
                    label="Còn chỗ"
                    value={record.seats_left === null ? 'Không giới hạn' : record.seats_left}
                  />
                  <DetailField
                    mode="view"
                    label="Khung chương trình"
                    value={record.curriculum_ref ?? ''}
                  />
                  <DetailField mode="view" label="Bài bắt đầu" value={record.start_lesson ?? ''} />
                </DetailSection>
              </div>
            </div>

            {record.group_id !== null && (
              <div className="mt-6">
                <DetailSection title="Nhóm lớp">
                  <DetailField
                    mode="view"
                    label="Cùng nhóm"
                    value={record.group_name ?? 'Nhóm lớp'}
                  />
                  <ul className="flex flex-col gap-1 py-1">
                    {(record.group_classes ?? []).map((g) => (
                      <li key={g.id} className="flex flex-wrap items-center gap-x-3">
                        <span className="text-caption text-fg-muted">Lớp còn lại của nhóm:</span>
                        <FromLink
                          className="font-medium text-link underline"
                          to={`/crm/lop/${g.id}`}
                        >
                          {[g.subject_name, g.code].filter(Boolean).join(' · ')}
                        </FromLink>
                        {g.teacher_names && (
                          <span className="text-fg-muted">GV {g.teacher_names}</span>
                        )}
                        <Tag>{g.status_name ?? g.status_code}</Tag>
                      </li>
                    ))}
                  </ul>
                  {/* «Tạo lớp còn lại cho nhóm này» (anh Trường chốt 20/11): chỉ điền sẵn nhóm, cơ sở, năm, khối, phân loại; để trống môn, giáo viên, lịch. */}
                  {access.can('CLASS', 'TAO') &&
                    (record.group_classes ?? []).every((g) => g.status_code === 'HUY') && (
                      <div className="py-1">
                        <Button
                          variant="secondary"
                          onClick={() => openFrom(remainingClassPath(record))}
                        >
                          Tạo lớp còn lại cho nhóm này
                        </Button>
                      </div>
                    )}
                  <p className="text-caption text-fg-muted">
                    Nhóm không có mã riêng. Mỗi lớp trong nhóm vẫn độc lập: giáo viên, lịch, sĩ số,
                    bước duyệt riêng.
                  </p>
                </DetailSection>
              </div>
            )}

            <div className="mt-6">
              {/* Soi UX LOP-02 dòng 24 (khung SOI2_LOP02_tong_quan_i_mo): chữ hướng dẫn vào (i) cạnh tiêu đề, không chèn giữa bảng. */}
              <DetailSection
                title="Time Table"
                hint={[
                  'Bốn ô Lịch học, Phòng, Giáo viên, Trợ giảng của lớp tự sinh từ Time Table này.',
                  notes.bottom,
                ]
                  .filter(Boolean)
                  .join(' ')}
              >
                <ClassTimeTable
                  rows={record.slots}
                  day={dayTab}
                  onDayChange={setDayTab}
                  rowKey={(x) => x.id}
                  cells={{
                    time: (x) => `${timeText(x.start_time)}–${timeText(x.end_time)}`,
                    // Soi UX Đào tạo vòng 2 dòng 137: trống để trắng; giáo viên trống thì nói rõ.
                    teacher: (x) => x.teacher_name ?? 'Chưa phân công',
                    assistant: (x) => x.assistant_name ?? '',
                    room: (x) => x.room_name ?? '',
                    repeat: (x) =>
                      x.repeat_weeks > 1 ? `Mỗi ${x.repeat_weeks} tuần` : 'Hàng tuần',
                    first: (x) => formatDateWeekday(x.first_date),
                  }}
                />
              </DetailSection>
            </div>
          </>
        )}
      </RecordDetail>

      {pending?.to === 'DA_DONG' && (
        <CloseClassDialog
          classId={record.id}
          title={pending.title}
          description={pending.description}
          confirmLabel={pending.label}
          busy={busy}
          error={error}
          onClose={() => setPending(null)}
          onConfirm={() => void run()}
        />
      )}
      {pending?.dialog === 'confirm' && pending.to !== 'DA_DONG' && (
        <ConfirmDialog
          open
          onOpenChange={(open) => !open && !busy && setPending(null)}
          title={pending.title}
          description={
            pending.to === 'DA_DUYET'
              ? `${pending.description} Dự kiến sinh ${record.total_sessions} buổi theo Time Table (bỏ ngày nghỉ lễ)${
                  record.expected_end_date
                    ? `, kết thúc dự kiến ${formatDate(record.expected_end_date)}`
                    : ''
                }.`
              : pending.description
          }
          confirmLabel={pending.label}
          // Soi UX Đào tạo dòng 21: «Quay lại», không «Huỷ» cạnh hành động «Huỷ lớp».
          cancelLabel="Quay lại"
          tone={pending.danger ? 'danger' : 'primary'}
          busy={busy}
          error={error}
          onConfirm={() => void run()}
        />
      )}
      {pending?.dialog === 'note' && (
        <FormDialog
          open
          onOpenChange={(open) => !open && !busy && setPending(null)}
          title={pending.title}
          subtitle={pending.description}
          confirmLabel={pending.label}
          tone={pending.danger ? 'danger' : 'primary'}
          cancelLabel="Quay lại"
          canSubmit={!pending.noteRequired || note.trim() !== ''}
          busy={busy}
          error={error}
          onSubmit={() => void run()}
        >
          {pending.to === 'HUY' && cancelPreview.data && (
            <Alert tone="warning">
              {`Sẽ huỷ ${cancelPreview.data.sessions} buổi chưa Hoàn thành (giáo viên mất lịch các buổi này, không tạo buổi bù). ${cancelPreview.data.students} học sinh đang xếp trong lớp cần được xếp lớp khác.`}
            </Alert>
          )}
          <TextAreaField
            label={pending.noteRequired ? 'Lý do' : 'Ghi chú'}
            required={pending.noteRequired}
            value={note}
            onChange={(e) => setNote(e.target.value)}
          />
        </FormDialog>
      )}
    </>
  );
}

const STEP_LABEL: Record<string, string> = {
  NHAP: 'Nháp',
  DA_TRINH: 'Đã trình',
  DA_XAC_NHAN: 'Đã xác nhận',
  DA_DUYET: 'Đã duyệt',
  DA_DONG: 'Đã đóng',
  HUY: 'Huỷ',
};
