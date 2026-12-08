// GV-05 Điểm danh (cổng giáo viên, đường dẫn /gv/buoi/:id/diem-danh). Điện thoại: từng em một thẻ; laptop: bảng chấm nhanh (phím 1 đến 4).
// Tự lưu (Chat 09/12 00:45, như thư 23:51): bấm trạng thái thì lưu ngay, không còn nút Lưu. Ô của giáo viên là trạng thái chính thức (R-DD-02); giáo viên không tạo dòng, không đổi tình trạng buổi (R-GV-08).
// Không hiện lý do liên hệ phụ huynh (R-DD-05, R-GV-13). Cột "Vận hành" (trạng thái, chỉ xem) ở màn Buổi dạy.
import { useQuery } from '@tanstack/react-query';
import { useEffect, useRef, type KeyboardEvent } from 'react';
import { useParams } from 'react-router';
import { errorOf, HmtError, rpc, useDb } from '../../lib/db';
import { AttendanceDialogs } from './AttendanceDialogs';
import { useAttendanceDraft } from './useAttendanceDraft';
import { AutoSaveStatusView } from './AutoSaveStatusView';
import { SHOWN_ON_SCREEN_CODE, useAutoSave } from './useAutoSave';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { UnsavedGuard } from '../../ui/Dialogs';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { StickyActionBar } from '../../ui/StickyActionBar';
import { cn } from '../../ui/cn';
import { SessionStepBar } from './SessionStepBar';
import {
  countMarked,
  effectiveStatus,
  sheetTitle,
  sheetWhen,
  summarizeStatuses,
  type AttendanceSheet,
  type AttendanceStatus,
  type AttendanceStudent,
} from './attendanceLogic';

