// GV-05 Điểm danh (cổng giáo viên, đường dẫn /gv/buoi/:id/diem-danh). Điện thoại: từng em một thẻ; laptop: bảng chấm nhanh (phím 1 đến 4).
// Tự lưu (Chat 09/12 00:45, như thư 23:51): bấm trạng thái thì lưu ngay, không còn nút Lưu. Ô của giáo viên là trạng thái chính thức (R-DD-02); giáo viên không tạo dòng, không đổi tình trạng buổi (R-GV-08).
// Canvas «Cổng Giáo viên» S05 (10/12): bốn ô đếm, bảng có cột Vận hành (chỉ xem) và Lệch, danh sách cuộn trong thẻ.
// Không hiện lý do liên hệ phụ huynh (R-DD-05, R-GV-13).
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useEffect, useRef, useState, type KeyboardEvent } from 'react';
import { useParams } from 'react-router';
import { errorOf, HmtError, rpc, useDb } from '../../lib/db';
import { PANEL, STEP_FOOTER } from './panelClass';
import { AttendanceDialogs } from './AttendanceDialogs';
import { StepGateDialog } from './StepGateDialog';
import { useAttendanceDraft } from './useAttendanceDraft';
import { AutoSaveStatusView } from './AutoSaveStatusView';
import { SHOWN_ON_SCREEN_CODE, useAutoSave } from './useAutoSave';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { ConfirmDialog, NoticeDialog, UnsavedGuard } from '../../ui/Dialogs';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { StickyActionBar } from '../../ui/StickyActionBar';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import { INPUT_CLASS } from '../../ui/Field';
import { useToast } from '../../ui/toastContext';
import { refreshSession } from './sessionCache';
import { AttendanceSegment } from './AttendanceSegment';
import { attendanceLook } from './attendanceLook';
import { SessionHeader } from './SessionHeader';
import { EmptySessionNotice } from './EmptySessionNotice';
import { SessionStepBar } from './SessionStepBar';
import { EditTicketDialog, OpsReportDialog } from './SessionTicketDialogs';
import { needsOpsReport } from './sessionTicket';
import { useSessionOverview } from './useSessionContent';
import {
  countMarked,
  effectiveStatus,
  emptySheetNotice,
  sheetTitle,
  sheetWhen,
  type AttendanceSheet,
  type AttendanceStatus,
  type AttendanceStudent,
} from './attendanceLogic';

/** Chữ của artifact S05 khi chưa điểm danh đủ mà muốn đi tiếp. */
const NOT_ALL_MARKED = 'Hãy điểm danh đủ tất cả học sinh trước khi đi tiếp';

