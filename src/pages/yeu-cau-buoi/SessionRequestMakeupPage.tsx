// BUOI-07 Tạo yêu cầu học bù (khuôn K07 giản lược). Luật R-BUOI-03 thắng canvas BUOI07: duyệt thì SINH BUỔI MỚI loại Học bù, không chọn buổi có sẵn của lớp khác.
// Tạo từ lớp (?lop=): chọn các em học bù, ngày, giờ, giáo viên (tuỳ chọn; bỏ trống thì lấy giáo viên khung giờ của lớp), phòng, LÝ DO bắt buộc.
// Không trừ giờ, không gắn buổi gốc. Lưu nháp hoặc Gửi duyệt mới cấp mã YB (app.save_makeup_request); quản lý cơ sở duyệt (R-BUOI-10).
import { useCrumbTail } from '../../layout/CrumbTail';
import { useState } from 'react';
import { useNavigate, useSearchParams, useLocation } from 'react-router';
import { errorOf } from '../../lib/db';
import { formatDate, formatNumber } from '../../lib/format';
import { Button } from '../../ui/Button';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { TextAreaField, TextField } from '../../ui/Field';
import { useToast } from '../../ui/toastContext';
import { useClassFormOptions, useClassRecord } from '../lop/useClassData';
import { clearFieldErrors, lastAbsenceMap, validateMakeup, type MakeupError } from './requestLogic';
import { useClassLastAbsences, useSaveMakeup } from './useRequestData';
import { ExamBlock } from './ExamBlock';
import { RequestDateField, RequestSelect } from './RequestFields';
import { RequestStage } from './RequestStage';
import { RequestPlannerPanel, TeacherClashNotice } from './RequestPlanner';
import { usePlanner } from './usePlanner';
import { RequestClassPicker } from './RequestClassPicker';
import { EMPTY_EXAM, validateExam, type ExamError, type ExamInput } from './examFields';
import { useNavigateFrom } from '../../layout/crumbTrail';
import { FromLink } from '../../layout/FromLink';

export function SessionRequestMakeupPage() {
  useCrumbTail('Tạo yêu cầu học bù');
  const [params] = useSearchParams();
  const classId = params.get('lop') ?? undefined;
  const record = useClassRecord(classId);
  const back = (
    <FromLink className="text-link underline" to={classId ? `/crm/lop/${classId}` : '/crm/lop'}>
      Về lớp
    </FromLink>
  );
  if (classId === undefined)
    return (
      // Mở từ nút «Tạo yêu cầu» (Soi UX 2) thì chưa có lớp: chọn lớp trước, rồi biểu mẫu của lớp đó mở như từ hồ sơ lớp.
      <RequestClassPicker
        title="Tạo yêu cầu học bù"
        hint="Chọn lớp đã duyệt cần học bù. Chọn xong, biểu mẫu của lớp đó mở ra."
      />
    );
  if (record.isPending) return <Spinner />;
  if (record.isError)
    return (
      <StateView kind="error" title="Không tải được lớp" actions={back}>
        {errorOf(record.error).message}
      </StateView>
    );
  if (record.data.status_code !== 'DA_DUYET')
    return (
      <StateView kind="forbidden" title="Lớp chưa ở tình trạng đã duyệt" actions={back}>
        Chỉ lớp đã duyệt mới có yêu cầu học bù.
      </StateView>
    );
  return (
    <Form
      classId={record.data.id}
      branchId={record.data.branch_id}
      title={`${record.data.subject_name ?? record.data.subject_code} · ${record.data.code}`}
      students={record.data.students}
    />
  );
}