export function TeacherAttendancePage() {
  const { id = '' } = useParams();
  const supabase = useDb();
  const query = useQuery({
    queryKey: ['gv-attendance', id],
    queryFn: () => rpc<AttendanceSheet>(supabase, 'teacher_attendance_sheet', { p_session_id: id }),
    retry: false,
    refetchOnWindowFocus: false,
  });
  const attendance = useAttendanceDraft(id, query.data);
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
              Về trang Hôm nay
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

  const data = query.data;
  const subtitle = `${sheetTitle(data.session)} · ${sheetWhen(data.session)}`;
  if (!data.listed) {
    return (
      <Shell title="Điểm danh" subtitle={subtitle}>
        <Alert tone="info">
          <b>Buổi chưa chốt lịch.</b> Chưa có dòng điểm danh nên chưa điểm danh được. Giáo viên
          không tạo dòng điểm danh.
        </Alert>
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

  function choose(student: AttendanceStudent, code: string | null) {
    if (!done) attendance.choose(student, code);
  }

  function onRowKey(event: KeyboardEvent, index: number) {
    if (done) return;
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
    <Shell title="Điểm danh" subtitle={subtitle}>
      <SessionStepBar current={1} done={allMarked && !dirty ? [1] : []} />
      <UnsavedGuard
        when={dirty && !auto.onlySaving}
        title="Rời trang khi còn phần chưa lưu?"
        description="Có thay đổi chưa lưu được. Rời trang thì các thay đổi này sẽ mất."
      />
      {done && (
        <Alert tone="info">
          <b>Buổi đã Hoàn thành: chỉ xem.</b> Sai thì Trưởng cơ sở sửa ở màn Buổi học (Sửa điểm
          danh).
        </Alert>
      )}
      <div className="flex flex-wrap items-center gap-2">
        <p className="text-body font-semibold">
          Đã điểm danh {marked}/{total}
        </p>
        {!done && firstStatus && marked < total && (
          <Button variant="secondary" onClick={() => attendance.fillEmpty(firstStatus.code)}>
            Còn lại: {firstStatus.name}
          </Button>
        )}
        <AutoSaveStatusView status={auto.status} onRetry={() => void auto.flush()} />
      </div>
      <p className="text-caption text-fg-muted">
        Ô của giáo viên là trạng thái chính thức. Ô trống là chưa điểm danh.
      </p>
      {!done && (
        <p className="hidden text-caption text-fg-muted lg:block">
          Bấm 1–4 chọn trạng thái ({data.statuses.map((s, i) => `${i + 1} ${s.name}`).join(' · ')}),
          tự sang em kế. Mũi tên lên xuống đổi hàng. Tự lưu khi bấm.
        </p>
      )}

      <ul className="flex flex-col gap-2" aria-label="Danh sách em">
        {data.students.map((s, index) => {
          const current = effectiveStatus(s, draft);
          return (
            <li
              key={s.student_id}
              ref={(el) => {
                rows.current[s.student_id] = el;
              }}
              tabIndex={done ? -1 : 0}
              onKeyDown={(e) => onRowKey(e, index)}
              className="focus-ring flex flex-col gap-2 rounded-control border border-border bg-surface p-3 lg:flex-row lg:items-center lg:gap-4"
            >
              <div className="min-w-0 lg:w-64 lg:shrink-0">
                <p className="font-semibold">
                  {s.full_name} {s.is_trial && <Tag tone="info">Học thử</Tag>}
                </p>
                {s.has_review && (
                  <p className="text-caption text-fg-muted">
                    Đã chấm nhận xét ở bước 3. Đổi sang Vắng thì điểm không được tính.
                  </p>
                )}
              </div>
              <StatusButtons
                name={s.full_name}
                statuses={data.statuses}
                value={current}
                disabled={done}
                onChange={(code) => choose(s, code)}
              />
            </li>
          );
        })}
      </ul>

      {saveError && <Alert tone="danger">{saveError}</Alert>}
      {!done && (
        <StickyActionBar stacked>
          {!dirty && allMarked && (
            <p className="text-caption font-semibold" role="status">
              {marked}/{total} · {summarizeStatuses(data.students, data.statuses, draft)}
            </p>
          )}
          {!dirty && (
            <ButtonLink to={`/gv/buoi/${id}/noi-dung`} variant="primary" fullWidth>
              Bước tiếp: Nội dung buổi ›
            </ButtonLink>
          )}
          {!dirty && allMarked && (
            <Button
              variant="secondary"
              onClick={() => rows.current[data.students[0]?.student_id ?? '']?.focus()}
            >
              Sửa điểm danh
            </Button>
          )}
        </StickyActionBar>
      )}
      {done && <p className="text-caption text-fg-muted">Không sửa được ở cổng giáo viên.</p>}

      <AttendanceDialogs attendance={attendance} statuses={data.statuses} />
    </Shell>
  );
}

function Shell({
  title,
  subtitle,
  children,
}: {
  title: string;
  subtitle?: string | undefined;
  children: React.ReactNode;
}) {
  return (
    <div className="flex max-w-3xl flex-col gap-3">
      <div>
        <h1 className="text-h2">{title}</h1>
        {subtitle && <p className="text-body text-fg-muted">{subtitle}</p>}
      </div>
      {children}
    </div>
  );
}

/** Bốn nút chọn một trạng thái (radiogroup); bấm lại nút đang chọn thì bỏ chọn về "chưa điểm danh". */
function StatusButtons({
  name,
  statuses,
  value,
  disabled,
  onChange,
}: {
  name: string;
  statuses: AttendanceStatus[];
  value: string | null;
  disabled: boolean;
  onChange: (code: string | null) => void;
}) {
  return (
    <div role="radiogroup" aria-label={`Trạng thái của ${name}`} className="flex flex-wrap gap-2">
      {statuses.map((s) => {
        const on = value === s.code;
        return (
          <button
            key={s.code}
            type="button"
            role="radio"
            aria-checked={on}
            disabled={disabled}
            onClick={() => onChange(on ? null : s.code)}
            className={cn(
              'focus-ring min-h-11 rounded-control border px-3 text-body',
              on
                ? 'border-border-strong bg-selected font-semibold text-on-selected'
                : 'border-border bg-surface hover:bg-hover',
              disabled && 'opacity-60',
            )}
          >
            {s.name}
          </button>
        );
      })}
    </div>
  );
}
