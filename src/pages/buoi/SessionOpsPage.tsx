// BUOI-03 Điểm danh một buổi (đường dẫn /crm/diem-danh/buoi/:id), dựng theo khung SOI2_BUOI15_* (canvas Soi UX 2, Chat 14:59; dùng chung BUOI-11).
// Vận hành bấm là lưu (app.set_attendance_ops, mỗi lần chỉ gửi em vừa đổi); «Còn lại: Có mặt» điểm danh hết em chưa chọn; «Hoàn tác» trả lại một bước.
// Cột Giáo viên chỉ đọc, chỉ hiện khi giáo viên đã điểm danh; lệch thì ghi «Lệch» (R-DD-02, R-DD-03). Lý do liên hệ, ghi chú: R-DD-06 («Khác» cần ghi chú).
// Buổi Nháp: chưa có danh sách (R-GIO-08). Buổi Done: chỉ xem; sửa sau Done ở bản ghi buổi.
import { useQueryClient } from '@tanstack/react-query';
import { useRef, useState } from 'react';
import { useParams } from 'react-router';
import { useCrumbTail } from '../../layout/CrumbTail';
import { FromLink } from '../../layout/FromLink';
import { errorOf, rpc, useDb } from '../../lib/db';
import { formatDateWeekday } from '../../lib/format';
import { Button, IconButton } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { Field } from '../../ui/Field';
import { Icon } from '../../ui/icons';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { AttendanceStatusMark } from '../../ui/AttendanceStatus';
import { cn } from '../../ui/cn';
import { useToast } from '../../ui/toastContext';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import {
  ABSENT_CODES,
  PRESENT_CODE,
  attendanceSummary,
  changeOne,
  hasOpsNote,
  isMismatch,
  markRestPresent,
  statusOf,
  type StatusChange,
  type StatusOverlay,
} from './opsBoard';
import { sessionTone } from './sessionConfig';
import { classLabel, sessionNoLabel } from './sessionLogic';
import type { OpsSheet, OpsStudent } from './sessionTypes';
import { useOpsSheet, useSessionRecord, type OpsEntry } from './useSessionData';
import { useSaveVisibleNote, useVisibleNotes } from '../diem-danh/useAttendanceData';

type Statuses = OpsSheet['statuses'];

/** Màu nút đang chọn theo khung: Có mặt xanh, Muộn vàng, Vắng có phép đỏ nhạt, Vắng không phép đỏ đậm. */
const PRESSED_CLASS: Record<string, string> = {
  CO_MAT: 'bg-success-subtle text-on-success-subtle',
  DI_MUON: 'bg-warning-subtle text-on-warning-subtle',
  VANG_CO_PHEP: 'bg-danger-subtle text-on-danger-subtle',
  VANG_KHONG_PHEP: 'bg-danger-solid text-on-solid',
};

/** Bốn nút liền nhau, chữ ngắn kèm biểu tượng như màn Điểm danh (dòng 62), tên đầy đủ ở title; điện thoại xếp 2×2, cao 44px. */
export function StatusSegment({
  name,
  statuses,
  value,
  disabled,
  narrow,
  onSelect,
}: {
  name: string;
  statuses: Statuses;
  value: string | null;
  disabled: boolean;
  narrow: boolean;
  onSelect: (code: string) => void;
}) {
  return (
    <div
      role="group"
      aria-label={`Điểm danh ${name}`}
      className={cn(
        'overflow-hidden rounded-control border border-border',
        narrow ? 'grid grid-cols-2' : 'inline-flex',
      )}
    >
      {statuses.map((s, i) => {
        const on = value === s.code;
        return (
          <button
            key={s.code}
            type="button"
            aria-pressed={on}
            // Soi UX Đào tạo dòng 62 (Chat 23:01): cùng bộ chữ ngắn với màn Điểm danh «Có / Muộn / Phép / Vắng»; chữ đủ ở title và tên đọc.
            aria-label={s.name}
            title={s.name}
            disabled={disabled}
            onClick={() => onSelect(s.code)}
            className={cn(
              'focus-ring px-3 text-body whitespace-nowrap',
              narrow ? 'h-11' : 'h-9',
              narrow
                ? cn(i >= 2 && 'border-t border-border', i % 2 === 1 && 'border-l border-border')
                : i > 0 && 'border-l border-border',
              on
                ? cn('font-semibold', PRESSED_CLASS[s.code] ?? 'bg-selected text-on-selected')
                : 'bg-surface hover:bg-hover',
              disabled && 'opacity-60',
            )}
          >
            <AttendanceStatusMark code={s.code} name={s.name} />
          </button>
        );
      })}
    </div>
  );
}