export function TeacherAttendancePage() {
  const { id = '' } = useParams();
  const supabase = useDb();
  const toast = useToast();
  const query = useQuery({
    queryKey: ['gv-attendance', id],
    queryFn: () => rpc<AttendanceSheet>(supabase, 'teacher_attendance_sheet', { p_session_id: id }),
    retry: false,
    refetchOnWindowFocus: false,
  });
  const attendance = useAttendanceDraft(id, query.data);
  // «Báo vận hành» và «Gửi ticket sửa» (5.3: chuyển dần từ màn Buổi dạy) cần thông tin đầu buổi.
  const overview = useSessionOverview(id).data;
  const [dialog, setDialog] = useState<'ops' | 'ticket' | 'tick' | 'reset' | null>(null);
  const [resetting, setResetting] = useState(false);
  const [gateOpen, setGateOpen] = useState(false);
  const { draft, saveError } = attendance;
  const rows = useRef<Record<string, HTMLElement | null>>({});
  const signature = attendance.dirty ? JSON.stringify(draft) : '';
  const auto = useAutoSave({
    enabled: Boolean(query.data?.listed) && query.data?.session.status_code !== 'DONE',
    signature,
    run: async () => {
      if (!(await attendance.save(true)))
        throw new HmtError(SHOWN_ON_SCREEN_CODE, 'xem báo lỗi trên màn.');
    },
  });
  const { schedule } = auto;
  useEffect(() => {
    if (signature) schedule(0);
  }, [signature, schedule]);
  const dirty = auto.pending;

  if (query.isPending) {
    return (
      <Shell title="Điểm danh">
        <Spinner />
      </Shell>
    );
  }
  if (query.isError) {
    const err = errorOf(query.error);
    if (err.code === 'HMT_KHONG_CO_QUYEN' || err.code === 'HMT_KHONG_TIM_THAY') {
      return (
        <StateView
          kind="forbidden"
          title="Bạn không xem được buổi này"
          actions={
            <ButtonLink to="/gv" variant="primary">
              Về Trang chủ
            </ButtonLink>
          }
        >
          Giáo viên và trợ giảng chỉ thấy buổi của lớp mình được phân công. Nếu đây là lớp của bạn,
          hãy liên hệ quản trị viên.
        </StateView>
      );
    }
    return (
      <Shell title="Điểm danh">
        <Alert tone="danger">{err.message}</Alert>
        <div>
          <Button onClick={() => void query.refetch()}>Thử lại</Button>
        </div>
      </Shell>
    );
  }

  const dialogs = overview && (
    <>
      {dialog === 'ticket' && (
        <EditTicketDialog
          overview={overview}
          preferred="DIEM_DANH"
          onClose={() => setDialog(null)}
        />
      )}
      {dialog === 'ops' && <OpsReportDialog overview={overview} onClose={() => setDialog(null)} />}
    </>
  );
  const data = query.data;
  const header = overview && (
    <SessionHeader sessionId={id} heading="Điểm danh" session={overview} />
  );
  const subtitle = `${sheetTitle(data.session)} · ${sheetWhen(data.session)}`;
  if (!data.listed) {
    return (
      <Shell title="Điểm danh" subtitle={subtitle}>
        <Alert tone="info">
          <b>Buổi chưa chốt lịch.</b> Chưa có dòng điểm danh nên chưa điểm danh được. Giáo viên
          không tạo dòng điểm danh.
        </Alert>
        {overview && needsOpsReport(overview, new Date()) && (
          <div>
            <Button variant="primary" icon="headset" onClick={() => setDialog('ops')}>
              Báo vận hành
            </Button>
          </div>
        )}
        {dialogs}
        <StateView kind="empty" title="Chưa có danh sách để điểm danh" headingLevel={2}>
          Danh sách sẽ được hệ thống chốt trước giờ học. Khi chốt xong, các em hiện ở đây.
          <span className="mt-2 block">
            <ButtonLink to="/gv" variant="secondary">
              Về các bước của buổi
            </ButtonLink>
          </span>
        </StateView>
      </Shell>
    );
  }

  const done = data.session.status_code === 'DONE';
  const total = data.students.length;
  const marked = countMarked(data.students, draft);
  const firstStatus = data.statuses[0];
  // Đã điểm danh đủ và không còn bản nháp: hiện tóm tắt, nút «Bước tiếp» và «Sửa điểm danh» (khung GV05_buoc_tiep).
  const allMarked = total > 0 && marked === total;
  // Lớp rỗng: báo trong vùng bảng, ẩn «Tick nhanh», khoá «Tiếp theo» và các bước sau với lý do riêng.
  const noStudents = total === 0;
  const empty = noStudents ? emptySheetNotice(data.excluded) : null;
  const lockReason = empty ? empty.title : NOT_ALL_MARKED;
  // «↺ Làm lại» chỉ bấm được khi có gì để xoá (trạng thái hoặc ghi chú của giáo viên).
  // Tên trạng thái đầu danh mục (Có mặt) viết thường cho nút và hộp «Tick nhanh» (artifact S05).
  const firstName = firstStatus ? firstStatus.name.toLocaleLowerCase('vi') : '';
  const canReset = marked > 0 || data.students.some((s) => s.teacher_note);

  async function saveDraft() {
    if (await auto.flush()) toast({ tone: 'success', title: 'Đã lưu nháp điểm danh.' });
  }

  function choose(student: AttendanceStudent, code: string | null) {
    if (!done) attendance.choose(student, code);
  }

  function onRowKey(event: KeyboardEvent, index: number) {
    if (done || event.target instanceof HTMLInputElement) return; // gõ trong ô ghi chú không phải phím tắt 1–4
    const student = data.students[index];
    if (!student) return;
    const digit = Number(event.key);
    if (digit >= 1 && digit <= data.statuses.length) {
      event.preventDefault();
      choose(student, data.statuses[digit - 1]?.code ?? null);
      const next = data.students[index + 1];
      if (next) rows.current[next.student_id]?.focus();
    } else if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      event.preventDefault();
      const target = data.students[index + (event.key === 'ArrowDown' ? 1 : -1)];
      if (target) rows.current[target.student_id]?.focus();
    }
  }

  return (
    <Shell title="Điểm danh" subtitle={subtitle} header={header}>
      <SessionStepBar
        sessionId={id}
        current={1}
        done={allMarked && !dirty ? [1] : []}
        exam={overview?.review_form === 'DIEM'}
        lock={done || allMarked ? undefined : { from: 2, reason: lockReason }}
      />
      <UnsavedGuard
        when={dirty && !auto.onlySaving}
        title="Rời trang khi còn phần chưa lưu?"
        description="Có thay đổi chưa lưu được. Rời trang thì các thay đổi này sẽ mất."
      />
      {done && (
        <Alert tone="info">
          <div className="flex flex-wrap items-center gap-x-4 gap-y-2">
            <p className="min-w-0 flex-1">
              <b>Buổi đã Hoàn thành: chỉ xem.</b> Sai thì thầy cô gửi ticket để quản lý duyệt.
            </p>
            {overview && (
              <Button icon="headset" onClick={() => setDialog('ticket')}>
                Gửi ticket sửa điểm danh
              </Button>
            )}
          </div>
        </Alert>
      )}
      {/* Buổi không còn em nào: không hiện bốn ô «0 / 0 học sinh» (Ra soát, Chat 12:18 15/12); câu báo ở vùng bảng. */}
      {!empty && (
        <StatusTiles
          statuses={data.statuses}
          values={data.students.map((st) => effectiveStatus(st, draft))}
        />
      )}
      {/* Artifact S05 không có dòng «Đã điểm danh n/N»: giữ cho trình đọc màn hình (vùng sống) và e2e. */}
      <p className="sr-only" role="status">
        Đã điểm danh {marked}/{total}
      </p>

      {/* Laptop: một thẻ, danh sách cuộn trong thẻ (không cuộn cả trang); điện thoại: từng em một thẻ. */}
      {/* Artifact 18ef (Chat 10:10 18/12): thẻ bo 14px, viền rất nhạt, bóng nhẹ; nền trắng kéo tới chân màn dù ít em. */}
      <div className="lg:flex lg:flex-1 lg:flex-col lg:overflow-hidden lg:rounded-panel lg:border lg:border-[var(--gv-cool-100)] lg:bg-surface lg:shadow-panel">
        {/* Artifact S05 (Chat 02:56 15/12): «Tick nhanh» nằm trong thẻ bảng, luôn hiện; bấm ra hộp xác nhận. Lớp rỗng thì ẩn. */}
        {empty ? (
          <EmptySessionNotice notice={empty} />
        ) : (
          <>
            <div className="flex items-center justify-end border-b border-border px-4 py-2 max-lg:mb-2 max-lg:border-0 max-lg:px-0">
              <Button
                variant="secondary"
                icon="check"
                className="border-success-solid text-success-solid hover:bg-success-subtle"
                disabled={done || !firstStatus}
                onClick={() => setDialog('tick')}
              >
                Tick nhanh: {firstName} cả lớp
              </Button>
            </div>
            <div
              aria-hidden="true"
              className={cn(
                'hidden border-b border-border bg-surface px-4 py-2 text-caption font-semibold text-fg',
                ROW,
              )}
            >
              <span>#</span>
              <span>Họ và tên</span>
              <span>Trạng thái điểm danh</span>
              <span>Ghi chú</span>
              <span>Vận hành</span>
              <span>Lệch</span>
              <span>Ghi chú vận hành</span>
            </div>
            <ul
              className="relative flex flex-col gap-2 lg:max-h-[calc(100dvh-29rem)] lg:min-h-64 lg:flex-1 lg:content-start lg:gap-0 lg:overflow-y-auto"
              aria-label="Danh sách em"
            >
              {data.students.map((s, index) => {
                const current = effectiveStatus(s, draft);
                const mismatch =
                  current !== null && s.ops_status_code !== null && s.ops_status_code !== current;
                return (
                  <li
                    key={s.student_id}
                    ref={(el) => {
                      rows.current[s.student_id] = el;
                    }}
                    tabIndex={done ? -1 : 0}
                    onKeyDown={(e) => onRowKey(e, index)}
                    className={cn(
                      'focus-ring flex flex-col gap-2 rounded-control border border-border bg-surface p-3',
                      'lg:rounded-none lg:border-0 lg:border-b lg:px-4 lg:py-1.5',
                      mismatch && 'lg:bg-brand-50',
                      ROW,
                    )}
                  >
                    <span className="hidden text-fg-muted tabular lg:block">{index + 1}</span>
                    <div className="min-w-0">
                      <p className="font-medium">
                        {s.full_name} {s.is_trial && <Tag tone="info">Học thử</Tag>}
                      </p>
                      {s.has_review && (
                        <p className="text-caption text-fg-muted">
                          Đã chấm nhận xét ở bước 3. Đổi sang Vắng thì điểm không được tính.
                        </p>
                      )}
                    </div>
                    <AttendanceSegment
                      studentName={s.full_name}
                      statuses={data.statuses}
                      value={current}
                      disabled={done}
                      onChange={(code) => choose(s, code)}
                    />
                    <TeacherNoteInput
                      key={`${s.student_id}:${s.teacher_note ?? ''}`}
                      sessionId={id}
                      student={s}
                      disabled={done}
                    />
                    <p className="flex items-center gap-2">
                      <span className="text-caption text-fg-muted lg:hidden">Vận hành</span>
                      <OpsStatus status={data.statuses.find((x) => x.code === s.ops_status_code)} />
                    </p>
                    <span className={cn(!mismatch && 'hidden lg:block lg:text-fg-muted')}>
                      {mismatch ? <Tag tone="danger">Lệch</Tag> : '—'}
                    </span>
                    <p className="text-caption text-fg-muted lg:text-body">
                      <span className="lg:hidden">Ghi chú vận hành: </span>
                      {s.ops_visible_note ?? '—'}
                    </p>
                  </li>
                );
              })}
            </ul>
            {/* Artifact 18ef: dải thông tin cuối thẻ. Chưa có giờ đồng bộ ở máy chủ nên chưa ghi «lúc hh:mm». */}
            <p className="flex items-center gap-2 border-t border-info-border bg-info-subtle px-4 py-2 text-caption text-on-info-subtle max-lg:rounded-control max-lg:border">
              <Icon name="info" size={16} className="shrink-0" />
              Điểm danh và ghi chú của bộ phận vận hành đồng bộ từ CRM. Giáo viên chỉ xem.
            </p>
          </>
        )}
      </div>

      {saveError && <Alert tone="danger">{saveError}</Alert>}
      {/* Artifact bản tương tác (Chat 02:52, 02:56 15/12): không có «Lưu nháp» (đã có «Đã lưu tự động»);
          bên trái «↺ Làm lại» (hộp xác nhận), bên phải «‹ Quay lại» cạnh «Tiếp theo». */}
      {!done && (
        <StickyActionBar className={STEP_FOOTER}>
          <Button
            variant="secondary"
            icon="undo"
            className="mr-auto"
            disabled={!canReset || resetting}
            onClick={() => setDialog('reset')}
          >
            Làm lại
          </Button>
          {/* Artifact 18ef: Làm lại | Lưu nháp · Tiếp theo. Không «Quay lại». Tự lưu giữ nguyên; «Lưu nháp» lưu ngay và báo đã lưu. */}
          <AutoSaveStatusView autoLabel status={auto.status} onRetry={() => void auto.flush()} />
          <Button variant="secondary" icon="save" onClick={() => void saveDraft()}>
            Lưu nháp
          </Button>
          {/* Artifact S05 (Ra soát 03:48 15/12): chưa đủ cả lớp thì «Tiếp theo» mờ, không đi được, rê chuột hiện lý do. */}
          {!dirty && allMarked && (
            <ButtonLink to={`/gv/buoi/${id}/noi-dung`} variant="primary" className="max-lg:w-full">
              Tiếp theo: Ghi nội dung buổi
              <Icon name="arrowRight" size={16} />
            </ButtonLink>
          )}
          {!dirty && !allMarked && (
            <Button
              variant="primary"
              aria-disabled="true"
              title={lockReason}
              className="cursor-not-allowed opacity-45 max-lg:w-full"
              onClick={() => setGateOpen(true)}
            >
              Tiếp theo: Ghi nội dung buổi
              <Icon name="arrowRight" size={16} />
            </Button>
          )}
        </StickyActionBar>
      )}
      {done && <p className="text-caption text-fg-muted">Không sửa được ở cổng giáo viên.</p>}

      <AttendanceDialogs attendance={attendance} statuses={data.statuses} />
      {/* Luồng buổi dạy (anh Trường 00:17 16/12): «Tiếp theo» khi chưa đủ thì hộp báo nêu thiếu gì, kèm «Sang Chấm BTVN cũ». */}
      <StepGateDialog
        sessionId={id}
        target="Nội dung buổi"
        items={[
          {
            key: 'attendance',
            title: 'Điểm danh',
            summary: noStudents ? lockReason : `${total - marked} em chưa điểm danh`,
            names: [],
            more: 0,
            path: null,
          },
        ]}
        open={gateOpen}
        onOpenChange={setGateOpen}
      />
      {/* Artifact S05: còn em trống thì hỏi kèm số em, nút «Đồng ý» xanh lá; không còn ai thì báo và chỉ có «Huỷ».
          Hai hộp «Tick nhanh» và «Làm lại điểm danh?» gọn, chân không kẻ ngang (mở artifact 00:2x 16/12). */}
      {firstStatus && total - marked > 0 && (
        <ConfirmDialog
          open={dialog === 'tick'}
          onOpenChange={(open) => !open && setDialog(null)}
          title={`Đánh dấu ${firstName} cả lớp?`}
          description={`Có ${total - marked} học sinh chưa điểm danh sẽ được đánh dấu «${firstStatus.name}». Học sinh đã chọn trạng thái được giữ nguyên.`}
          confirmLabel="Đồng ý"
          tone="success"
          plain
          onConfirm={() => {
            attendance.fillEmpty(firstStatus.code);
            setDialog(null);
          }}
        />
      )}
      {firstStatus && total - marked === 0 && (
        <NoticeDialog
          open={dialog === 'tick'}
          onOpenChange={(open) => !open && setDialog(null)}
          title={`Đánh dấu ${firstName} cả lớp?`}
          message="Tất cả học sinh đã được điểm danh, không còn ai để tick nhanh."
          closeLabel="Huỷ"
        />
      )}
      <ConfirmDialog
        open={dialog === 'reset'}
        onOpenChange={(open) => !open && setDialog(null)}
        title="Làm lại điểm danh?"
        description="Toàn bộ trạng thái và lý do điểm danh của buổi này sẽ bị xoá để bạn điểm danh lại từ đầu. Thao tác này không hoàn tác được."
        confirmLabel="Xoá và làm lại"
        busy={resetting}
        plain
        onConfirm={() => {
          setResetting(true);
          void attendance.reset().finally(() => {
            setResetting(false);
            setDialog(null);
          });
        }}
      />
      {dialogs}
    </Shell>
  );
}

