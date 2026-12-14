// GV2-05 Chi tiết lớp, tab BTVN (ảnh điện thoại GV2-05_dt_tab_btvn): thẻ số cả lớp và mỗi em một dòng (làm BTVN, điểm BTVN, cảnh báo bỏ bài).
// Cùng một lần gọi app.teacher_class_student_stats với tab Học sinh (R-GV-08, R-GV-12): máy chủ tính cả dòng cả lớp, giao diện không cộng lại.
// Chưa có thẻ «Treo N em» của ảnh: máy chủ chưa trả số em đang treo BTVN.
import { Button } from '../../ui/Button';
import { Table, Tag, type Column } from '../../ui/Data';
import { Alert, StateView } from '../../ui/Feedback';
import { GvAvatar } from '../../ui/GvAvatar';
import { GvStatCard } from '../../ui/GvStatCard';
import { ClassScoreChart } from './ClassScoreChart';
import { errorOf } from '../../lib/db';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { ClassStudentCards } from './ClassStudentCards';
import {
  percentText,
  pointText,
  studentRows,
  viDecimals,
  type StudentRow,
} from './classStudentsLogic';
import { ClassAttention } from './ClassAttention';
import { useClassStudentStats } from './useClassStudentStats';

/** Mã cảnh báo của app.student_attention thuộc về BTVN. */
const HOMEWORK_ATTENTION = 'BO_BTVN';

const columns: Column<StudentRow>[] = [
  {
    key: 'name',
    header: 'Học sinh',
    primary: true,
    cell: (s) => (
      <span className="flex items-center gap-2 font-semibold">
        <GvAvatar name={s.full_name} size="sm" />
        <span>
          {s.no}. {s.full_name}
        </span>
      </span>
    ),
  },
  {
    key: 'homework',
    header: 'Làm BTVN',
    numeric: true,
    cell: (s) => percentText(s.homework.rate),
  },
  {
    key: 'homework-score',
    header: 'Điểm BTVN TB',
    numeric: true,
    cell: (s) => pointText(s.homework.avg_score),
  },
  {
    key: 'attention',
    header: 'Cần chú ý',
    cell: (s) => {
      const found = s.attention.filter((a) => a.code === HOMEWORK_ATTENTION);
      return found.length === 0
        ? '—'
        : found.map((a) => (
            <Tag key={a.code} tone="warning" icon="warning">
              {viDecimals(a.text)}
            </Tag>
          ));
    },
  },
];

export function ClassHomeworkTab({
  classId,
  students,
}: {
  classId: string;
  students: { student_id: string; full_name: string }[];
}) {
  const query = useClassStudentStats(classId);
  const narrow = useMedia(NARROW_TABLE);
  if (query.isError)
    return (
      <div className="flex flex-col gap-3">
        <Alert tone="danger">{errorOf(query.error).message}</Alert>
        <div>
          <Button onClick={() => void query.refetch()}>Thử lại</Button>
        </div>
      </div>
    );
  const whole = query.data?.class?.homework;
  const rows = studentRows(query.data?.rows ?? [], students);
  const cards = narrow && (query.isPending || rows.length > 0);
  return (
    <div className="flex flex-col gap-4">
      {whole && (
        <div className="grid items-stretch gap-4 lg:grid-cols-[minmax(0,1fr)_minmax(0,2fr)]">
          <GvStatCard
            icon="homework"
            tone="success"
            label="Làm BTVN"
            value={percentText(whole.rate)}
            note="cả lớp"
          />
          <ClassScoreChart classId={classId} />
        </div>
      )}
      <section aria-labelledby="gv11-btvn-hs" className="flex flex-col gap-2">
        <h2 id="gv11-btvn-hs" className="text-h4">
          Học sinh
        </h2>
        {cards ? (
          <ClassStudentCards
            label="BTVN theo học sinh"
            rows={rows}
            loading={query.isPending}
            fields={(r) => [
              ['Làm BTVN', percentText(r.homework.rate)],
              ['Điểm BTVN TB', pointText(r.homework.avg_score)],
            ]}
            extra={(r) =>
              r.attention
                .filter((a) => a.code === HOMEWORK_ATTENTION)
                .map((a) => (
                  <div key={a.code}>
                    <Tag tone="warning" icon="warning">
                      {viDecimals(a.text)}
                    </Tag>
                  </div>
                ))
            }
          />
        ) : (
          <Table<StudentRow>
            caption="BTVN theo học sinh"
            columns={columns}
            rows={rows}
            rowKey={(s) => s.student_id}
            rowLabel={(s) => s.full_name}
            loading={query.isPending}
            empty={
              <StateView kind="empty" title="Lớp chưa có học sinh" headingLevel={2}>
                Khi có học sinh xếp lớp, danh sách sẽ hiện ở đây.
              </StateView>
            }
          />
        )}
        <p className="text-caption text-fg-muted">
          Số tính trên toàn khoá. Tỉ lệ làm BTVN không tính bài Nộp sau chưa cập nhật.
        </p>
      </section>
      <ClassAttention classId={classId} rows={rows} kind="homework" />
    </div>
  );
}
