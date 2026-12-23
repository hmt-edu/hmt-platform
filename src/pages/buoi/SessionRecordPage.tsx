// BUOI-02 Buổi học (bản ghi, khuôn K06, chỉ đọc): thanh Nháp → Đã chốt → Hoàn thành, thông tin buổi, danh sách và điểm danh hai cột (trung tâm, giáo viên chính thức),
// em không vào danh sách kèm lý do, nhận xét của giáo viên, lý do chưa Done. Tình trạng đổi bằng nút nghiệp vụ, không bấm trên Stage.
// Nút: Chốt danh sách (buổi Nháp), Điểm danh vận hành (buổi Đã chốt, sang BUOI-03), Dời (BUOI-05), Huỷ (BUOI-04). Sửa điểm danh sau Done (BUOI-14, Điểm danh · Duyệt). Đổi giáo viên (BUOI-13, dạy thay). Đổi giáo viên, Thêm học thử: BUOI-13, BUOI-06 (cụm sau).
// Done (DD2): Done tay (R-GIO-09), Nhập thay điểm danh (R-GIO-11), cách hoàn tất và cờ Thiếu nhận xét (R-GIO-12). Nhập thay nhận xét, điểm, BTVN chờ Design.
// Chưa làm (làm sau 17/11): "Báo nghỉ trước", "Đưa về Nháp".
// Khung SOI2_BUOI02_* (Soi UX 2, Chat 14:59): nút chính «Điểm danh» mở tab Điểm danh (bảng bấm là lưu dùng chung BUOI-03), «Đánh dấu Done»;
// Dời, Đổi giáo viên, Huỷ (và Nhập thay, Thêm học thử) vào menu ⋯; tab Tổng quan, Điểm danh; còn thiếu điều kiện Done thì mở hộp liệt kê kèm liên kết.
// Lệch khung có chủ đích: nhãn lớp "môn + mã lớp" (như cụm Lớp), không có "Nhãn bài" riêng ngoài bài bắt đầu của lớp.
import { useState } from 'react';
import { useParams } from 'react-router';
import { useCrumbTail } from '../../layout/CrumbTail';
import { useNavigateFrom } from '../../layout/crumbTrail';
import { errorOf } from '../../lib/db';
import { formatDate, formatDateTime, formatDateWeekday, formatNumber } from '../../lib/format';
import { useAccess } from '../../nav/AccessContext';
import { DetailField, DetailSection, RecordDetail } from '../../record/Detail';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { ConfirmDialog, NoticeDialog } from '../../ui/Dialogs';
import type { MenuItem } from '../../ui/Overlays';
import { AttendanceBoard } from './SessionOpsPage';
import { MISSING_LINK_LABEL, missingTarget } from './doneMissing';
import { CancelSessionDialog } from './CancelSessionDialog';
import { ExamConfigSection } from './ExamConfigSection';
import { AddTrialDialog } from './AddTrialDialog';
import { ChangeStaffDialog } from './ChangeStaffDialog';
import { CorrectAttendanceDialog } from './CorrectAttendanceDialog';
import { MoveSessionDialog } from './MoveSessionDialog';
import { SessionEditRequests } from './SessionEditRequests';
import { pendingCount } from './editRequestLogic';
import { ProxyAttendanceDialog } from './ProxyAttendanceDialog';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { RecordChatter } from '../../features/chatter/RecordChatter';
import { CustTabs } from '../khach-hang/CustTabs';
import type { StageStep } from '../../ui/Stage';
import { useToast } from '../../ui/toastContext';
import { sessionTone } from './sessionConfig';
import { reviewSmartItem } from './reviewSmart';
import {
  classReportNote,
  classReportText,
  slipsOverdue,
  studentSlipsLabel,
  studentSlipsText,
} from './classReportSection';
import { useReviewSheet } from '../gv/useReview';
import {
  EXCLUDED_LABEL,
  classLabel,
  doneModeLabel,
  sessionCardTitle,
  sessionNoLabel,
} from './sessionLogic';
import {
  useCloseSession,
  useDoneInfo,
  useFinishSession,
  useSessionEditRequests,
  useSessionRecord,
  useSessionReplacement,
} from './useSessionData';
import { FromLink } from '../../layout/FromLink';

