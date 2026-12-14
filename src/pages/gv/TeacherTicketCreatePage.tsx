// GV2-06 Tạo yêu cầu (cổng giáo viên, khung GV2-06_tao_yeu_cau; thay GV-14): Thông tin yêu cầu: Nhóm, Nhóm con, Tính chất và Mức độ (chỉ đọc,
// gắn sẵn theo nhóm con), Tiêu đề, Mô tả, Lớp, Buổi, Học sinh (bắt buộc theo nhóm con); khối «Sau khi gửi» xem trước người nhận và hạn
// (app.teacher_ticket_preview, migration 755). Điền sẵn lớp, buổi, học sinh từ tham số đường dẫn (?class_id=&session_id=&student_id=).
// Ô ảnh đính kèm chờ R2 (giai đoạn 4): không hiện. Không tự lưu: bấm «Gửi yêu cầu» (app.teacher_create_ticket); chỉ lớp mình (R-CS-10).
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { Field, TextAreaField, TextField } from '../../ui/Field';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { useToast } from '../../ui/toastContext';
import { StickyActionBar } from '../../ui/StickyActionBar';
import { Tag } from '../../ui/Data';
import { formatDateTime } from '../../lib/format';
import { useTicketPriorityNames } from './useTicketPriorities';
import type { MySessionsResult } from './todayLogic';
import {
  groupsOf,
  studentRequiredHint,
  prefillTitle,
  natureText,
  validateTicket,
  type FormError,
  type TicketOptions,
} from './ticketLogic';

