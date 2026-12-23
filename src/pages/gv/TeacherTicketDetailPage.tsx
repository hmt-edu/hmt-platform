// GV2-06 Hỗ trợ · Chi tiết ticket (khung GV2-06_chi_tiet_ticket): thông tin yêu cầu, Trao đổi, «Gửi phản hồi», «Xác nhận đã ổn», «Chưa ổn, mở lại».
// Dữ liệu: app.teacher_ticket_detail (migration 749, bọc get_ticket): người chỉ là giáo viên không thấy ghi chú nội bộ, chữ trên dòng lịch sử khác,
// ô xử lý khiếu nại (R-GV-25, chặn ở DB). Ghi: teacher_reply_ticket, teacher_confirm_ticket, teacher_reopen_ticket. Đính kèm ảnh chờ R2 (giai đoạn 4).
import { GvAvatar } from '../../ui/GvAvatar';
import { GvStatusChip } from '../../ui/GvStatusChip';
import { ticketStatusTone } from '../../ui/gvStatusTone';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState, type ReactNode } from 'react';
import { useParams } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { formatDateTime } from '../../lib/format';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { FormDialog } from '../../ui/Dialogs';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { INPUT_CLASS, TextAreaField } from '../../ui/Field';
import { StickyActionBar } from '../../ui/StickyActionBar';
import { useMedia } from '../../ui/useMedia';
import { useToast } from '../../ui/toastContext';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';
import { TicketSteps } from './TicketSteps';
import {
  TICKET_STAGE_CODES,
  categoryPath,
  natureText,
  sessionLabel,
  statusName,
  ticketStageCurrent,
  type TicketDetail,
} from './ticketLogic';
import { useTicketPriorityNames } from './useTicketPriorities';
import { className } from './classesLogic';
import { useMyClassList } from './useClassNames';

const MUTED = <span className="text-fg-muted">—</span>;