const STEPS: StageStep[] = [
  { code: 'NHAP', label: 'Nháp' },
  { code: 'DA_CHOT', label: 'Chốt lịch' },
  { code: 'DONE', label: 'Hoàn thành' },
];

const MUTED = <span className="text-fg-muted">—</span>;

const CHATTER_FORMAT = {
  labels: {
    status_code: 'Tình trạng',
    session_date: 'Ngày học',
    start_time: 'Giờ bắt đầu',
    end_time: 'Giờ kết thúc',
    teacher_id: 'Giáo viên',
    room_id: 'Phòng',
  },
  value: (column: string, value: unknown): string | null =>
    column === 'status_code' ? (STEPS.find((x) => x.code === value)?.label ?? null) : null,
};

export function SessionRecordPage() {
  const { id } = useParams();
  const query = useSessionRecord(id);
  const access = useAccess();
  const openFrom = useNavigateFrom();
  const toast = useToast();
  const close = useCloseSession();
  const finish = useFinishSession();
  const status = query.data?.session.status_code;
  const doneInfo = useDoneInfo(id ?? '', status === 'DA_CHOT' || status === 'DONE');
  // Số đếm của nút «Nhận xét buổi»: chỉ gọi khi buổi đã có danh sách và người xem có quyền Điểm danh · Xem.
  const reviewSheet = useReviewSheet(
    (status === 'DA_CHOT' || status === 'DONE') && access.can('ATTENDANCE', 'XEM') ? id : undefined,
  );
  const [proxying, setProxying] = useState(false);
  const [missing, setMissing] = useState<string[]>([]);
  const [confirming, setConfirming] = useState(false);
  const [cancelling, setCancelling] = useState(false);
  const [moving, setMoving] = useState(false);
  const [changingStaff, setChangingStaff] = useState(false);
  const [addingTrial, setAddingTrial] = useState(false);
  const [correcting, setCorrecting] = useState(false);
  const [correctFor, setCorrectFor] = useState('');
  // Yêu cầu sửa sau Done (C-30-15, R-GV-23): chỉ buổi Done có; ai xem được điểm danh buổi thì đọc được.
  const editRequests = useSessionEditRequests(
    id ?? '',
    status === 'DONE' && access.can('ATTENDANCE', 'XEM'),
  );
  const [tab, setTab] = useState('overview');
  const [actionError, setActionError] = useState<string | null>(null);
  useCrumbTail(
    query.data
      ? `${classLabel(query.data.session.subject_name, query.data.session.class_code)} · ${sessionNoLabel(query.data.session.session_no, query.data.session.type_name)}`
      : null,
  );

  if (query.isPending) return <Spinner />;
  if (query.isError) {
    const err = errorOf(query.error);
    const forbidden = err.code === 'HMT_KHONG_CO_QUYEN';
    return (
      <StateView
        kind={forbidden ? 'forbidden' : 'not-found'}
        title={forbidden ? 'Bạn không có quyền xem buổi học này' : 'Không tìm thấy buổi học'}
      >
        {err.message}
      </StateView>
    );
  }
  const {
    session: s,
    students,
    excluded,
    reviews,
    listed,
    pending_reason,
    complete_deadline,
    complete_due_at,
    progress,
  } = query.data;
  const reportText = classReportText(progress);
  const slipsLabel = studentSlipsLabel(progress);
  const view = 'view' as const;
  const inStages = STEPS.some((st) => st.code === s.status_code);
  const canClose = s.status_code === 'NHAP' && access.can('SESSION', 'SUA');
  const canOps = s.status_code === 'DA_CHOT' && access.can('ATTENDANCE', 'SUA');
  // Nhập thay giáo viên (R-GIO-11): chỉ Điểm danh · Duyệt, buổi chưa Done. Done tay (R-GIO-09) đi cùng quyền Điểm danh · Sửa.
  const canProxy =
    s.status_code === 'DA_CHOT' && access.can('ATTENDANCE', 'DUYET') && students.length > 0;
  const info = doneInfo.data;
  const doneBy = s.status_code === 'DONE' && info ? doneModeLabel(info) : null;
  // Dời, huỷ được tới khi buổi Done (R-BUOI-09); giáo viên không có quyền Sửa buổi nên không thấy.
  const canEditSession =
    ['NHAP', 'DA_CHOT'].includes(s.status_code) && access.can('SESSION', 'SUA');
  // Thêm học thử (BUOI-06): buổi Đã chốt, quyền Sửa buổi, cờ HOC_THU bật (tắt mặc định).
  const canTrial =
    s.status_code === 'DA_CHOT' && access.can('SESSION', 'SUA') && access.featureOn('HOC_THU');
  // Sửa điểm danh sau Done: chỉ Điểm danh · Duyệt (Trưởng cơ sở, Admin), bắt buộc lý do (BUOI-14, R-GIO-07).
  const canCorrect =
    s.status_code === 'DONE' && access.can('ATTENDANCE', 'DUYET') && students.length > 0;
  const pendingEdits = pendingCount(editRequests.data ?? []);
  const editTabLabel = pendingEdits > 0 ? `Yêu cầu sửa (${pendingEdits})` : 'Yêu cầu sửa';
  const cancelled = s.status_code === 'HUY_CO_PHI' || s.status_code === 'HUY_KHONG_PHI';
  // Soi UX Đào tạo dòng 160: đầu trang đã có mã lớp; thẻ dưới không lặp mã, ghi môn · buổi · ngày có thứ.
  const title = sessionCardTitle(s);

  // Khung BUOI02_chi_tiet_menu: thao tác phụ vào menu ⋯ (thứ tự Dời, Đổi giáo viên, Huỷ; Nhập thay, Thêm học thử của hệ thống đứng trước).
  const menu: MenuItem[] = [
    ...(canProxy
      ? [{ kind: 'action' as const, label: 'Nhập thay', onSelect: () => setProxying(true) }]
      : []),
    ...(canTrial
      ? [{ kind: 'action' as const, label: 'Thêm học thử', onSelect: () => setAddingTrial(true) }]
      : []),
    ...(canEditSession
      ? [
          { kind: 'action' as const, label: 'Dời', onSelect: () => setMoving(true) },
          {
            kind: 'action' as const,
            label: 'Đổi giáo viên',
            onSelect: () => setChangingStaff(true),
          },
          { kind: 'action' as const, label: 'Huỷ', onSelect: () => setCancelling(true) },
        ]
      : []),
  ];

  async function doClose() {
    setActionError(null);
    try {
      await close.mutateAsync(s.id);
      toast({ tone: 'success', title: 'Đã chốt danh sách' });
      setConfirming(false);
    } catch (e) {
      setConfirming(false);
      setActionError(errorOf(e).message);
    }
  }

  async function doFinish() {
    setActionError(null);
    setMissing([]);
    try {
      const result = await finish.mutateAsync(s.id);
      if (result.done) toast({ tone: 'success', title: 'Buổi đã Hoàn thành' });
      else setMissing(result.missing);
    } catch (e) {
      setActionError(errorOf(e).message);
    }
  }

  return (
    <>
      <RecordDetail
        // Soi UX Đào tạo dòng 56: đầu trang ghi mã lớp và số buổi (như hồ sơ lớp ghi mã lớp), không chỉ chữ «Buổi học».
        kind={`${s.class_code} · ${sessionNoLabel(s.session_no, s.type_name)}`}
        title={title}
        mode={view}
        readOnly
        showEdit={false}
        onEdit={() => undefined}
        onSave={() => undefined}
        onCancel={() => undefined}
        stageShowCode={false}
        stage={{
          steps: STEPS,
          current: inStages ? s.status_code : '',
          forwardOnly: true,
          onSelect: () => undefined,
        }}
        stageNote="Tình trạng chỉ đọc, đổi bằng nút bên dưới."
        // Dòng 153: (i) có chữ như GD-02, không đứng lẻ.
        stageNoteLabel="Giải thích tình trạng"
        aside={
          <RecordChatter
            entityType="CLASS_SESSION"
            entityId={s.id}
            format={CHATTER_FORMAT}
            createdText="Tạo buổi học."
            canWrite
          />
        }
        menu={menu.length > 0 ? { label: 'Hành động', items: menu } : undefined}
        businessActions={
          <span className="flex flex-wrap items-center gap-2">
            {canClose && (
              <Button variant="primary" onClick={() => setConfirming(true)}>
                Chốt danh sách
              </Button>
            )}
            {canOps && (
              <Button variant="primary" onClick={() => setTab('attendance')}>
                Điểm danh
              </Button>
            )}
            {canOps && (
              <Button loading={finish.isPending} onClick={() => void doFinish()}>
                Đánh dấu Done
              </Button>
            )}
            {canCorrect && <Button onClick={() => setCorrecting(true)}>Sửa điểm danh</Button>}
            {info?.missing_review && <Tag tone="warning">Thiếu nhận xét</Tag>}
            {!inStages && <Tag tone={sessionTone(s.status_code)}>{s.status_name}</Tag>}
          </span>
        }
        smart={[
          {
            key: 'lop',
            label: 'Lớp',
            icon: 'file',
            count: 1,
            onOpen: () => openFrom(`/crm/lop/${s.class_id}`),
          },
          {
            key: 'hoc-sinh',
            label: 'Học sinh',
            icon: 'user',
            count: students.length,
            unavailable: 'Danh sách học sinh xem ngay bên dưới',
            onOpen: () => undefined,
          },
          ...reviewSmartItem(reviewSheet.data, () => openFrom(`/crm/buoi-hoc/${s.id}/nhan-xet`)),
          // GV2-08: «Phiếu từng em x/y» ở Đã chốt và Done, dòng phụ «Báo cáo lớp: …»; trung tính, chỉ đổi màu khi quá hạn.
          // Mở tab Nhận xét, nơi xem phiếu từng em.
          ...(slipsLabel && (s.status_code === 'DA_CHOT' || s.status_code === 'DONE')
            ? [
                {
                  key: 'phieu',
                  label: slipsLabel,
                  icon: 'download' as const,
                  count: progress?.exported_done ?? 0,
                  note: classReportNote(progress) ?? undefined,
                  tone: slipsOverdue(progress, new Date()) ? ('danger' as const) : undefined,
                  onOpen: () => setTab('review'),
                },
              ]
            : []),
        ]}
      >
        {actionError && <Alert tone="danger">{actionError}</Alert>}
        <div className="mb-6">
          <CustTabs
            active={tab}
            onChange={setTab}
            tabs={[
              { key: 'overview', label: 'Tổng quan' },
              { key: 'attendance', label: 'Điểm danh' },
              { key: 'review', label: 'Nhận xét' },
              ...(s.status_code === 'DONE' && access.can('ATTENDANCE', 'XEM')
                ? [{ key: 'edits', label: editTabLabel }]
                : []),
            ]}
          />
        </div>
        {tab === 'overview' && (
          <>
            <div className="grid gap-6 md:grid-cols-2">
              <DetailSection title="Thông tin buổi học">
                <DetailField
                  label="Lớp"
                  mode={view}
                  value={
                    <FromLink to={`/crm/lop/${s.class_id}`} className="text-link hover:underline">
                      {classLabel(s.subject_name, s.class_code)}
                    </FromLink>
                  }
                />
                <DetailField label="Loại buổi" mode={view} value={s.type_name} />
                <DetailField label="Ngày" mode={view} value={formatDateWeekday(s.session_date)} />
                <DetailField label="Giờ" mode={view} value={`${s.start_time}–${s.end_time}`} />
                <DetailField
                  label="Giáo viên"
                  mode={view}
                  value={s.teacher_name ?? 'Chưa phân công'}
                />
                <DetailField label="Trợ giảng" mode={view} value={s.assistant_name ?? 'Không có'} />
                <DetailField label="Phòng" mode={view} value={s.room_name ?? ''} />
                <DetailField
                  label="Sĩ số"
                  mode={view}
                  value={listed ? `${formatNumber(students.length)} học sinh` : ''}
                />
                <DetailField
                  label="Buổi"
                  mode={view}
                  value={sessionNoLabel(s.session_no, s.type_name)}
                />
                <DetailField label="Tình trạng" mode={view} value={s.status_name} />
                {doneBy && <DetailField label="Cách hoàn tất" mode={view} value={doneBy} />}
                {info?.proxies.map((p) => (
                  <DetailField
                    key={p.at}
                    label="Nhập thay"
                    mode={view}
                    value={`${p.by_name ?? ''} · ${formatDateTime(p.at)} · Lý do: ${p.reason}`}
                  />
                ))}
                <DetailField label="Môn" mode={view} value={s.subject_name ?? ''} />
                <DetailField
                  label="Cơ sở"
                  mode={view}
                  value={`${s.branch_code} ${s.branch_name}`}
                />
                {/* Soi UX Đào tạo vòng 2 dòng 145: cùng chữ với danh sách buổi, hồ sơ lớp. */}
                <DetailField label="Bài bắt đầu của lớp" mode={view} value={s.start_lesson ?? ''} />
                {complete_due_at && (
                  <DetailField
                    label="Hạn hoàn tất"
                    mode={view}
                    value={formatDateTime(complete_due_at)}
                  />
                )}
                {progress?.class_report_due_at && (
                  <DetailField
                    label="Hạn xuất báo cáo lớp"
                    mode={view}
                    value={formatDateTime(progress.class_report_due_at)}
                  />
                )}
              </DetailSection>
              {reportText && (
                <DetailSection title="Báo cáo lớp và phiếu từng em">
                  <DetailField label="Báo cáo lớp" mode={view} value={reportText} />
                  <DetailField
                    label="Phiếu từng em"
                    mode={view}
                    value={studentSlipsText(progress) ?? ''}
                  />
                  <DetailField
                    label="Người xuất gần nhất"
                    mode={view}
                    value={progress?.class_report_exported_by_name ?? '—'}
                  />
                  <p className="text-caption text-fg-muted">
                    CSKH xuất thay được, hệ thống ghi tên người xuất. CSKH không sửa nhận xét: cần
                    sửa thì gửi ticket cho giáo viên.
                  </p>
                </DetailSection>
              )}
            </div>

            <ExamConfigSection sessionId={s.id} canEdit={canEditSession} />

            {cancelled && (
              <div className="mt-6">
                <Alert tone="info">
                  <b>{s.status_name}.</b> Lý do: {s.cancel_reason_name ?? 'không ghi'}
                  {s.cancel_note ? ` · ${s.cancel_note}` : ''}. Các dòng điểm danh đã bị vô hiệu.
                  <ReplacementLine sessionId={s.id} />
                </Alert>
              </div>
            )}
            {pending_reason && (
              <div className="mt-6">
                <Alert tone="warning">
                  <b>Chưa hoàn thành.</b> {pending_reason}
                  {complete_deadline && (
                    <> Hạn giáo viên hoàn tất: {formatDateTime(complete_deadline)}.</>
                  )}
                </Alert>
              </div>
            )}
            {s.status_code === 'NHAP' && (
              <div className="mt-6">
                <Alert tone="info">
                  Buổi ở Nháp: danh sách chưa chốt. Hệ thống tự chốt trước giờ bắt đầu, hoặc bấm
                  Chốt danh sách để chốt ngay. Học sinh ghi danh sau ngày buổi không lọt vào danh
                  sách.
                </Alert>
              </div>
            )}
          </>
        )}
        {tab === 'attendance' && (
          <>
            {canOps ? (
              // Khung SOI2_BUOI02_diem_danh: buổi Đã chốt, vận hành điểm danh ngay trong tab (cùng bảng với BUOI-03).
              <AttendanceBoard
                sessionId={s.id}
                trialIds={new Set(students.filter((x) => x.is_trial).map((x) => x.student_id))}
              />
            ) : (
              <section className="flex flex-col gap-2" aria-labelledby="buoi02-list">
                <h3
                  id="buoi02-list"
                  className="text-caption font-semibold tracking-wide text-fg-muted uppercase"
                >
                  Danh sách và điểm danh
                </h3>
                {!listed ? (
                  <p className="text-body text-fg-muted">
                    Chưa có danh sách. Danh sách chốt khi buổi chuyển sang Chốt lịch.
                  </p>
                ) : students.length === 0 ? (
                  <p className="text-body text-fg-muted">
                    Buổi không có học sinh nào trong danh sách.
                  </p>
                ) : (
                  <div className="overflow-x-auto rounded-control border border-border">
                    <table aria-label="Danh sách và điểm danh" className="w-full text-body">
                      <thead className="bg-surface-subtle text-left text-caption text-fg-muted">
                        <tr>
                          <th className="px-3 py-2">Học sinh</th>
                          <th className="px-3 py-2">Ghi danh</th>
                          <th className="px-3 py-2">Vận hành</th>
                          <th className="px-3 py-2">Điểm danh giáo viên (chính thức)</th>
                          <th className="px-3 py-2 text-right">Giờ trừ</th>
                        </tr>
                      </thead>
                      <tbody>
                        {students.map((st) => (
                          <tr key={st.student_id} className="border-t border-border">
                            <td className="px-3 py-2">
                              {st.full_name} {st.is_trial && <Tag tone="info">Học thử</Tag>}
                            </td>
                            <td className="px-3 py-2">{st.enrollment_code ?? MUTED}</td>
                            <td className="px-3 py-2">{st.ops_status_name ?? MUTED}</td>
                            <td className="px-3 py-2">
                              {st.teacher_status_name ?? MUTED}{' '}
                              {st.mismatch && <Tag tone="warning">Lệch</Tag>}
                            </td>
                            <td className="tabular px-3 py-2 text-right">
                              {st.hours_deducted ? `−${formatNumber(st.hours_deducted)}` : MUTED}
                            </td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                )}
                <p className="text-caption text-fg-muted">
                  Một học sinh một dòng. Ô của giáo viên quyết định trạng thái chính thức. Thẻ Lệch:
                  điểm danh của trung tâm khác của giáo viên, chỉ để đối chiếu.
                </p>
              </section>
            )}

            {excluded.length > 0 && (
              <section className="mt-6 flex flex-col gap-2" aria-labelledby="buoi02-excluded">
                <h3
                  id="buoi02-excluded"
                  className="text-caption font-semibold tracking-wide text-fg-muted uppercase"
                >
                  Học sinh không vào danh sách
                </h3>
                <ul className="flex flex-col gap-1 text-body">
                  {excluded.map((e) => (
                    <li key={e.student_id}>
                      {e.full_name}: {EXCLUDED_LABEL[e.reason_code] ?? e.reason_code}
                    </li>
                  ))}
                </ul>
              </section>
            )}
          </>
        )}
        {tab === 'review' && (
          <section className="mt-6 flex flex-col gap-2" aria-labelledby="buoi02-review">
            <h3
              id="buoi02-review"
              className="text-caption font-semibold tracking-wide text-fg-muted uppercase"
            >
              Nhận xét của giáo viên
            </h3>
            {!listed || s.status_code === 'HUY_CO_PHI' || s.status_code === 'HUY_KHONG_PHI' ? (
              <p className="text-body text-fg-muted">
                Chưa có nhận xét: giáo viên nhập sau buổi học.
              </p>
            ) : (
              <ul className="flex flex-col gap-1 text-body">
                {reviews.map((r) => (
                  <li key={r.student_id}>
                    <b>{r.full_name}</b>:{' '}
                    {r.comment ?? <span className="text-fg-muted">chưa có</span>}
                  </li>
                ))}
              </ul>
            )}
          </section>
        )}
        {tab === 'edits' && s.status_code === 'DONE' && (
          <SessionEditRequests
            rows={editRequests.data ?? []}
            loading={editRequests.isPending}
            error={editRequests.isError ? errorOf(editRequests.error).message : null}
            students={students}
            perms={{
              canApprove: access.can('ATTENDANCE', 'DUYET'),
              // Tạm (C-30-15): chưa có vai quản lý đào tạo, duyệt nhận xét chỉ hiện cho Admin (quyền phân hệ Quản trị).
              isAdmin: access.can('ADMIN', 'XEM'),
            }}
            onCorrect={(studentId) => {
              setCorrectFor(studentId);
              setCorrecting(true);
            }}
          />
        )}
      </RecordDetail>
      <CancelSessionDialog
        sessionId={s.id}
        isPrivateClass={s.class_type_code === 'LR'}
        open={cancelling}
        onClose={() => setCancelling(false)}
      />
      <MoveSessionDialog session={s} open={moving} onClose={() => setMoving(false)} />
      <AddTrialDialog sessionId={s.id} open={addingTrial} onClose={() => setAddingTrial(false)} />
      <ChangeStaffDialog
        sessionId={s.id}
        branchId={s.branch_id}
        teacherId={s.teacher_id}
        assistantId={s.assistant_id}
        open={changingStaff}
        onClose={() => setChangingStaff(false)}
      />
      <ProxyAttendanceDialog
        sessionId={s.id}
        students={students}
        open={proxying}
        onClose={() => setProxying(false)}
      />
      <CorrectAttendanceDialog
        sessionId={s.id}
        students={students}
        open={correcting}
        initialStudentId={correctFor}
        onClose={() => {
          setCorrecting(false);
          setCorrectFor('');
        }}
      />
      <NoticeDialog
        open={missing.length > 0}
        onOpenChange={(o) => {
          if (!o) setMissing([]);
        }}
        title="Chưa đánh dấu Done được"
        message={
          <>
            <span>Buổi này còn thiếu:</span>
            <ul className="mt-1 flex list-disc flex-col gap-1.5 pl-5">
              {missing.map((m) => {
                const target = missingTarget(m);
                return (
                  <li key={m}>
                    {m}
                    {target === 'attendance' && (
                      <>
                        {' · '}
                        <button
                          type="button"
                          className="focus-ring text-link hover:underline"
                          onClick={() => {
                            setMissing([]);
                            setTab('attendance');
                          }}
                        >
                          {MISSING_LINK_LABEL.attendance}
                        </button>
                      </>
                    )}
                    {target === 'review' && (
                      <>
                        {' · '}
                        <FromLink
                          to={`/crm/buoi-hoc/${s.id}/nhan-xet`}
                          className="focus-ring text-link hover:underline"
                        >
                          {MISSING_LINK_LABEL.review}
                        </FromLink>
                      </>
                    )}
                  </li>
                );
              })}
            </ul>
          </>
        }
      />
      <ConfirmDialog
        open={confirming}
        onOpenChange={setConfirming}
        title="Chốt danh sách buổi này?"
        description="Danh sách học sinh chốt ngay theo ghi danh hiện tại. Ghi danh sinh sau không lọt vào danh sách."
        confirmLabel="Chốt danh sách"
        cancelLabel="Để sau"
        busy={close.isPending}
        onConfirm={() => void doClose()}
      />
    </>
  );
}

/** Dòng 117 (mig 973): buổi đã huỷ có buổi thêm vào cuối lịch thì hiện liên kết «Buổi thay thế». */
function ReplacementLine({ sessionId }: { sessionId: string }) {
  const q = useSessionReplacement(sessionId, true);
  if (!q.data) return null;
  const r = q.data;
  return (
    <span className="mt-1 block">
      Buổi thay thế:{' '}
      <FromLink to={`/crm/buoi-hoc/${r.id}`}>
        {r.session_no !== null ? `Buổi ${r.session_no} · ` : ''}
        {formatDate(r.session_date)}
      </FromLink>
    </span>
  );
}