/** Canvas S05: tiêu đề màn cho trình đọc màn hình, thẻ tên buổi nhìn thấy được. */
function Shell({
  title,
  subtitle,
  header,
  children,
}: {
  title: string;
  subtitle?: string | undefined;
  /** Thẻ đầu trang chung của buổi; chưa tải xong thì dùng dòng chữ. */
  header?: React.ReactNode;
  children: React.ReactNode;
}) {
  return (
    <div className="flex w-full flex-1 flex-col gap-3">
      {header || (
        <div className={cn(PANEL, 'bg-surface px-4 py-3')}>
          <h1 className="sr-only">{title}</h1>
          <p className="text-h3">{subtitle ?? title}</p>
        </div>
      )}
      {children}
    </div>
  );
}

/** Cột «Vận hành» (chỉ xem): biểu tượng và chữ màu theo trạng thái. */
function OpsStatus({ status }: { status: AttendanceStatus | undefined }) {
  if (!status) return <>—</>;
  const { icon } = attendanceLook(status);
  return (
    <span className={cn('flex items-center gap-1', OPS_TONE[status.code])}>
      {icon && <Icon name={icon} size={16} />}
      {status.name}
    </span>
  );
}

const OPS_TONE: Record<string, string> = {
  CO_MAT: 'text-on-success-subtle',
  DI_MUON: 'text-on-warning-subtle',
  VANG_CO_PHEP: 'text-on-info-subtle',
  VANG_KHONG_PHEP: 'text-on-danger-subtle',
};

