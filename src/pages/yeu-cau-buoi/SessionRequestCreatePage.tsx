// BUOI-08 Tạo yêu cầu buổi củng cố (khuôn K07 giản lược; canvas BUOI08_tao, R-BUOI-04, R-BUOI-10, R-CRM-19): bấm Tạo chỉ mở form trắng; Lưu nháp hoặc Gửi duyệt mới tạo
// bản ghi và cấp mã YB (app.save_session_request, app.submit_session_request). Cả lớp tham gia (buổi củng cố trừ giờ như buổi thường). Duyệt thì chèn buổi và dời nhãn bài
// các buổi sau (máy chủ). Chưa làm: ô chọn "Học sinh" riêng từng em của khung (lệch khung, cần đổi DB); không bắt ghi nhận phụ huynh đồng ý (R-BUOI-10).
// Điện thoại giữ bản chỉ đọc cho nút duyệt (R-HT-05) nhưng form tạo dùng được.
import { useCrumbTail } from '../../layout/CrumbTail';
import { useState } from 'react';
import { useNavigate, useLocation, useSearchParams } from 'react-router';
import { errorOf } from '../../lib/db';
import { Button } from '../../ui/Button';
import { Alert } from '../../ui/Feedback';
import { TextAreaField, TextField } from '../../ui/Field';
import { useToast } from '../../ui/toastContext';
import { useClassFormOptions } from '../lop/useClassData';
import type { ClassRow } from '../lop/classTypes';
import { ClassCombobox, RequestDateField, RequestSelect } from './RequestFields';
import { useApprovedClasses } from './useApprovedClasses';
import { clearFieldErrors, validateDraft, type DraftError } from './requestLogic';
import { useSaveRequest } from './useRequestData';
import { ExamBlock } from './ExamBlock';
import { RequestStage } from './RequestStage';
import { RequestPlannerPanel, TeacherClashNotice } from './RequestPlanner';
import { usePlanner } from './usePlanner';
import { ShiftPreview } from './ShiftPreview';
import { EMPTY_EXAM, validateExam, type ExamError, type ExamInput } from './examFields';
import { useNavigateFrom } from '../../layout/crumbTrail';