function Form({
  classId,
  branchId,
  title,
  students,
}: {
  classId: string;
  branchId: string;
  title: string;
  students: { student_id: string; full_name: string; hours_left: number }[];
}) {
  const navigate = useNavigate();
  const location = useLocation();
  const openFrom = useNavigateFrom();
  const toast = useToast();
  const save = useSaveMakeup();
  const options = useClassFormOptions(branchId);
  // Soi UX dòng 121 (mig 1065): cạnh tên em hiện buổi vắng gần nhất ở lớp này.
  const absences = lastAbsenceMap(useClassLastAbsences(classId).data);
  const [picked, setPicked] = useState<string[]>([]);
  const [date, setDate] = useState('');
  const [start, setStart] = useState('');
  const [end, setEnd] = useState('');
  const [teacherId, setTeacherId] = useState('');
  const [roomId, setRoomId] = useState('');
  const [reason, setReason] = useState('');
  const [errors, setErrors] = useState<MakeupError>({});
  // Dòng 169: điền ô nào (gõ, chọn từ lịch, gợi ý) thì bỏ lỗi cũ của ô đó.
  const filled = (...keys: (keyof MakeupError)[]) => setErrors((e) => clearFieldErrors(e, keys));
  const [error, setError] = useState<string | null>(null);
  const [examOn, setExamOn] = useState(false);
  const [exam, setExam] = useState<ExamInput>(EMPTY_EXAM);
  const [examErrors, setExamErrors] = useState<ExamError>({});
  const toggle = (id: string) =>
    setPicked((cur) => (cur.includes(id) ? cur.filter((x) => x !== id) : [...cur, id]));

  // Soi UX 2 (SOI2_YC02_*): lịch lớp, gợi ý khung trống, trùng giờ giáo viên (mig 1056), một lần gọi.
  const planner = usePlanner({ classId, teacherId, date, start, end });
  async function submit(send: boolean) {
    const found = validateMakeup({ studentIds: picked, date, start, end, reason });
    setErrors(found);
    setError(null);
    const examFound = examOn ? validateExam(exam) : {};
    setExamErrors(examFound);
    if (Object.keys(found).length > 0 || Object.keys(examFound).length > 0) return;
    try {
      const saved = await save.mutateAsync({
        exam: examOn ? exam : null,
        classId,
        studentIds: picked,
        date,
        start,
        end,
        teacherId: teacherId === '' ? null : teacherId,
        roomId: roomId === '' ? null : roomId,
        reason: reason.trim(),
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
        <h1 className="text-h2">Tạo yêu cầu học bù</h1>
        <p className="text-body">
          Lớp <b>{title}</b>
        </p>
        {error !== null && (
          <Alert tone="danger" title="Chưa lưu được.">
            {error}
          </Alert>
        )}
        <h2 className="text-body font-semibold">Thông tin yêu cầu</h2>
        <fieldset className="flex flex-col gap-1" aria-label="Học sinh học bù">
          <legend className="text-body font-semibold">Học sinh học bù *</legend>
          {students.length === 0 ? (
            <p className="text-body text-fg-muted">Lớp chưa có học sinh.</p>
          ) : (
            students.map((s) => (
              <label key={s.student_id} className="flex min-h-11 items-center gap-2">
                <input
                  type="checkbox"
                  checked={picked.includes(s.student_id)}
                  onChange={() => toggle(s.student_id)}
                />
                <span>
                  {s.full_name}{' '}
                  <span className="text-caption text-fg-muted">
                    · còn {formatNumber(s.hours_left)} giờ
                    {absences.get(s.student_id) &&
                      ` · vắng gần nhất ${formatDate(absences.get(s.student_id))}`}
                  </span>
                </span>
              </label>
            ))
          )}
          {errors.students && <p className="text-caption text-danger-text">{errors.students}</p>}
        </fieldset>
        {/* Khung SOI2_YC02_form: hai cột (Ngày | Giáo viên, Giờ bắt đầu | Giờ kết thúc, Phòng). */}
        <div className="grid gap-3 sm:grid-cols-2">
          <RequestDateField
            label="Ngày"
            value={date}
            error={errors.date}
            onChange={(d) => {
              setDate(d);
              filled('date');
            }}
          />
          <RequestSelect
            label="Giáo viên (không bắt buộc)"
            value={teacherId}
            onChange={setTeacherId}
            options={(options.data?.teachers ?? []).map((u) => ({
              value: u.id,
              label: u.staff_code ? `${u.name} (${u.staff_code})` : u.name,
            }))}
            placeholder="Theo khung giờ của lớp"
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
          <RequestSelect
            label="Phòng"
            value={roomId}
            onChange={setRoomId}
            options={(options.data?.rooms ?? []).map((r) => ({ value: r.id, label: r.name }))}
            placeholder="Chưa chọn phòng"
          />
        </div>
        <TeacherClashNotice planner={planner} />
        <TextAreaField
          label="Lý do học bù"
          required
          value={reason}
          error={errors.reason}
          onChange={(e) => setReason(e.target.value)}
        />
        <ExamBlock
          kind="HOC_BU"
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
          <Button variant="text" onClick={() => openFrom(`/crm/lop/${classId}`)}>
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
