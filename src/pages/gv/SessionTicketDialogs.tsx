// Khung GV2-01_hop_thoai_ticket và GV2-01_hop_thoai_bao_van_hanh (bản điện thoại: tấm trượt dưới, do Dialog tự đổi).
// Máy chủ kiểm quyền và luật (app.teacher_create_ticket, app.teacher_report_session_ops); lỗi hiện nguyên câu của máy chủ.
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Field, TextAreaField, TextField } from '../../ui/Field';
import { Alert, Spinner } from '../../ui/Feedback';
import { Dialog, Select } from '../../ui/Overlays';
import { useToast } from '../../ui/toastContext';
import type { SessionOverview } from './sessionContent';
import {
  editTicketPayload,
  isEditDraftComplete,
  subjectLine,
  whenLine,
  type EditDraft,
  type EditOptions,
  type EditTarget,
} from './sessionTicket';
import type { MySessionsResult } from './todayLogic';

const DAY_LIMIT = 100; // allow-number: trần số dòng một lần gọi của máy chủ; một ngày dạy không tới mức này

/** Chữ điền sẵn của khung; máy chủ tự ghi đúng câu này vào nội dung ticket. */
const OPS_REPORT_TEXT = 'Đã tới giờ học, danh sách học sinh chưa chốt';

/** Điện thoại: hai nút chia hết chân tấm trượt, cao tối thiểu 44px. */
const FOOTER_BUTTON = 'max-sm:min-h-target max-sm:flex-1';

function SessionLine({ overview }: { overview: SessionOverview }) {
  return (
    <p className="flex flex-wrap items-baseline gap-x-3">
      <span className="font-semibold">{subjectLine(overview)}</span>
      <span className="text-caption text-fg-muted">{overview.class_code}</span>
      <span className="text-caption text-fg-muted">{whenLine(overview)}</span>
    </p>
  );
}

export function EditTicketDialog({
  overview,
  preferred,
  onClose,
}: {
  overview: SessionOverview;
  /** Loại sửa chọn sẵn khi mở hộp. */
  preferred: EditTarget;
  onClose: () => void;
}) {
  const supabase = useDb();
  const toast = useToast();
  const client = useQueryClient();
  const options = useQuery({
    queryKey: ['gv-session-edit-options', overview.session_id],
    queryFn: () =>
      rpc<EditOptions>(supabase, 'teacher_session_edit_options', {
        p_session_id: overview.session_id,
      }),
    retry: false,
    // Mở lại hộp phải thấy yêu cầu vừa gửi.
    gcTime: 0,
  });
  // Màn Buổi dạy chỉ có mã lớp; mã định danh lấy từ buổi của tôi trong ngày đó (lớp ở trạng thái nào cũng có).
  const mine = useQuery({
    queryKey: ['gv-session-class', overview.session_date],
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        p_mode: 'NGAY',
        p_from: overview.session_date,
        p_to: overview.session_date,
        p_limit: DAY_LIMIT,
      }),
    retry: false,
  });
  const [draft, setDraft] = useState<EditDraft>({
    categoryCode: '',
    studentId: '',
    reasonCode: '',
    description: '',
  });
  const send = useMutation({
    mutationFn: (data: Record<string, string>) =>
      rpc<{ id: string; code: string }>(supabase, 'teacher_create_ticket', { p_data: data }),
    onSuccess: (ticket) => {
      void client.invalidateQueries({ queryKey: ['gv-tickets'] });
      toast({ tone: 'success', title: `Đã gửi ticket ${ticket.code}` });
      onClose();
    },
  });

  const data = options.data;
  const category =
    data?.categories.find((c) => c.code === draft.categoryCode) ??
    data?.categories.find((c) => c.edit_target === preferred) ??
    data?.categories[0];
  const current: EditDraft = { ...draft, categoryCode: category?.code ?? '' };
  const classId = mine.data?.rows.find((r) => r.session_id === overview.session_id)?.class_id;
  const pending =
    category &&
    data?.students
      .find((s) => s.id === draft.studentId)
      ?.open_targets.includes(category.edit_target);
  const ready = isEditDraftComplete(current) && classId !== undefined && !pending;
  const loadError = options.error ?? mine.error;

  return (
    <Dialog
      open
      onOpenChange={(open) => !open && onClose()}
      title="Gửi ticket sửa nhận xét hoặc điểm danh"
      footer={
        <>
          <Button className={FOOTER_BUTTON} onClick={onClose}>
            Đóng
          </Button>
          <Button
            variant="primary"
            icon="send"
            className={FOOTER_BUTTON}
            loading={send.isPending}
            disabled={!ready}
            onClick={() => {
              if (data && classId) send.mutate(editTicketPayload(overview, classId, data, current));
            }}
          >
            Gửi ticket
          </Button>
        </>
      }
    >
      <SessionLine overview={overview} />
      {loadError ? (
        <Alert tone="danger">{errorOf(loadError).message}</Alert>
      ) : !data || !mine.data ? (
        <Spinner />
      ) : (
        <>
          {classId === undefined && (
            <Alert tone="danger">Thầy cô chỉ tạo ticket cho lớp mình được phân công.</Alert>
          )}
          <div className="flex flex-col gap-1">
            <span className="text-caption font-semibold text-fg-label after:text-on-danger-subtle after:content-['_*']">
              Loại sửa
            </span>
            <div
              role="radiogroup"
              aria-label="Loại sửa"
              className="flex divide-x divide-border-strong self-start overflow-hidden rounded-control border border-border-strong max-sm:self-stretch"
            >
              {data.categories.map((c) => {
                const on = c.code === category?.code;
                return (
                  <button
                    key={c.code}
                    type="button"
                    role="radio"
                    aria-checked={on}
                    onClick={() => setDraft((d) => ({ ...d, categoryCode: c.code }))}
                    className={cn(
                      'focus-ring tap h-control px-3 text-body max-sm:min-h-target max-sm:flex-1',
                      on
                        ? 'bg-selected font-semibold text-on-selected'
                        : 'bg-surface hover:bg-hover',
                    )}
                  >
                    {c.name}
                  </button>
                );
              })}
            </div>
          </div>
          <Field label="Chọn em" required>
            {(field) => (
              <Select
                id={field.id}
                label="Chọn em"
                className="w-full max-sm:min-h-target"
                placeholder="Chọn em"
                value={draft.studentId}
                onChange={(studentId) => setDraft((d) => ({ ...d, studentId }))}
                options={data.students.map((s) => ({
                  value: s.id,
                  label: s.name,
                  hint:
                    category && s.open_targets.includes(category.edit_target)
                      ? 'Đang có yêu cầu cùng loại chờ xử lý'
                      : undefined,
                }))}
              />
            )}
          </Field>
          {pending && (
            <Alert tone="warning">
              Em này đã có yêu cầu sửa cùng loại đang chờ xử lý ở buổi này.
            </Alert>
          )}
          <Field label="Lý do" required>
            {(field) => (
              <Select
                id={field.id}
                label="Lý do"
                className="w-full max-sm:min-h-target"
                placeholder="Chọn lý do"
                value={draft.reasonCode}
                onChange={(reasonCode) => setDraft((d) => ({ ...d, reasonCode }))}
                options={data.reasons.map((r) => ({ value: r.code, label: r.name }))}
              />
            )}
          </Field>
          <TextAreaField
            label="Nội dung cần sửa"
            required
            rows={3}
            placeholder="Ví dụ: Tiêu chí Tập trung chấm mức 4, xin sửa thành mức 3."
            help="Mô tả đủ để quản lý cơ sở duyệt mà không phải hỏi lại."
            value={draft.description}
            onChange={(e) => setDraft((d) => ({ ...d, description: e.target.value }))}
          />
          <Alert tone="info">
            Buổi đã Hoàn thành nên thầy cô không sửa trực tiếp. Ticket gửi quản lý cơ sở duyệt, thầy
            cô theo dõi ở mục Hỗ trợ.
          </Alert>
          {send.error && <Alert tone="danger">{errorOf(send.error).message}</Alert>}
        </>
      )}
    </Dialog>
  );
}