export function SessionRequestCreatePage() {
  useCrumbTail('Tạo yêu cầu buổi củng cố');
  const navigate = useNavigate();
  const location = useLocation();
  const openFrom = useNavigateFrom();
  const toast = useToast();
  const save = useSaveRequest();
  // Mở từ bản ghi lớp (?lop=, ?ma=): chọn sẵn lớp đó và tìm theo mã để lớp nằm trong danh sách chọn.
  const [params] = useSearchParams();
  const [classId, setClassId] = useState(params.get('lop') ?? '');
  const [picked, setPicked] = useState<ClassRow | undefined>(undefined);
  const [date, setDate] = useState('');
  const [start, setStart] = useState('');
  const [end, setEnd] = useState('');
  const [roomId, setRoomId] = useState('');
  const [note, setNote] = useState('');
  const [errors, setErrors] = useState<DraftError>({});
  // Dòng 169: điền ô nào (gõ, chọn từ lịch, gợi ý) thì bỏ lỗi cũ của ô đó.
  const filled = (...keys: (keyof DraftError)[]) => setErrors((e) => clearFieldErrors(e, keys));
  const [error, setError] = useState<string | null>(null);
  const [examOn, setExamOn] = useState(false);
  const [exam, setExam] = useState<ExamInput>(EMPTY_EXAM);
  const [examErrors, setExamErrors] = useState<ExamError>({});
  // Mở từ bản ghi lớp (?lop=): ô chọn lớp tìm sẵn theo mã (?ma=); lớp chọn sẵn lấy từ cùng lượt tìm đó (cùng khoá, không gọi thêm).
  const initialSearch = params.get('ma') ?? '';
  const preset = useApprovedClasses(initialSearch);
  const chosen = picked?.id === classId ? picked : preset.data?.rows.find((c) => c.id === classId);
  const options = useClassFormOptions(chosen?.branch_id ?? '');

  // Soi UX 2 (SOI2_YC02_*): lịch lớp, gợi ý khung trống, trùng giờ giáo viên (mig 1056), một lần gọi.
  const planner = usePlanner({ classId, teacherId: '', date, start, end });
  async function submit(send: boolean) {
    const found = validateDraft({ classId, date, start, end });
    setErrors(found);
    setError(null);
    const examFound = examOn ? validateExam(exam) : {};
    setExamErrors(examFound);
    if (Object.keys(found).length > 0 || Object.keys(examFound).length > 0) return;
    try {
      const saved = await save.mutateAsync({
        exam: examOn ? exam : null,
        id: null,
        classId,
        date,
        start,
        end,
        roomId: roomId === '' ? null : roomId,
        note: note.trim() === '' ? null : note.trim(),
        submit: send,
      });
      toast({
        tone: 'success',
        title: send ? `Đã gửi duyệt ${saved.code}` : `Đã lưu nháp ${saved.code}`,
      });
      void navigate('/crm/yeu-cau-buoi', { replace: true, state: location.state as unknown });
    } catch (e) {
      setError(errorOf(e).message);
    }
  }

  return (
    <div className="grid max-w-6xl items-start gap-4 lg:grid-cols-[minmax(0,1fr)_20rem]">
      <div className="flex min-w-0 flex-col gap-4">
        <RequestStage />
        <h1 className="text-h2">Tạo yêu cầu buổi củng cố</h1>
        {error !== null && (
          <Alert tone="danger" title="Chưa lưu được.">
            {error}
          </Alert>
        )}
        <h2 className="text-body font-semibold">Buổi củng cố</h2>
        {/* Khung SOI2_YC02_form: hai cột (Lớp | Học sinh, Ngày | Phòng, Giờ bắt đầu | Giờ kết thúc). */}
        <div className="grid gap-3 sm:grid-cols-2">
          <ClassCombobox
            value={classId}
            initialSearch={initialSearch}
            error={errors.class}
            onChange={(id, row) => {
              setClassId(id);
              filled('class');
              setPicked(row);
              setRoomId('');
            }}
          />
          <p className="text-body sm:self-end sm:pb-2">
            Học sinh: <b>cả lớp</b>
            {chosen ? ` (${chosen.enrolled} học sinh đang học)` : ''}
          </p>
          <RequestDateField
            label="Ngày buổi củng cố"
            value={date}
            error={errors.date}
            onChange={(d) => {
              setDate(d);
              filled('date');
            }}
          />
          <RequestSelect
            label="Phòng"
            value={roomId}
            onChange={setRoomId}
            options={(options.data?.rooms ?? []).map((r) => ({ value: r.id, label: r.name }))}
            placeholder="Chưa chọn phòng"
            disabled={chosen === undefined}
          />
          <TextField
            label="Giờ bắt đầu"
            type="time"
            required
            value={start}
            error={errors.start}
            onChange={(e) => {
              setStart(e.target.value);
              filled('start', 'end');
            }}
          />
          <TextField
            label="Giờ kết thúc"
            type="time"
            required
            value={end}
            error={errors.end}
            onChange={(e) => {
              setEnd(e.target.value);
              filled('end');
            }}
          />
        </div>
        <TeacherClashNotice planner={planner} />
        <TextAreaField
          label="Ghi chú (không bắt buộc)"
          value={note}
          onChange={(e) => setNote(e.target.value)}
        />
        {chosen && <ShiftPreview classId={chosen.id} date={date} start={start} />}
        <ExamBlock
          kind="CUNG_CO"
          enabled={examOn}
          onEnabled={setExamOn}
          value={exam}
          onChange={setExam}
          errors={examErrors}
        />
        <div className="flex flex-wrap gap-2">
          <Button variant="primary" loading={save.isPending} onClick={() => void submit(true)}>
            Gửi duyệt
          </Button>
          <Button disabled={save.isPending} onClick={() => void submit(false)}>
            Lưu nháp
          </Button>
          {/* Soi UX dòng 101: rời biểu mẫu là «Quay lại» kiểu phụ, không phải «Huỷ» (dễ hiểu nhầm là huỷ yêu cầu). */}
          <Button variant="text" onClick={() => openFrom('/crm/yeu-cau-buoi')}>
            Quay lại
          </Button>
        </div>
      </div>
      {classId !== '' && (
        <RequestPlannerPanel
          planner={planner}
          date={date}
          onPickDate={(d) => {
            setDate(d);
            filled('date');
          }}
          onPick={(g) => {
            setDate(g.date);
            filled('date', 'start', 'end');
            setStart(g.start_time);
            setEnd(g.end_time);
            setRoomId(g.room_id);
          }}
        />
      )}
    </div>
  );
}