export function TeacherTicketCreatePage() {
  const supabase = useDb();
  const navigate = useNavigate();
  const toast = useToast();
  const queryClient = useQueryClient();
  const options = useQuery({
    queryKey: ['gv-ticket-options'],
    retry: false,
    queryFn: () => rpc<TicketOptions>(supabase, 'teacher_ticket_options'),
  });
  const [groupCode, setGroupCode] = useState('');
  const [categoryCode, setCategoryCode] = useState('');
  const [params] = useSearchParams();
  const [classId, setClassId] = useState(params.get('class_id') ?? '');
  const [sessionId, setSessionId] = useState(params.get('session_id') ?? '');
  const [studentId, setStudentId] = useState(params.get('student_id') ?? '');
  const prefilled = params.has('class_id');
  // «Nhờ CSKH liên hệ» (GV2-06_tao_yeu_cau): điền sẵn nhóm con khi danh mục tải xong; không có trong danh mục của giáo viên thì để trống.
  const [prefillApplied, setPrefillApplied] = useState(false);
  const priorityName = useTicketPriorityNames();
  const [title, setTitle] = useState('');
  const [description, setDescription] = useState('');
  const [errors, setErrors] = useState<FormError>({});
  const [error, setError] = useState<string | null>(null);
  const create = useMutation({
    mutationFn: (data: Record<string, string>) =>
      rpc<{ id: string; code: string }>(supabase, 'teacher_create_ticket', { p_data: data }),
    onSuccess: () => void queryClient.invalidateQueries({ queryKey: ['gv-tickets'] }),
  });
  const preview = useQuery({
    queryKey: ['gv-ticket-preview', categoryCode],
    enabled: categoryCode !== '',
    retry: false,
    queryFn: () =>
      rpc<TicketPreview>(supabase, 'teacher_ticket_preview', { p_category_code: categoryCode }),
  });
  // Ô Buổi: buổi của tôi ở lớp đã chọn, trong khoảng gần đây (máy chủ lọc theo phân công, R-GV-08).
  const sessions = useQuery({
    queryKey: ['gv-ticket-sessions', classId],
    enabled: classId !== '',
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        p_mode: 'NGAY',
        p_from: shiftDays(-SESSION_PAST_DAYS),
        p_to: shiftDays(SESSION_NEXT_DAYS),
        p_limit: SESSION_LIMIT,
        p_class_id: classId,
      }),
  });
  const back = (
    <ButtonLink to="/gv/ho-tro" variant="ghost">
      ‹ Quay lại
    </ButtonLink>
  );
  if (options.isPending) return <Spinner />;
  if (options.isError)
    return errorOf(options.error).code === 'HMT_TINH_NANG_TAT' ? (
      <StateView kind="forbidden" title="Phân hệ chưa bật" actions={back}>
        {errorOf(options.error).message}
      </StateView>
    ) : (
      <StateView
        kind="error"
        title="Không tải được form"
        actions={
          <>
            <Button onClick={() => void options.refetch()}>Thử lại</Button>
            {back}
          </>
        }
      >
        {errorOf(options.error).message}
      </StateView>
    );
  const { classes } = options.data;
  const categories = options.data.categories;
  const groups = groupsOf(categories);
  const prefillCategory = params.get('nhom_con');
  if (prefillCategory && !prefillApplied) {
    setPrefillApplied(true);
    const found = categories.find((c) => c.code === prefillCategory);
    if (found) {
      setGroupCode(found.group_code);
      setCategoryCode(found.code);
    }
  }
  const subgroups = categories.filter((c) => c.group_code === groupCode);
  const category = categories.find((c) => c.code === categoryCode);
  const students = classes.find((k) => k.id === classId)?.students ?? [];

  async function submit() {
    const found = validateTicket({
      groupCode,
      category,
      classId,
      studentId,
      sessionId,
      title,
      description,
    });
    setErrors(found);
    setError(null);
    if (Object.keys(found).length > 0 || category === undefined) return;
    try {
      const saved = await create.mutateAsync({
        category_code: category.code,
        class_id: classId,
        session_id: sessionId,
        student_id: studentId,
        title: title.trim(),
        description: description.trim(),
      });
      toast({ tone: 'success', title: `Đã gửi yêu cầu ${saved.code}` });
      void navigate(`/gv/ho-tro/${saved.id}`, { replace: true });
    } catch (e) {
      setError(errorOf(e).message);
    }
  }

  return (
    <div className="flex max-w-6xl flex-col gap-4 p-3">
      <div>{back}</div>
      <h1 className="text-h2">Tạo yêu cầu hỗ trợ</h1>
      {/* GV2-06_tao_yeu_cau: laptop hai cột (biểu mẫu 2/3, «Sau khi gửi» 1/3); điện thoại xếp một cột cùng nội dung. */}
      <div className="grid gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)] lg:items-start">
        <div className="flex flex-col gap-4">
          <h2 className="text-h4">Thông tin yêu cầu</h2>
          {prefilled && (
            <Alert tone="info" title={prefillTitle(params.get('tu'))}>
              Lớp và học sinh lấy từ màn thầy cô vừa mở, vẫn đổi được. Tạo từ Lớp, Buổi dạy hoặc
              Trang chủ cũng điền sẵn theo chỗ đó.
            </Alert>
          )}
          {error !== null && (
            <Alert tone="danger" title="Chưa tạo được.">
              {error}
            </Alert>
          )}
          <div className="grid gap-4 sm:grid-cols-2">
            <Field label="Nhóm" required error={errors.group}>
              {(field) => (
                <OptionalSelect
                  id={field.id}
                  label="Nhóm"
                  value={groupCode}
                  onChange={(v) => {
                    setGroupCode(v);
                    setCategoryCode('');
                  }}
                  options={groups.map((g) => ({ value: g.code, label: g.name }))}
                  placeholder="Chọn nhóm"
                  invalid={errors.group !== undefined}
                />
              )}
            </Field>
            <Field label="Nhóm con" required error={errors.category}>
              {(field) => (
                <OptionalSelect
                  id={field.id}
                  label="Nhóm con"
                  value={categoryCode}
                  onChange={setCategoryCode}
                  options={subgroups.map((c) => ({ value: c.code, label: c.name }))}
                  placeholder={groupCode === '' ? 'Chọn nhóm trước' : 'Chọn nhóm con'}
                  invalid={errors.category !== undefined}
                />
              )}
            </Field>
          </div>
          <div className="grid gap-4 sm:grid-cols-2">
            <div>
              <p className="text-body font-semibold">Tính chất</p>
              {/* Khung GV2-06_tao_yeu_cau (laptop và 390): Tính chất, Mức độ là nhãn như thẻ ở danh sách Hỗ trợ. */}
              <p className="text-body" data-testid="tinh-chat">
                {category?.nature_code ? (
                  <Tag tone="neutral">{natureText(category.nature_code)}</Tag>
                ) : (
                  natureText(category?.nature_code)
                )}
              </p>
              <p className="text-caption text-fg-muted">
                Tự gắn theo nhóm con, giáo viên không chọn.
              </p>
            </div>
            <div>
              <p className="text-body font-semibold">Mức độ</p>
              <p className="text-body" data-testid="muc-do">
                {category?.default_priority ? (
                  <Tag tone={category.default_priority === 'KHAN' ? 'danger' : 'neutral'}>
                    {priorityName(category.default_priority)}
                  </Tag>
                ) : (
                  '—'
                )}
              </p>
              <p className="text-caption text-fg-muted">
                Gắn sẵn theo nhóm con, người xử lý có thể nâng mức.
              </p>
            </div>
          </div>
          <TextField
            label="Tiêu đề"
            placeholder="Tóm tắt vấn đề trong một câu"
            required
            value={title}
            error={errors.title}
            onChange={(e) => setTitle(e.target.value)}
          />
          <TextAreaField
            label="Mô tả"
            placeholder="Ví dụ: Bấm «Hoàn tất buổi» báo lỗi…"
            required
            value={description}
            error={errors.description}
            help="Mô tả đủ để người xử lý không phải hỏi lại. Không ghi số điện thoại phụ huynh."
            onChange={(e) => setDescription(e.target.value)}
          />
          <div className="grid gap-4 sm:grid-cols-3">
            <Field label="Lớp" required error={errors.class}>
              {(field) => (
                <OptionalSelect
                  id={field.id}
                  label="Lớp"
                  value={classId}
                  onChange={(v) => {
                    setClassId(v);
                    setSessionId('');
                    setStudentId('');
                  }}
                  options={classes.map((k) => ({
                    value: k.id,
                    label: k.subject_name ? `${k.subject_name} · ${k.code}` : k.code,
                  }))}
                  placeholder="Chọn lớp"
                  invalid={errors.class !== undefined}
                />
              )}
            </Field>
            <Field label="Buổi (không bắt buộc)" error={errors.session}>
              {(field) => (
                <OptionalSelect
                  id={field.id}
                  label="Buổi"
                  value={sessionId}
                  onChange={setSessionId}
                  options={(sessions.data?.rows ?? []).map((s) => ({
                    value: s.session_id,
                    label: `${s.session_no ? `Buổi ${s.session_no} · ` : ''}${s.session_date.slice(8, 10)}/${s.session_date.slice(5, 7)}/${s.session_date.slice(0, 4)}`, // allow-number: cắt chuỗi yyyy-mm-dd
                  }))}
                  placeholder={classId === '' ? 'Chọn lớp trước' : 'Chọn buổi (không bắt buộc)'}
                  invalid={errors.session !== undefined}
                />
              )}
            </Field>
            <div className="flex flex-col gap-1">
              <Field
                label="Học sinh"
                required={category?.requires_student === true}
                error={errors.student}
              >
                {(field) => (
                  <OptionalSelect
                    id={field.id}
                    label="Học sinh"
                    value={studentId}
                    onChange={setStudentId}
                    options={students.map((s) => ({ value: s.id, label: s.name }))}
                    placeholder={classId === '' ? 'Chọn lớp trước' : 'Chọn học sinh'}
                    invalid={errors.student !== undefined}
                  />
                )}
              </Field>
              {studentRequiredHint(categories) && (
                <p className="text-caption text-fg-muted">{studentRequiredHint(categories)}</p>
              )}
            </div>
          </div>
          {sessions.isError && (
            <div className="flex flex-col items-start gap-2">
              <Alert tone="danger">
                Chưa tải được danh sách buổi: {errorOf(sessions.error).message}
              </Alert>
              <Button onClick={() => void sessions.refetch()}>Thử lại</Button>
            </div>
          )}
        </div>
        <section
          aria-labelledby="after-send"
          className="flex flex-col gap-2 rounded-lg border border-border bg-surface p-4"
        >
          <h2 id="after-send" className="text-h4">
            Sau khi gửi
          </h2>
          <dl className="grid grid-cols-1 gap-x-3 gap-y-1 sm:grid-cols-[8rem_1fr]">
            <dt className="text-fg-muted">Người nhận</dt>
            <dd>
              {preview.data?.team_name
                ? `${preview.data.team_name}${preview.data.branch_name ? ` ${preview.data.branch_name}` : ''}`
                : '—'}
            </dd>
            <dt className="text-fg-muted">Hạn xử lý</dt>
            <dd>
              {preview.data?.resolve_due_at
                ? `${formatDateTime(preview.data.resolve_due_at)} (ví dụ)`
                : '—'}
            </dd>
            <dt className="text-fg-muted">Thông báo</dt>
            <dd>Chuông khi có trả lời</dd>
          </dl>
          <p className="text-caption text-fg-muted">
            Thầy cô theo dõi ở mục Hỗ trợ. Khi được đánh dấu «Đã xử lý», thầy cô bấm «Xác nhận đã
            ổn» để người phụ trách đóng yêu cầu.
          </p>
        </section>
      </div>
      <StickyActionBar>
        {/* Khung 390: «Huỷ» nút viền, «Gửi yêu cầu» có biểu tượng gửi; hai nút chia đều chiều ngang trên điện thoại. */}
        <Button className="max-sm:flex-1" onClick={() => void navigate('/gv/ho-tro')}>
          Huỷ
        </Button>
        <Button
          variant="primary"
          icon="send"
          className="max-sm:flex-1"
          loading={create.isPending}
          onClick={() => void submit()}
        >
          Gửi yêu cầu
        </Button>
      </StickyActionBar>
    </div>
  );
}

type TicketPreview = {
  team_code: string | null;
  team_name: string | null;
  branch_name: string | null;
  priority_code: string | null;
  resolve_hours: number | null;
  resolve_due_at: string | null;
};

const SESSION_PAST_DAYS = 60; // allow-number: ô Buổi liệt kê buổi trong khoảng gần đây (ngày trước hôm nay)
const SESSION_NEXT_DAYS = 14; // allow-number: và buổi sắp tới (ngày sau hôm nay)
const SESSION_LIMIT = 100; // allow-number: trần phân trang của máy chủ (app.teacher_my_sessions)

/** Ngày yyyy-mm-dd theo giờ Việt Nam, lệch n ngày so với hôm nay. */
function shiftDays(n: number): string {
  const d = new Date(Date.now() + n * 86_400_000); // allow-number: mili giây một ngày
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' }).format(d);
}