/** Ô Lý do liên hệ và Ghi chú của một em: chọn lý do là lưu; ghi chú lưu khi rời ô. «Khác» chờ có ghi chú rồi mới lưu. */
function DetailFields({
  st,
  sheet,
  disabled,
  visibleNote,
  visibleNoteError,
  onSave,
}: {
  st: OpsStudent;
  sheet: OpsSheet;
  disabled: boolean;
  /** «Ghi chú gửi giáo viên» đang lưu; undefined là đang tải (ô khoá để không gõ đè chữ chưa về). */
  visibleNote: string | null | undefined;
  /** Đọc ghi chú lỗi: ô vẫn khoá nhưng phải nói lý do (Tester 21:17 #1960). */
  visibleNoteError: boolean;
  onSave: (entry: OpsEntry) => void;
}) {
  const [reason, setReason] = useState(st.contact_reason_code ?? '');
  const [note, setNote] = useState(st.ops_note ?? '');
  const needsNote = sheet.reasons.find((r) => r.code === reason)?.requires_note === true;
  const waiting = needsNote && note.trim() === '';
  function save(nextReason: string, nextNote: string) {
    const r = nextReason === '' ? null : nextReason;
    const n = nextNote.trim() === '' ? null : nextNote.trim();
    const needs = sheet.reasons.find((x) => x.code === r)?.requires_note === true;
    if (needs && n === null) return;
    if (r === st.contact_reason_code && n === (st.ops_note ?? null)) return;
    onSave({ student_id: st.student_id, contact_reason_code: r, note: n });
  }
  return (
    <div className="flex flex-wrap items-start gap-2.5">
      <Field
        label="Lý do liên hệ"
        className="min-w-0 flex-[1_1_18rem]"
        error={waiting ? 'Lý do «Khác» cần ghi chú.' : null}
      >
        {(f) => (
          <OptionalSelect
            {...f}
            label={`Lý do liên hệ · ${st.full_name}`}
            value={reason}
            onChange={(v) => {
              setReason(v);
              save(v, note);
            }}
            options={sheet.reasons.map((x) => ({ value: x.code, label: x.name }))}
            placeholder="Chọn lý do"
            disabled={disabled}
          />
        )}
      </Field>
      <Field label="Ghi chú" className="min-w-0 flex-[1_1_16rem]">
        {(f) => (
          <input
            {...f}
            aria-label={`Ghi chú · ${st.full_name}`}
            value={note}
            placeholder="Nhập ghi chú"
            disabled={disabled}
            onChange={(e) => setNote(e.target.value)}
            onBlur={() => save(reason, note)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') save(reason, note);
            }}
            className="focus-ring h-control w-full rounded-control border border-border bg-surface px-2.5 text-body"
          />
        )}
      </Field>
      <VisibleNoteField
        key={visibleNote === undefined ? 'tai' : 'xong'}
        sessionId={sheet.session.id}
        st={st}
        saved={visibleNote}
        loadError={visibleNoteError}
        disabled={disabled}
      />
    </div>
  );
}

/**
 * «Ghi chú gửi giáo viên» (R-DD-05, mig 872; Chat 17:45 24/12, Soi UX Đào tạo 59): tách khỏi ghi chú lý do liên hệ, giáo viên đọc ở bước Điểm
 * danh. Lưu khi rời ô hoặc Enter như ô Ghi chú; dùng chung hàm đọc, ghi với màn Điểm danh (app.set_attendance_ops_visible_note).
 */