// Số đếm giữ màu trạng thái (artifact 18ef), nhãn và «/ n học sinh» xám; nền nhạt hơn nhãn trạng thái.
const TILE_TONES = [
  'bg-success-subtle/60 [&_svg]:text-on-success-subtle [&_b]:text-on-success-subtle',
  'bg-warning-subtle/60 [&_svg]:text-on-warning-subtle [&_b]:text-on-warning-subtle',
  'bg-info-subtle/60 [&_svg]:text-on-info-subtle [&_b]:text-on-info-subtle',
  'bg-danger-subtle/60 [&_svg]:text-on-danger-subtle [&_b]:text-on-danger-subtle',
];

/** Bốn ô đếm theo trạng thái (thứ tự danh mục máy chủ trả). */
function StatusTiles({
  statuses,
  values,
}: {
  statuses: AttendanceStatus[];
  values: (string | null)[];
}) {
  return (
    <ul aria-label="Số em theo trạng thái" className="grid grid-cols-2 gap-3 lg:grid-cols-4">
      {statuses.map((status, i) => {
        const look = attendanceLook(status);
        return (
          <li
            key={status.code}
            className={cn(
              'flex items-center gap-3 rounded-panel p-3 shadow-panel',
              TILE_TONES[i % TILE_TONES.length],
            )}
          >
            <span className="flex size-10 shrink-0 items-center justify-center rounded-box bg-surface">
              {look.ring && <Icon name={look.ring} />}
            </span>
            {/* Artifact 18ef: nhãn chữ xám đậm; số to gấp đôi cỡ nhãn, «/ n học sinh» xám. */}
            <span className="min-w-0">
              <span className="block text-fg">{status.name}</span>
              <span className="block text-caption text-fg-muted">
                <b className="text-h1 tabular">{values.filter((v) => v === status.code).length}</b>{' '}
                / {values.length} học sinh
              </span>
            </span>
          </li>
        );
      })}
    </ul>
  );
}