export function TeacherTicketDetailPage() {
  const { ticketId = '' } = useParams();
  const supabase = useDb();
  const client = useQueryClient();
  const toast = useToast();
  const priorityName = useTicketPriorityNames();
  const myClasses = useMyClassList();
  const [reply, setReply] = useState('');
  const [reopening, setReopening] = useState(false);
  const [reason, setReason] = useState('');
  // Dưới ngưỡng laptop: ô phản hồi dính đáy (khung GV2-06_dt_chi_tiet).
  const phone = useMedia('(max-width: 1023px)');
  const query = useQuery({
    queryKey: ['gv-ticket', ticketId],
    retry: false,
    queryFn: () => rpc<TicketDetail>(supabase, 'teacher_ticket_detail', { p_id: ticketId }),
  });
  const done = async () => {
    await Promise.all([
      client.invalidateQueries({ queryKey: ['gv-ticket', ticketId] }),
      client.invalidateQueries({ queryKey: ['gv-tickets'] }),
    ]);
  };
  const send = useMutation({
    mutationFn: () =>
      rpc<string>(supabase, 'teacher_reply_ticket', { p_id: ticketId, p_text: reply }),
    onSuccess: async () => {
      setReply('');
      await done();
      toast({ tone: 'success', title: 'Đã gửi phản hồi' });
    },
  });
  const confirm = useMutation({
    mutationFn: () => rpc<void>(supabase, 'teacher_confirm_ticket', { p_id: ticketId }),
    onSuccess: async () => {
      await done();
      toast({ tone: 'success', title: 'Đã xác nhận, yêu cầu đã đóng' });
    },
  });
  const reopen = useMutation({
    mutationFn: () =>
      rpc<void>(supabase, 'teacher_reopen_ticket', { p_id: ticketId, p_reason: reason }),
    onSuccess: async () => {
      setReopening(false);
      setReason('');
      await done();
      toast({ tone: 'success', title: 'Đã mở lại yêu cầu' });
    },
  });

  if (query.isPending) return <Spinner />;
  if (query.isError) {
    const error = errorOf(query.error);
    if (isForbidden(query.error)) return <GvForbidden />;
    return (
      <StateView
        kind={error.code === 'HMT_KHONG_TIM_THAY' ? 'empty' : 'error'}
        title={
          error.code === 'HMT_KHONG_TIM_THAY'
            ? 'Không mở được yêu cầu này'
            : 'Không tải được yêu cầu'
        }
        actions={
          <>
            {error.code !== 'HMT_KHONG_TIM_THAY' && (
              <Button onClick={() => void query.refetch()}>Thử lại</Button>
            )}
            <ButtonLink to="/gv/ho-tro">Về Hỗ trợ</ButtonLink>
          </>
        }
      >
        {error.code === 'HMT_KHONG_TIM_THAY'
          ? 'Thầy cô chỉ mở được yêu cầu mình tạo hoặc được giao. Yêu cầu do người khác tạo trên lớp của thầy cô chỉ xem tóm tắt ở danh sách.'
          : error.message}
      </StateView>
    );
  }
  const { ticket: t, events, viewer, session } = query.data;
  const path = categoryPath(t);
  // Canvas GV14c: hiện TÊN lớp (môn, khối), mã lớp để nhỏ; lớp không có trong danh sách của thầy cô thì giữ mã.
  const mine = myClasses?.find((c) => c.class_code === t.class_code);
  const classLabel: ReactNode = t.class_code ? (
    <>
      {mine ? className(mine) : t.class_code}
      {mine && <span className="block text-caption font-normal text-fg-muted">{t.class_code}</span>}
    </>
  ) : (
    MUTED
  );
  const info: [string, ReactNode][] = [
    ['Nhóm', path ?? MUTED],
    ['Lớp', classLabel],
    // Khung GV2-06_chi_tiet_ticket: dòng «Buổi» khi yêu cầu gắn buổi.
    ...(session ? ([['Buổi', sessionLabel(session)]] as [string, ReactNode][]) : []),
    ['Học sinh', t.student_name ?? MUTED],
    ['Người tạo', viewer.created_by_name ?? MUTED],
    ['Người phụ trách', t.assignee_name ?? MUTED],
    ['Tạo', formatDateTime(t.created_at)],
    ['Hạn', t.resolve_due_at ? formatDateTime(t.resolve_due_at) : MUTED],
  ];
  const busy = send.isPending || confirm.isPending || reopen.isPending;

  return (
    <div className="flex flex-col gap-4 p-3">
      <div>
        <ButtonLink to="/gv/ho-tro" variant="ghost">
          ‹ Quay lại
        </ButtonLink>
      </div>
      <header className="flex flex-wrap items-start gap-2">
        <div className="flex grow flex-col gap-1">
          <h1 className="text-h2">Yêu cầu {t.code}</h1>
          <p className="font-display text-h3">{t.title}</p>
          <div className="flex flex-wrap gap-2">
            <GvStatusChip tone={ticketStatusTone(t.status_code)}>
              {statusName(t.status_code)}
            </GvStatusChip>
            {t.nature_code && <Tag tone="neutral">{natureText(t.nature_code)}</Tag>}
            <Tag tone={t.priority_code === 'KHAN' ? 'danger' : 'neutral'}>
              {priorityName(t.priority_code)}
            </Tag>
            {t.sla_state === 'QUA_HAN' && <Tag tone="danger">Quá hạn</Tag>}
            {t.sla_state === 'SAP_QUA_HAN' && <Tag tone="warning">Sắp quá hạn</Tag>}
          </div>
        </div>
      </header>

      {/* Thanh 5 bước chỉ để xem (đổi trạng thái do người xử lý ở CRM): vòng tròn dấu ✓ nối gạch trong một thẻ (artifact GV14c). */}
      <TicketSteps
        steps={TICKET_STAGE_CODES.map((code) => ({ code, label: statusName(code) }))}
        current={ticketStageCurrent(t.status_code)}
      />

      {/* Artifact GV14c: laptop hai cột; trái là Mô tả (kèm Kết quả xử lý) rồi Trao đổi, phải là khối xác nhận (khi Đã xử lý) rồi Thông tin.
          Cột phải đứng trước trong thứ tự trang để điện thoại thấy nút xác nhận trước. */}
      <div className="grid gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
        <div className="flex flex-col gap-4 lg:order-2 lg:self-start">
          {viewer.can_confirm && (
            <section
              aria-label="Xác nhận kết quả"
              className="flex flex-col gap-2 rounded-lg border border-brand-200 bg-brand-50 p-4"
            >
              <p className="font-semibold">Người phụ trách đã xử lý.</p>
              <p className="text-caption text-fg-muted">
                Bấm «Xác nhận đã ổn» để đóng yêu cầu, hoặc mở lại kèm lý do.
              </p>
              <Button
                variant="primary"
                icon="check"
                fullWidth
                loading={confirm.isPending}
                disabled={busy}
                onClick={() => confirm.mutate()}
              >
                Xác nhận đã ổn
              </Button>
              <Button fullWidth disabled={busy} onClick={() => setReopening(true)}>
                Chưa ổn, mở lại
              </Button>
              {confirm.isError && <Alert tone="danger">{errorOf(confirm.error).message}</Alert>}
            </section>
          )}
          <section
            aria-labelledby="ticket-info"
            className="rounded-lg border border-border bg-surface p-4"
          >
            <h2 id="ticket-info" className="mb-2 text-h4">
              Thông tin
            </h2>
            <dl className="grid grid-cols-[max-content_1fr] gap-x-4 gap-y-2">
              {info.map(([label, value]) => (
                <div key={label} className="contents">
                  <dt className="text-fg-muted">{label}</dt>
                  <dd>{value}</dd>
                </div>
              ))}
            </dl>
          </section>
        </div>

        <div className="flex flex-col gap-4 lg:order-1">
          <section
            aria-labelledby="ticket-desc"
            className="rounded-lg border border-border bg-surface p-4"
          >
            <h2 id="ticket-desc" className="text-h4">
              Mô tả
            </h2>
            <p className="whitespace-pre-line">{t.description ?? '—'}</p>
            {t.resolution && (
              <>
                <h3 className="mt-3 border-t border-border pt-3 text-label text-fg-muted">
                  Kết quả xử lý
                </h3>
                <p className="whitespace-pre-line">{t.resolution}</p>
              </>
            )}
            {t.cancel_reason && (
              <>
                <h3 className="mt-3 text-label text-fg-muted">Lý do huỷ</h3>
                <p className="whitespace-pre-line">{t.cancel_reason}</p>
              </>
            )}
          </section>

          <section
            aria-labelledby="ticket-talk"
            className="flex flex-col gap-3 rounded-lg border border-border bg-surface p-4"
          >
            <h2 id="ticket-talk" className="text-h4">
              Trao đổi
            </h2>
            <ol aria-label="Lịch sử trao đổi" className="flex flex-col gap-3">
              {events.map((e) =>
                e.event_type === 'DOI_TRANG_THAI' ? (
                  <li key={e.id} className="flex gap-2 text-caption text-fg-muted">
                    <span
                      aria-hidden="true"
                      className="mt-1.5 size-2 shrink-0 rounded-full bg-border-strong"
                    />
                    <span>
                      {formatDateTime(e.created_at)} · Trạng thái:{' '}
                      {e.from_status ? statusName(e.from_status) : '—'} →{' '}
                      {e.to_status ? statusName(e.to_status) : '—'}
                    </span>
                  </li>
                ) : e.event_type === 'TAO' ? (
                  <li key={e.id} className="flex gap-2 text-caption text-fg-muted">
                    <span
                      aria-hidden="true"
                      className="mt-1.5 size-2 shrink-0 rounded-full bg-brand-600"
                    />
                    <span>
                      {formatDateTime(e.created_at)} · Tạo yêu cầu
                      {e.created_by_name ? ` · ${e.created_by_name}` : ''}
                    </span>
                  </li>
                ) : e.note ? (
                  <li key={e.id} className="flex gap-3 rounded-control bg-surface-subtle p-3">
                    <GvAvatar name={e.created_by_name ?? ''} size="sm" />
                    <div className="min-w-0">
                      <p className="text-caption text-fg-muted">
                        <b className="text-fg">{e.created_by_name ?? '—'}</b> ·{' '}
                        {formatDateTime(e.created_at)}
                      </p>
                      <p className="whitespace-pre-line">{e.note}</p>
                    </div>
                  </li>
                ) : null,
              )}
            </ol>
            <p className="text-caption text-fg-muted">
              Ghi chú nội bộ của người xử lý không hiển thị cho giáo viên.
            </p>
            {viewer.can_reply && !phone && (
              <div className="flex flex-col gap-2 border-t border-border pt-3">
                <TextAreaField
                  label="Phản hồi"
                  rows={3}
                  placeholder="Viết phản hồi cho người phụ trách…"
                  value={reply}
                  onChange={(ev) => setReply(ev.target.value)}
                  error={send.isError ? errorOf(send.error).message : null}
                />
                <div>
                  <Button
                    variant={viewer.can_confirm ? 'secondary' : 'primary'}
                    loading={send.isPending}
                    disabled={busy || reply.trim() === ''}
                    onClick={() => send.mutate()}
                  >
                    Gửi phản hồi
                  </Button>
                </div>
              </div>
            )}
          </section>
        </div>
      </div>

      {/* GV2-06_dt_chi_tiet: điện thoại có ô phản hồi một dòng dính đáy, nút gửi là biểu tượng (nút ảnh chờ R2, chưa hiện). */}
      {viewer.can_reply && phone && (
        <StickyActionBar>
          <div className="flex w-full flex-col gap-1">
            {send.isError && <Alert tone="danger">{errorOf(send.error).message}</Alert>}
            <div className="flex w-full items-center gap-2">
              <input
                aria-label="Phản hồi"
                placeholder="Viết phản hồi…"
                className={INPUT_CLASS}
                value={reply}
                onChange={(ev) => setReply(ev.target.value)}
              />
              <Button
                variant="primary"
                icon="send"
                loading={send.isPending}
                disabled={busy || reply.trim() === ''}
                onClick={() => send.mutate()}
              >
                <span className="sr-only">Gửi phản hồi</span>
              </Button>
            </div>
          </div>
        </StickyActionBar>
      )}
      {reopening && (
        <FormDialog
          open
          onOpenChange={(o) => !o && !reopen.isPending && setReopening(false)}
          title="Chưa ổn, mở lại"
          subtitle={t.code}
          confirmLabel="Mở lại"
          canSubmit={reason.trim() !== '' && !reopen.isPending}
          busy={reopen.isPending}
          error={reopen.isError ? errorOf(reopen.error).message : null}
          onSubmit={() => reopen.mutate()}
        >
          <TextAreaField
            label="Lý do"
            required
            rows={3}
            value={reason}
            onChange={(ev) => setReason(ev.target.value)}
            help="Người xử lý và thầy cô cùng thấy lý do này trong Trao đổi."
          />
        </FormDialog>
      )}
    </div>
  );
}
