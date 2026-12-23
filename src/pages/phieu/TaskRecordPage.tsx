// CS-06 Chi tiết phiếu nghiệp vụ (canvas CSN06): thông tin phiếu, thanh trạng thái, các nút theo trạng thái (Trình, Duyệt, Từ chối, Thực hiện, Huỷ),
// nội dung Cập nhật hồ sơ (trước/sau) và dòng thời gian. Luật chặn thật ở hàm DB (AS-10, R-CS-07); nút chỉ là gợi ý theo `can_approve` và quyền.
import { useMemo, useState } from 'react';
import { useParams } from 'react-router';
import { useCrumbTail } from '../../layout/CrumbTail';
import { errorOf, useDb } from '../../lib/db';
import { formatDate, formatDateTime } from '../../lib/format';
import { FeeTransferSection } from './FeeTransferSection';
import { ScheduleSection } from './ScheduleSection';
import { StopMoneyPreviewSection } from './StopMoneyPreviewSection';
import {
  MONEY_MODES,
  REFUND_KINDS,
  TRANSFER_BRANCH_KIND,
  TRANSFER_KINDS,
} from './businessTaskForm';
import { useDestBranches } from './useTaskCreate';
import { useAccess } from '../../nav/AccessContext';
import { DetailField, DetailSection, RecordDetail } from '../../record/Detail';
import { Button } from '../../ui/Button';
import { Chatter } from '../../ui/Chatter';
import { Tag } from '../../ui/Data';
import { ConfirmDialog, FormDialog, Summary } from '../../ui/Dialogs';
import { Alert, Spinner } from '../../ui/Feedback';
import { QueryErrorView } from '../../ui/QueryErrorView';
import { TextAreaField } from '../../ui/Field';
import type { StageStep } from '../../ui/Stage';
import { useToast } from '../../ui/toastContext';
import { taskStatusTone } from './phieuConfig';
import { approvalRows } from './approvalRows';
import { taskTimeline } from './phieuTimeline';
import { classLine, classTeachers } from './transferSummary';
import { taskFeatureOffMessage } from './taskFeature';
import {
  LEVEL_ROLE_LABEL,
  TASK_FIELD_LABEL,
  TASK_STATUS_LABEL,
  TASK_TYPE_LABEL,
} from './phieuTypes';
import {
  runTaskAction,
  useRefreshTasks,
  useHoldBackdateSessions,
  useTaskContext,
  useTaskRecord,
  type TaskAction,
} from './usePhieuData';
import { TASK_ACTION_DONE, waitingApprovalText } from './taskText';
import { FromLink } from '../../layout/FromLink';

const STEPS: StageStep[] = ['NHAP', 'CHO_DUYET', 'DA_DUYET', 'DA_THUC_HIEN'].map((code) => ({
  code,
  label: TASK_STATUS_LABEL[code] ?? code,
}));

/** Giá trị cũ để hiện: chuỗi hoặc số, rỗng thì «—». */
const beforeText = (v: unknown) =>
  typeof v === 'string' || typeof v === 'number' ? String(v) : '—';

/** Câu dưới hộp Duyệt (canvas CSN06): bạn duyệt ở cấp nào; cấp cuối thì phiếu sang Đã duyệt và người tạo bấm Thực hiện, chưa cuối thì chuyển cấp kế. */
function approveHint(level: number, levels: string[]): string {
  const role = (l: string | undefined) => (l ? (LEVEL_ROLE_LABEL[l] ?? l) : '');
  const head = `Bạn duyệt ở cấp ${level}: ${role(levels[level - 1])}. `;
  return level >= levels.length
    ? `${head}Sau khi duyệt, phiếu sang Đã duyệt và người tạo bấm Thực hiện.`
    : `${head}Sau khi duyệt, phiếu chuyển lên cấp ${level + 1}: ${role(levels[level])}.`;
}

type Asking = { action: 'approve' | 'reject' | 'cancel' | 'execute' } | null;