const ROW =
  // Artifact 18ef: cột tên vừa phải, bốn nút liền sau tên (cột cố định để tiêu đề thẳng mép nút), cột cuối ăn phần dư.
  'lg:grid lg:grid-cols-[2rem_minmax(0,12rem)_11.5rem_11rem_9rem_4.5rem_minmax(6rem,1fr)] lg:items-center lg:gap-3';

/**
 * Cột «Ghi chú» của giáo viên (S05, R-DD-05, mig 872): lưu khi rời ô, chỉ cột của giáo viên; «Ghi chú vận hành» bên cạnh chỉ xem.
 * Ô tự dựng lại khi bản máy chủ đổi (key theo ghi chú đã lưu).
 */
function TeacherNoteInput({
  sessionId,
  student,
  disabled,
}: {
  sessionId: string;
  student: AttendanceStudent;
  disabled: boolean;
}) {
  const supabase = useDb();
  const client = useQueryClient();
  const toast = useToast();
  const saved = student.teacher_note ?? '';
  async function save(value: string) {
    if (value.trim() === saved.trim()) return;
    try {
      await rpc<number>(supabase, 'set_attendance_teacher_note', {
        p_session_id: sessionId,
        p_entries: [{ student_id: student.student_id, note: value }],
      });
      await refreshSession(client, sessionId);
    } catch (e) {
      toast({ tone: 'danger', title: errorOf(e).message });
    }
  }
  return (
    <input
      aria-label={`Ghi chú của ${student.full_name}`}
      className={INPUT_CLASS}
      defaultValue={saved}
      maxLength={500} // allow-number: khớp giới hạn của hàm DB set_attendance_teacher_note
      placeholder="Ghi chú"
      disabled={disabled}
      onBlur={(event) => void save(event.target.value)}
    />
  );
}
