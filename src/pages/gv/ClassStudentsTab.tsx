// GV2-05 Chi tiết lớp, tab Học sinh: mỗi em một dòng (chuyên cần, làm BTVN, điểm BTVN, điểm nhận xét, xu hướng, cần chú ý) và liên kết «Hồ sơ».
// Máy chủ quyết quyền xem và tính mọi số (app.teacher_class_student_stats, R-GV-08, R-GV-12, R-GV-26). Không có học phí, công nợ, liên hệ phụ huynh (R-GV-13).
import { Link } from 'react-router';
import { errorOf } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Table, Tag, type Column } from '../../ui/Data';
import { Alert, StateView } from '../../ui/Feedback';
import { GvAvatar } from '../../ui/GvAvatar';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { ClassStudentCards } from './ClassStudentCards';
import {
  percentText,
  pointText,
  studentRows,
  viDecimals,
  trendTag,
  type StudentRow,
} from './classStudentsLogic';
import { useClassStudentStats } from './useClassStudentStats';

function columns(classId: string): Column<StudentRow>[] {
  return [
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
      key: 'attendance',
      header: 'Chuyên cần',
      numeric: true,
      cell: (s) => percentText(s.attendance.rate),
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
      key: 'review',
      header: 'Điểm TB nhận xét',
      numeric: true,
      cell: (s) => pointText(s.review_avg),
    },
    {
      key: 'trend',
      header: 'Xu hướng',
      cell: (s) => {
        const t = trendTag(s.trend, s.trend_diff);
        return t ? <Tag tone={t.tone}>{t.label}</Tag> : '—';
      },
    },
    {
      key: 'attention',
      header: 'Cần chú ý',
      cell: (s) =>
        s.attention.length === 0
          ? '—'
          : s.attention.map((a) => (
              <div key={a.code} className="py-0.5">
                <Tag tone="warning" icon="warning">
                  {viDecimals(a.text)}
                </Tag>
              </div>
            )),
    },
    {
      key: 'profile',
      header: 'Hồ sơ',
      cell: (s) => (
        <Link
          to={`/gv/lop/${classId}/hoc-sinh/${s.student_id}`}
          className="text-link underline"
          aria-label={`Hồ sơ ${s.full_name}`}
        >
          Hồ sơ
        </Link>
      ),
    },
  ];
}

export function ClassStudentsTab({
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
  const rows = studentRows(query.data?.rows ?? [], students);
  const cards = narrow && (query.isPending || rows.length > 0);
  return (
    <section aria-labelledby="gv11-hs" className="flex flex-col gap-2">
      <h2 id="gv11-hs" className="text-h4">
        Học sinh · {students.length}
      </h2>
      <p className="text-caption text-fg-muted">
        Số tính trên toàn khoá. Vắng có phép vẫn tính là vắng. Xu hướng so Điểm TB nhận xét của các
        buổi gần nhất với cùng số buổi ngay trước đó.
      </p>
      {cards ? (
        <ClassStudentCards
          label="Học sinh của lớp"
          rows={rows}
          loading={query.isPending}
          fields={(r) => [
            ['Chuyên cần', percentText(r.attendance.rate)],
            ['Làm BTVN', percentText(r.homework.rate)],
            ['Điểm BTVN TB', pointText(r.homework.avg_score)],
            ['Điểm TB nhận xét', pointText(r.review_avg)],
          ]}
          extra={(r) => {
            const t = trendTag(r.trend, r.trend_diff);
            return (
              <>
                {(t || r.attention.length > 0) && (
                  <div className="flex flex-col items-start gap-1">
                    {t && <Tag tone={t.tone}>{t.label}</Tag>}
                    {r.attention.map((a) => (
                      <Tag key={a.code} tone="warning" icon="warning">
                        {viDecimals(a.text)}
                      </Tag>
                    ))}
                  </div>
                )}
                <ButtonLink
                  to={`/gv/lop/${classId}/hoc-sinh/${r.student_id}`}
                  icon="chevronRight"
                  fullWidth
                  aria-label={`Hồ sơ học sinh ${r.full_name}`}
                >
                  Hồ sơ học sinh
                </ButtonLink>
              </>
            );
          }}
        />
      ) : (
        <Table<StudentRow>
          caption="Học sinh của lớp"
          columns={columns(classId)}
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
    </section>
  );
}