export function VisibleNoteField({
  sessionId,
  st,
  saved,
  loadError = false,
  disabled,
}: {
  sessionId: string;
  st: OpsStudent;
  saved: string | null | undefined;
  loadError?: boolean | undefined;
  disabled: boolean;
}) {
  const toast = useToast();
  const save = useSaveVisibleNote();
  const [text, setText] = useState(saved ?? '');
  // Chữ vừa gửi đi: Enter rồi rời ô (ô khoá khi đang lưu cũng làm rời ô) không gửi lần hai (Tester 21:17 #1960).
  const sent = useRef(saved ?? '');
  function commit() {
    const next = text.trim();
    if (saved === undefined || save.isPending || next === sent.current) return;
    const previous = sent.current;
    sent.current = next;
    save.mutate(
      { sessionId, studentId: st.student_id, note: next },
      {
        onSuccess: () => toast({ tone: 'success', title: 'Đã lưu ghi chú gửi giáo viên' }),
        onError: (e) => {
          sent.current = previous;
          toast({ tone: 'danger', title: errorOf(e).message });
        },
      },
    );
  }
  return (
    <Field
      label="Ghi chú gửi giáo viên"
      className="min-w-0 flex-[1_1_16rem]"
      error={
        loadError && saved === undefined
          ? 'Chưa tải được ghi chú cũ nên ô đang khoá. Tải lại trang để thử lại.'
          : null
      }
    >
      {(f) => (
        <input
          {...f}
          aria-label={`Ghi chú gửi giáo viên · ${st.full_name}`}
          value={text}
          placeholder="Giáo viên đọc khi điểm danh"
          maxLength={500} // allow-number: khớp giới hạn của hàm DB set_attendance_ops_visible_note
          disabled={disabled || saved === undefined || save.isPending}
          onChange={(e) => setText(e.target.value)}
          onBlur={commit}
          onKeyDown={(e) => {
            if (e.key === 'Enter') commit();
          }}
          className="focus-ring h-control w-full rounded-control border border-border bg-surface px-2.5 text-body"
        />
      )}
    </Field>
  );
}

/** Trang /crm/diem-danh/buoi/:id: đầu trang + bảng điểm danh. */
export function SessionOpsPage() {
  const { id } = useParams();
  const s = useOpsSheet(id).data?.session;
  useCrumbTail(s ? `Điểm danh · ${classLabel(s.subject_name, s.class_code)}` : null);
  return id ? <AttendanceBoard sessionId={id} showHeader /> : null;
}

/**
 * Bảng điểm danh vận hành của một buổi (khung SOI2_BUOI15): dùng ở trang riêng và ở tab «Điểm danh» của bản ghi buổi (khung SOI2_BUOI02_diem_danh).
 * `showHeader`: hiện đầu trang (tên màn, tình trạng, lớp, giờ, liên kết về bản ghi buổi).
 */