export function OpsReportDialog({
  overview,
  onClose,
}: {
  overview: SessionOverview;
  onClose: () => void;
}) {
  const supabase = useDb();
  const toast = useToast();
  const client = useQueryClient();
  const [note, setNote] = useState('');
  const send = useMutation({
    mutationFn: () =>
      rpc<{ id: string; code: string; existing: boolean }>(supabase, 'teacher_report_session_ops', {
        p_session_id: overview.session_id,
        p_note: note.trim() || null,
      }),
    onSuccess: (ticket) => {
      void client.invalidateQueries({ queryKey: ['gv-tickets'] });
      toast(
        ticket.existing
          ? { tone: 'warning', title: `Buổi này đã có báo đang mở: ${ticket.code}` }
          : { tone: 'success', title: `Đã báo vận hành: ${ticket.code}` },
      );
      onClose();
    },
  });

  return (
    <Dialog
      open
      onOpenChange={(open) => !open && onClose()}
      title="Báo vận hành"
      footer={
        <>
          <Button className={FOOTER_BUTTON} onClick={onClose}>
            Đóng
          </Button>
          <Button
            variant="primary"
            icon="headset"
            className={FOOTER_BUTTON}
            loading={send.isPending}
            onClick={() => send.mutate()}
          >
            Báo vận hành
          </Button>
        </>
      }
    >
      <SessionLine overview={overview} />
      <Alert tone="warning">
        <b>Đã tới giờ học nhưng danh sách học sinh chưa chốt.</b> Thầy cô chưa điểm danh được. Hạn
        điểm danh sẽ tính từ lúc danh sách được chốt.
      </Alert>
      <TextField label="Nội dung báo" help="Điền sẵn." value={OPS_REPORT_TEXT} readOnly />
      <TextAreaField
        label="Ghi chú thêm"
        rows={3}
        placeholder="Không bắt buộc. Ví dụ: Lớp đã vào phòng, có 8 em."
        value={note}
        onChange={(e) => setNote(e.target.value)}
      />
      {send.error && <Alert tone="danger">{errorOf(send.error).message}</Alert>}
    </Dialog>
  );
}