export function TaskRecordPage() {
  const { id } = useParams();
  const supabase = useDb();
  const access = useAccess();
  const toast = useToast();
  const refresh = useRefreshTasks();
  const record = useTaskRecord(id);
  const destBranches = useDestBranches(
    record.data?.task.payload.kind_code === TRANSFER_BRANCH_KIND,
  );
  const context = useTaskContext(
    record.data?.task.payload,
    record.data?.task.task_type,
    record.data?.task.status_code === 'DA_THUC_HIEN',
  );
  const [asking, setAsking] = useState<Asking>(null);
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const task = record.data?.task;
  useCrumbTail(task?.code ?? '');
  const entries = useMemo(() => taskTimeline(record.data?.events ?? []), [record.data]);

  if (record.isPending) return <Spinner label="Đang tải phiếu…" />;
  if (record.isError || !task || !record.data)
    return (
      <QueryErrorView error={record.error} subject="phiếu" onRetry={() => void record.refetch()} />
    );
  const ticket = record.data.ticket;
  const canEdit = access.can('TICKET', 'SUA');
  // Thực hiện, Huỷ phiếu: chỉ vai trò có quyền «Thực hiện phiếu» trong ma trận (CSKH, Trưởng cơ sở, Admin); Tư vấn, Giáo viên, Trợ giảng chỉ xem (hàm DB cũng chặn).
  const canAct = canEdit && access.can('TICKET', 'THUC_HIEN');
  // Công tắc tính năng của cơ sở phiếu: tắt thì khoá Gửi duyệt, Duyệt, Thực hiện kèm câu rõ ràng (hàm DB cũng chặn).
  const featureOff = taskFeatureOffMessage(task.task_type, access.featureOnAt, task.branch_code);
  const open = ['NHAP', 'CHO_DUYET', 'DA_DUYET'].includes(task.status_code);
  const needsNote = asking?.action === 'reject' || asking?.action === 'cancel';

  const close = () => {
    setAsking(null);
    setNote('');
    setError(null);
  };
  const run = async (action: TaskAction, text?: string) => {
    setBusy(true);
    setError(null);
    try {
      await runTaskAction(supabase, action, task.id, text);
      close();
      toast({ tone: 'success', title: `${TASK_ACTION_DONE[action]} ${task.code}.` });
      await refresh();
    } catch (cause) {
      setError(errorOf(cause).message);
    } finally {
      setBusy(false);
    }
  };

  const changes = task.payload.changes ?? {};
  // Giá trị cũ: lúc thực hiện (result.before) nếu đã thực hiện; chưa thì bản chụp lúc tạo phiếu (mig 982); phiếu cũ không có thì «Không ghi lại».
  const before = task.result?.before ?? task.payload.before ?? null;

  return (
    <>
      <RecordDetail
        kind="Phiếu nghiệp vụ"
        // Soi UX CSKH vòng hai dòng 5: tiêu đề là mã phiếu + loại; mã ticket gốc ở dòng «Ticket gốc», không lên tiêu đề (dễ nhầm phiếu với ticket).
        title={`${task.code} · ${TASK_TYPE_LABEL[task.task_type] ?? task.task_type}`}
        mode="view"
        readOnly
        showEdit={false}
        onEdit={() => undefined}
        onSave={() => undefined}
        onCancel={() => undefined}
        onRefresh={() => refresh()}
        headerActions={
          <>
            {task.status_code === 'NHAP' && canEdit && (
              <Button variant="primary" loading={busy} onClick={() => void run('submit')}>
                Gửi duyệt
              </Button>
            )}
            {task.status_code === 'CHO_DUYET' && task.can_approve && (
              <>
                <Button
                  variant="primary"
                  disabled={featureOff !== null}
                  onClick={() => setAsking({ action: 'approve' })}
                >
                  Duyệt
                </Button>
                <Button onClick={() => setAsking({ action: 'reject' })}>Từ chối</Button>
              </>
            )}
            {task.status_code === 'DA_DUYET' && canAct && (
              <Button
                variant="primary"
                disabled={featureOff !== null}
                onClick={() => setAsking({ action: 'execute' })}
              >
                Thực hiện
              </Button>
            )}
            {open && canAct && (
              <Button onClick={() => setAsking({ action: 'cancel' })}>Huỷ phiếu</Button>
            )}
          </>
        }
        stage={
          ['TU_CHOI', 'DA_HUY'].includes(task.status_code)
            ? undefined
            : {
                steps: STEPS,
                current: task.status_code,
                forwardOnly: true,
                onSelect: () => undefined,
              }
        }
        stageShowCode={false}
        stageNote="Đổi trạng thái bằng các nút ở trên."
        aside={
          <Chatter
            entries={entries}
            status="ready"
            canWrite={false}
            onSend={() => Promise.resolve()}
            searchPeople={() => Promise.resolve([])}
          />
        }
      >
        {featureOff && (
          <div className="mb-4">
            <Alert tone="warning">{featureOff}</Alert>
          </div>
        )}
        {task.status_code === 'CHO_DUYET' && !task.can_approve && (
          // Soi UX CS-06: không có nút Duyệt thì nói lý do, để người tạo không tưởng là lỗi quyền.
          <div className="mb-4">
            <Alert tone="info">
              {waitingApprovalText(task.level, task.levels, task.next_approver)}
            </Alert>
          </div>
        )}
        {/* CSN06a «Lỗi lưu»: lỗi khi Gửi duyệt (không có hộp thoại) hiện ngay trên phiếu, giữ nguyên nội dung, có nút Thử lại. */}
        {error && asking === null && (
          <div className="mb-4">
            <Alert tone="danger">
              <span className="flex flex-wrap items-center gap-3">
                <span>
                  <b>Chưa lưu được phiếu.</b> {error} Nội dung vẫn còn trên màn hình.
                </span>
                <Button loading={busy} onClick={() => void run('submit')}>
                  Thử lại
                </Button>
              </span>
            </Alert>
          </div>
        )}
        {/* Hai cột chỉ khi thân bản ghi đủ rộng (theo khung chứa, không theo màn): có cột phải 380 px thì ở 1294 px thân chỉ ~600 px, một cột. */}
        <div className="@container">
          <div className="grid grid-cols-1 gap-x-10 gap-y-6 @3xl:grid-cols-2">
            <DetailSection title="Thông tin phiếu">
              <DetailField label="Mã phiếu" mode="view" value={task.code} />
              <DetailField
                label="Loại phiếu"
                mode="view"
                value={TASK_TYPE_LABEL[task.task_type] ?? task.task_type}
              />
              <DetailField
                label="Trạng thái"
                mode="view"
                value={
                  <Tag tone={taskStatusTone(task.status_code)} dot>
                    {TASK_STATUS_LABEL[task.status_code] ?? task.status_code}
                  </Tag>
                }
              />
              <DetailField
                label="Ticket gốc"
                mode="view"
                value={
                  <FromLink className="text-link underline" to={`/crm/ticket/${ticket.id}`}>
                    {ticket.code} · {ticket.title}
                  </FromLink>
                }
              />
              <DetailField label="Học sinh" mode="view" value={ticket.student_name ?? ''} />
              {task.payload.enrollment_id && (
                <DetailField
                  label="Ghi danh"
                  mode="view"
                  value={context.data?.enrollmentCode ?? ''}
                />
              )}
              <DetailField
                label="Cơ sở"
                mode="view"
                value={access.branchName(task.branch_code) ?? task.branch_code}
              />
              <DetailField label="Người tạo" mode="view" value={task.created_by_name ?? ''} />
              <DetailField label="Lý do" mode="view" value={task.reason} />
              {task.reject_reason && (
                <DetailField label="Lý do từ chối" mode="view" value={task.reject_reason} />
              )}
              {task.cancel_reason && (
                <DetailField label="Lý do huỷ" mode="view" value={task.cancel_reason} />
              )}
            </DetailSection>
            <DetailSection title="Duyệt">
              <table aria-label="Các cấp duyệt" className="mb-4 w-full text-body">
                <thead>
                  <tr className="text-left text-caption text-fg-muted">
                    <th className="py-1 pr-3 font-medium">Cấp</th>
                    <th className="py-1 pr-3 font-medium">Vai trò</th>
                    <th className="py-1 pr-3 font-medium">Người duyệt</th>
                    <th className="py-1 pr-3 font-medium">Kết quả</th>
                    <th className="py-1 font-medium">Lúc</th>
                  </tr>
                </thead>
                <tbody>
                  {approvalRows(
                    task.levels,
                    task.status_code,
                    record.data?.events ?? [],
                    (l) => LEVEL_ROLE_LABEL[l] ?? l,
                    task.next_approver ?? null,
                  ).map((r) => (
                    <tr key={r.level} className="border-t border-border">
                      <td className="py-1 pr-3">Cấp {r.level}</td>
                      <td className="py-1 pr-3">{r.role}</td>
                      <td className="py-1 pr-3">{r.approver ?? '—'}</td>
                      <td className="py-1 pr-3">{r.result}</td>
                      <td className="py-1">{r.at ? formatDateTime(r.at) : '—'}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
              {task.submitted_at && (
                <DetailField
                  label="Trình lúc"
                  mode="view"
                  value={formatDateTime(task.submitted_at)}
                />
              )}
              {task.approved_at && (
                <DetailField
                  label="Duyệt xong lúc"
                  mode="view"
                  value={formatDateTime(task.approved_at)}
                />
              )}
              {task.executed_at && (
                <DetailField
                  label="Thực hiện lúc"
                  mode="view"
                  value={formatDateTime(task.executed_at)}
                />
              )}
            </DetailSection>
          </div>
        </div>
        {(task.task_type === 'BAO_LUU' || task.task_type === 'CHUYEN_LOP') && (
          <div className="mt-6">
            <DetailSection
              title={`Nội dung ${task.task_type === 'BAO_LUU' ? 'bảo lưu' : 'chuyển lớp'}`}
            >
              {/* Soi UX CS-06: người duyệt thấy lớp nào → lớp nào và lý do đã chọn, không phải mở ghi danh. */}
              <DetailField
                label={task.task_type === 'CHUYEN_LOP' ? 'Lớp hiện tại → Lớp mới' : 'Lớp'}
                mode="view"
                value={
                  task.task_type === 'CHUYEN_LOP' && task.payload.to_class_id
                    ? `${context.data?.fromClass ?? 'Chưa xếp lớp'} → ${context.data?.toClass ?? ''}`
                    : (context.data?.fromClass ?? 'Chưa xếp lớp')
                }
              />
              {context.data?.reasonName && (
                <DetailField label="Nhóm lý do" mode="view" value={context.data.reasonName} />
              )}
              {task.task_type === 'BAO_LUU' ? (
                task.payload.return_date !== undefined ? (
                  // 968 (Q-135): phiếu mới mang ngày; gia hạn không có ngày bắt đầu (nối tiếp bản đang chạy).
                  <>
                    <DetailField
                      label="Ngày bắt đầu"
                      mode="view"
                      value={
                        task.payload.start_date
                          ? formatDate(task.payload.start_date)
                          : 'Nối tiếp bảo lưu đang chạy'
                      }
                    />
                    <DetailField
                      label="Ngày học lại"
                      mode="view"
                      value={formatDate(task.payload.return_date)}
                    />
                  </>
                ) : (
                  <DetailField
                    label="Số tháng bảo lưu"
                    mode="view"
                    value={task.payload.months !== undefined ? String(task.payload.months) : ''}
                  />
                )
              ) : (
                <>
                  <DetailField
                    label="Loại chuyển"
                    mode="view"
                    value={
                      TRANSFER_KINDS.find((k) => k.value === task.payload.kind_code)?.label ?? ''
                    }
                  />
                  {task.payload.kind_code === TRANSFER_BRANCH_KIND ? (
                    <DetailField
                      label="Cơ sở mới"
                      mode="view"
                      value={
                        destBranches.data?.find((b) => b.id === task.payload.dest_branch_id)
                          ?.name ?? ''
                      }
                    />
                  ) : (
                    <DetailField
                      label="Hiệu lực từ ngày"
                      mode="view"
                      value={task.payload.start_date ? formatDate(task.payload.start_date) : ''}
                    />
                  )}
                </>
              )}
            </DetailSection>
          </div>
        )}
        {task.task_type === 'HOAN_PHI' && (
          <div className="mt-6">
            <DetailSection title="Hoàn học phí">
              <DetailField
                label="Hình thức hoàn"
                mode="view"
                value={REFUND_KINDS.find((k) => k.value === task.payload.kind)?.label ?? ''}
              />
              {task.payload.kind === 'MOT_PHAN' && (
                <DetailField
                  label="Số giờ hoàn"
                  mode="view"
                  value={task.payload.hours !== undefined ? String(task.payload.hours) : ''}
                />
              )}
            </DetailSection>
          </div>
        )}
        {task.task_type === 'DUNG_HOC' && (
          <div className="mt-6">
            <DetailSection title="Dừng học">
              <DetailField
                label="Ngày dừng"
                mode="view"
                value={task.payload.stop_date ? formatDate(task.payload.stop_date) : ''}
              />
              <DetailField
                label="Xử lý tiền còn lại"
                mode="view"
                value={
                  MONEY_MODES.find((m) => m.value === (task.payload.money_mode ?? 'GIU_SO_DU'))
                    ?.label ?? ''
                }
              />
              <p className="text-caption text-fg-muted">
                Dừng học đóng ghi danh; giờ tặng còn lại huỷ. Hoàn tiền: hoàn phí toàn bộ theo giá
                gốc, trừ phí xử lý. Giữ số dư: giờ mua còn lại × giá sau ưu đãi, không trừ phí. Ngày
                dừng chỉ ghi nhận, không đổi cách tính giờ.
              </p>
            </DetailSection>
          </div>
        )}
        {(task.task_type === 'DUNG_HOC' || task.task_type === 'HOAN_PHI') &&
          ['NHAP', 'CHO_DUYET', 'DA_DUYET'].includes(task.status_code) && (
            <div className="mt-6">
              <StopMoneyPreviewSection taskId={task.id} taskType={task.task_type} />
            </div>
          )}
        {task.task_type === 'CHUYEN_PHI' && (
          <div className="mt-6">
            <FeeTransferSection
              taskId={task.id}
              kindCode={task.payload.kind_code}
              showTable={['NHAP', 'CHO_DUYET', 'DA_DUYET'].includes(task.status_code)}
            />
          </div>
        )}
        {task.task_type === 'DOI_LICH' && (
          <div className="mt-6">
            <ScheduleSection task={task} ticketId={ticket.id} canReadOptions={canEdit} />
          </div>
        )}
        {task.task_type === 'CAP_NHAT_HO_SO' && (
          <div className="mt-6">
            <DetailSection
              title={`Nội dung cập nhật (${task.payload.entity === 'PARENT' ? 'phụ huynh' : 'học sinh'})`}
            >
              {Object.entries(changes).map(([field, value]) => (
                <DetailField
                  key={field}
                  label={TASK_FIELD_LABEL[field] ?? field}
                  mode="view"
                  value={
                    <>
                      <span
                        className={
                          before && field in before
                            ? 'text-fg-muted line-through'
                            : 'text-fg-muted italic'
                        }
                      >
                        {before && field in before ? beforeText(before[field]) : 'Không ghi lại'}
                      </span>{' '}
                      → {value}
                    </>
                  }
                />
              ))}
            </DetailSection>
          </div>
        )}
      </RecordDetail>
      <FormDialog
        open={asking !== null && asking.action !== 'execute'}
        onOpenChange={(o) => !o && close()}
        title={
          asking?.action === 'approve'
            ? 'Duyệt phiếu'
            : asking?.action === 'reject'
              ? 'Từ chối phiếu'
              : 'Huỷ phiếu'
        }
        subtitle={task.code}
        confirmLabel={
          asking?.action === 'approve'
            ? 'Duyệt'
            : asking?.action === 'reject'
              ? 'Từ chối'
              : 'Huỷ phiếu'
        }
        tone={asking?.action === 'approve' ? 'primary' : 'danger'}
        canSubmit={!needsNote || note.trim() !== ''}
        busy={busy}
        error={error}
        onSubmit={() => asking && asking.action !== 'execute' && void run(asking.action, note)}
      >
        <TextAreaField
          label={needsNote ? 'Lý do' : 'Ghi chú duyệt'}
          required={needsNote}
          value={note}
          onChange={(e) => setNote(e.target.value)}
        />
        {asking?.action === 'reject' && (
          <p className="text-caption text-fg-muted">
            Bắt buộc. Phiếu về trạng thái Từ chối, người tạo sửa và gửi lại.
          </p>
        )}
        {asking?.action === 'cancel' && (
          <p className="text-caption text-fg-muted">Phiếu không xoá được, chỉ chuyển sang Huỷ.</p>
        )}
        {asking?.action === 'approve' && record.data.transfer && (
          <Summary
            rows={[
              { label: 'Học sinh', value: ticket.student_name ?? '—' },
              { label: 'Lớp hiện tại', value: classLine(record.data.transfer.from_class) },
              {
                label: 'Lớp mới',
                value:
                  [
                    classLine(record.data.transfer.to_class),
                    classTeachers(record.data.transfer.to_class) &&
                      `GV ${classTeachers(record.data.transfer.to_class)}`,
                  ]
                    .filter(Boolean)
                    .join(' · ') || '—',
              },
              {
                label: 'Bắt đầu học',
                value: `${record.data.transfer.start_date ? formatDate(record.data.transfer.start_date) : '—'} · còn ${record.data.transfer.hours_left} giờ`,
              },
            ]}
          />
        )}
        {asking?.action === 'approve' && task.task_type === 'BAO_LUU' && (
          <BackdateSessions taskId={task.id} />
        )}
        {asking?.action === 'approve' && (
          <p className="text-caption text-fg-muted">{approveHint(task.level, task.levels)}</p>
        )}
      </FormDialog>
      <ConfirmDialog
        open={asking?.action === 'execute'}
        onOpenChange={(o) => !o && close()}
        title="Thực hiện phiếu?"
        description="Hồ sơ sẽ được cập nhật theo nội dung phiếu, ticket chuyển sang Đã xử lý. Không hoàn tác bằng nút."
        confirmLabel="Thực hiện"
        busy={busy}
        error={error}
        onConfirm={() => void run('execute')}
      />
    </>
  );
}

/** Hộp Duyệt phiếu Bảo lưu lùi ngày (968, Q-135): liệt kê buổi từ ngày bắt đầu tới hôm nay; giờ đã trừ không tự hoàn. */
function BackdateSessions({ taskId }: { taskId: string }) {
  const q = useHoldBackdateSessions(taskId, true);
  if (q.isPending) return <Spinner />;
  if (q.isError) return <Alert tone="danger">Chưa tải được buổi trong khoảng bảo lưu.</Alert>;
  if (q.data.length === 0) return null;
  return (
    <Alert tone="warning">
      <p>
        Ngày bắt đầu lùi về trước hôm nay: {q.data.length} buổi nằm trong khoảng bảo lưu. Giờ đã trừ
        không tự hoàn; xử lý riêng nếu cần.
      </p>
      <ul className="mt-1 list-disc pl-5">
        {q.data.map((s) => (
          <li key={s.session_id}>
            {formatDate(s.session_date)} · {s.class_code}
            {s.session_no !== null ? ` · buổi ${s.session_no}` : ''}
            {s.teacher_status_name ? ` · ${s.teacher_status_name}` : ''}
            {s.deducted ? ' · đã trừ giờ' : ''}
          </li>
        ))}
      </ul>
    </Alert>
  );
}