export function AttendanceBoard({
  sessionId,
  showHeader = false,
  trialIds,
}: {
  sessionId: string;
  showHeader?: boolean | undefined;
  /** Em học thử (bản ghi buổi đã có cờ này): dòng ghi thêm thẻ «Học thử». */
  trialIds?: ReadonlySet<string> | undefined;
}) {
  const id = sessionId;
  const query = useOpsSheet(id);
  const record = useSessionRecord(id);
  const notes = useVisibleNotes(id ? [id] : []);
  const supabase = useDb();
  const client = useQueryClient();
  const toast = useToast();
  const narrow = useMedia(NARROW_TABLE);
  // Bản vừa bấm (chưa kịp tải lại), gắn với lần tải dữ liệu đang hiện: dữ liệu máy chủ mới về thì bản này tự hết hiệu lực.
  const [pending, setPending] = useState<{ at: number; map: StatusOverlay }>({ at: 0, map: {} });
  const [open, setOpen] = useState<Record<string, boolean>>({});
  const [saving, setSaving] = useState(0);
  const [error, setError] = useState<string | null>(null);
  // Các lần lưu chạy nối nhau: bấm nhanh hai lần cùng một em thì lần sau luôn thắng.
  const queue = useRef<Promise<void>>(Promise.resolve());

  const overlay: StatusOverlay = pending.at === query.dataUpdatedAt ? pending.map : {};
  function setOverlay(f: (o: StatusOverlay) => StatusOverlay) {
    setPending((p) => ({
      at: query.dataUpdatedAt,
      map: f(p.at === query.dataUpdatedAt ? p.map : {}),
    }));
  }

  /** Lưu rồi tải lại bảng; `after` nhận tình trạng buổi sau khi lưu (lần bấm cuối có thể làm buổi tự Done, R-GIO-06). */
  function send(entries: OpsEntry[], after?: (statusAfter: string | undefined) => void) {
    setSaving((n) => n + 1);
    queue.current = queue.current.then(async () => {
      try {
        await rpc<number>(supabase, 'set_attendance_ops', {
          p_session_id: id,
          p_entries: entries,
        });
        setError(null);
        await client.invalidateQueries({ queryKey: ['session-ops-sheet', id] });
        after?.(client.getQueryData<OpsSheet>(['session-ops-sheet', id])?.session.status_code);
      } catch (e) {
        setError(errorOf(e).message);
        setOverlay((o) => {
          const next = { ...o };
          for (const x of entries) delete next[x.student_id];
          return next;
        });
        // Lỗi: tải lại để bảng hiện đúng bản máy chủ.
        await client.invalidateQueries({ queryKey: ['session-ops-sheet', id] });
      } finally {
        setSaving((n) => n - 1);
        void client.invalidateQueries({ queryKey: ['session-record', id] });
      }
    });
  }

  function apply(change: StatusChange | null) {
    if (change === null) return;
    setOverlay((o) => ({
      ...o,
      ...Object.fromEntries(change.next.map((x) => [x.student_id, x.status_code ?? null])),
    }));
    send(change.next, (statusAfter) =>
      // Ra soát 15:35 (THẤP): buổi vừa tự Done thì không còn sửa được, không hiện «Hoàn tác» (bấm sẽ báo HMT_BUOI_CHUA_CHOT).
      statusAfter === 'DONE'
        ? toast({ tone: 'success', title: 'Đã lưu. Buổi đã đủ điều kiện và tự Hoàn thành.' })
        : toast({
            tone: 'success',
            title: 'Đã lưu',
            action: {
              label: 'Hoàn tác',
              onClick: () => {
                setOverlay((o) => ({
                  ...o,
                  ...Object.fromEntries(
                    change.prev.map((x) => [x.student_id, x.status_code ?? null]),
                  ),
                }));
                send(change.prev);
              },
            },
          }),
    );
  }

  if (query.isPending) return <Spinner />;
  if (query.isError || !query.data) {
    const err = errorOf(query.error);
    const forbidden = err.code === 'HMT_KHONG_CO_QUYEN';
    return (
      <StateView
        kind={forbidden ? 'forbidden' : 'not-found'}
        title={
          forbidden ? 'Bạn không có quyền ghi điểm danh phía vận hành' : 'Không tìm thấy buổi học'
        }
      >
        {forbidden
          ? 'Chỉ CSKH và Admin ghi điểm danh phía vận hành. Giáo viên điểm danh ở cổng giáo viên. Nếu cần, hãy liên hệ quản trị viên của trung tâm.'
          : err.message}
      </StateView>
    );
  }
  const sheet = query.data;
  const sess = sheet.session;
  const rec = record.data?.session;
  const done = sess.status_code === 'DONE';
  const editable = sheet.listed && !done;
  const statusList = sheet.students.map((st) => statusOf(st, overlay));
  const rest = statusList.filter((x) => x === null).length;
  const showTeacher = sheet.students.some((st) => st.teacher_status_code !== null);
  const mismatches = sheet.students.filter((st) => isMismatch(st, overlay)).length;
  const canRest = editable && rest > 0 && sheet.statuses.some((x) => x.code === PRESENT_CODE);
  const teacherName = (code: string | null) =>
    sheet.statuses.find((x) => x.code === code)?.name ?? null;
  const sessionLine = [
    sessionNoLabel(sess.session_no),
    formatDateWeekday(sess.session_date),
    `${sess.start_time}–${sess.end_time}`,
    rec?.room_name ?? '',
  ]
    .filter((x) => x !== '')
    .join(' · ');
  const showDetail = (st: OpsStudent) => {
    const code = statusOf(st, overlay);
    return (
      open[st.student_id] ??
      ((code !== null && ABSENT_CODES.includes(code)) ||
        st.contact_reason_code !== null ||
        st.ops_note !== null ||
        Boolean(notes.data?.get(`${sess.id}:${st.student_id}`)))
    );
  };
  // Tester dòng 15 (staging 25/12): em đã có «Ghi chú gửi giáo viên» mà biểu tượng trông như chưa có. Có ghi chú (gửi GV hoặc
  // ghi chú vận hành) thì biểu tượng màu cam, có chấm, nhãn đọc ghi «đã có ghi chú».
  const hasNote = (st: OpsStudent) =>
    hasOpsNote(st, notes.data?.get(`${sess.id}:${st.student_id}`));
  const noteButton = (st: OpsStudent) => (
    <span className="relative inline-flex">
      <IconButton
        icon="chat"
        label={`Ghi chú cho ${st.full_name}${hasNote(st) ? ' (đã có ghi chú)' : ''}`}
        aria-expanded={showDetail(st)}
        className={hasNote(st) ? 'text-brand-700' : undefined}
        onClick={() => setOpen((o) => ({ ...o, [st.student_id]: !showDetail(st) }))}
      />
      {hasNote(st) && (
        <span
          aria-hidden="true"
          data-testid="co-ghi-chu"
          className="pointer-events-none absolute top-1 right-1 size-2 rounded-full bg-brand-500"
        />
      )}
    </span>
  );
  const segment = (st: OpsStudent) => (
    <StatusSegment
      name={st.full_name}
      statuses={sheet.statuses}
      value={statusOf(st, overlay)}
      disabled={!editable}
      narrow={narrow}
      onSelect={(code) => apply(changeOne(st, overlay, code))}
    />
  );
  const detail = (st: OpsStudent) => (
    <DetailFields
      key={`${st.student_id}-${query.dataUpdatedAt}`}
      st={st}
      sheet={sheet}
      disabled={!editable}
      visibleNote={notes.data ? (notes.data.get(`${sess.id}:${st.student_id}`) ?? null) : undefined}
      visibleNoteError={notes.isError}
      onSave={(entry) => send([entry])}
    />
  );
  const teacherCell = (st: OpsStudent) => (
    <span className="inline-flex items-center gap-2 text-fg-muted">
      {teacherName(st.teacher_status_code) ?? ''}
      {isMismatch(st, overlay) && <Tag tone="warning">Lệch</Tag>}
    </span>
  );

  return (
    <div className={cn('flex flex-col gap-4', showHeader && 'p-4')}>
      {showHeader && (
        <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
          <h1 className="font-display text-h2">Điểm danh</h1>
          <Tag tone={sessionTone(sess.status_code)}>{rec?.status_name ?? ''}</Tag>
          <span className="flex flex-wrap items-center gap-x-2.5 text-body text-fg-muted">
            <span className="font-semibold text-fg">
              {classLabel(sess.subject_name, sess.class_code)}
            </span>
            <span>{sessionLine}</span>
          </span>
          <FromLink
            to={`/crm/buoi-hoc/${sess.id}`}
            className="focus-ring ml-auto text-link hover:underline"
          >
            Về bản ghi buổi
          </FromLink>
        </div>
      )}

      <section
        aria-label="Điểm danh"
        className="flex flex-col rounded-box border border-border bg-surface"
      >
        <div className="flex items-center gap-3 border-b border-border px-4 py-3">
          <h2 className="font-semibold">
            Điểm danh{sheet.listed ? ` · ${sheet.students.length} học sinh` : ''}
          </h2>
          {editable && (
            <span
              role="status"
              className="ml-auto inline-flex items-center gap-1 text-caption text-fg-muted"
            >
              {saving > 0 ? (
                'Đang lưu…'
              ) : (
                <>
                  <Icon name="check" size={16} className="text-success" />
                  Đã lưu
                </>
              )}
            </span>
          )}
        </div>

        {!sheet.listed && (
          <StateView kind="empty" title="Buổi chưa chốt danh sách, chưa điểm danh được">
            Danh sách sinh khi buổi chuyển sang Đã chốt. Hệ thống tự chốt trước giờ bắt đầu; bấm
            Chốt danh sách ở bản ghi buổi để chốt ngay.
          </StateView>
        )}

        {sheet.listed && (
          <div
            className={cn(
              'flex gap-3 border-b border-border px-4 py-3',
              narrow ? 'flex-col' : 'flex-wrap items-center',
            )}
          >
            {canRest && (
              <Button
                variant="primary"
                fullWidth={narrow}
                onClick={() => apply(markRestPresent(sheet.students, overlay))}
              >
                Còn lại: Có mặt
              </Button>
            )}
            <span className="text-body font-semibold">{attendanceSummary(statusList)}</span>
            {mismatches > 0 && (
              <span className={narrow ? '' : 'ml-auto'}>
                <Tag tone="warning">{mismatches} em lệch với giáo viên</Tag>
              </span>
            )}
          </div>
        )}

        {done && (
          <div className="px-4 pt-3">
            <Alert tone="info">
              Buổi đã Hoàn thành, đã trừ giờ: điểm danh chỉ còn xem. Sai thì Trưởng cơ sở sửa kèm lý
              do ở bản ghi buổi.
            </Alert>
          </div>
        )}
        {error && (
          <div className="px-4 pt-3">
            <Alert tone="danger">{error}</Alert>
          </div>
        )}

        {sheet.listed && narrow && (
          <ul className="flex flex-col gap-2.5 p-3" aria-label="Danh sách học sinh">
            {sheet.students.map((st, i) => (
              <li
                key={st.student_id}
                className="flex flex-col gap-2.5 rounded-box border border-border bg-surface p-3"
              >
                <div className="flex items-center gap-2">
                  <span className="text-caption text-fg-muted">{i + 1}</span>
                  <span className="font-semibold">{st.full_name}</span>
                  {trialIds?.has(st.student_id) && <Tag tone="info">Học thử</Tag>}
                  <span className="ml-auto font-mono text-caption text-fg-muted">
                    {st.student_code}
                  </span>
                  {noteButton(st)}
                </div>
                {segment(st)}
                {showTeacher && st.teacher_status_code !== null && (
                  <p className="text-caption">Giáo viên: {teacherCell(st)}</p>
                )}
                {showDetail(st) && detail(st)}
              </li>
            ))}
          </ul>
        )}

        {sheet.listed && !narrow && (
          <div className="overflow-x-auto">
            <table className="w-full text-body" aria-label="Danh sách học sinh">
              <thead>
                <tr className="border-b border-border text-left text-caption text-fg-muted">
                  <th className="w-10 px-3 py-2 text-right font-semibold">#</th>
                  <th className="w-72 px-3 py-2 font-semibold">Học sinh</th>
                  <th className="px-3 py-2 font-semibold">Điểm danh</th>
                  {showTeacher && <th className="w-48 px-3 py-2 font-semibold">Giáo viên</th>}
                  <th className="w-12 px-3 py-2">
                    <span className="sr-only">Ghi chú</span>
                  </th>
                </tr>
              </thead>
              <tbody>
                {sheet.students.map((st, i) => (
                  <DesktopRow
                    key={st.student_id}
                    index={i + 1}
                    st={st}
                    cols={showTeacher ? 4 : 3}
                    segment={segment(st)}
                    teacher={showTeacher ? teacherCell(st) : null}
                    note={noteButton(st)}
                    trial={trialIds?.has(st.student_id) === true}
                    detail={showDetail(st) ? detail(st) : null}
                  />
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </div>
  );
}

function DesktopRow({
  index,
  st,
  cols,
  segment,
  teacher,
  note,
  detail,
  trial,
}: {
  trial: boolean;
  index: number;
  st: OpsStudent;
  cols: number;
  segment: React.ReactNode;
  teacher: React.ReactNode;
  note: React.ReactNode;
  detail: React.ReactNode;
}) {
  return (
    <>
      <tr className={cn(detail === null && 'border-b border-border')}>
        <td className="px-3 py-1.5 text-right text-fg-muted">{index}</td>
        <td className="px-3 py-1.5">
          <span className="flex flex-col leading-4">
            <span className="font-medium">
              {st.full_name} {trial && <Tag tone="info">Học thử</Tag>}
            </span>
            <span className="font-mono text-caption text-fg-muted">{st.student_code}</span>
          </span>
        </td>
        <td className="px-3 py-1.5">{segment}</td>
        {teacher !== null && <td className="px-3 py-1.5">{teacher}</td>}
        <td className="px-3 py-1.5 text-right">{note}</td>
      </tr>
      {detail !== null && (
        <tr className="border-b border-border bg-page">
          <td />
          <td colSpan={cols} className="px-3 pt-1.5 pb-2">
            {detail}
          </td>
        </tr>
      )}
    </>
  );
}
