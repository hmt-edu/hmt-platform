// GV2-05 Chi tiết lớp, tab Học sinh: mỗi em một dòng (chuyên cần, làm BTVN, điểm BTVN, điểm nhận xét, xu hướng, cần chú ý) và liên kết «Hồ sơ».
// Máy chủ quyết quyền xem và tính mọi số (app.teacher_class_student_stats, R-GV-08, R-GV-12, R-GV-26). Không có học phí, công nợ, liên hệ phụ huynh (R-GV-13).
import { useState } from 'react';
import { Link } from 'react-router';
import { errorOf } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Table, Tag, type Column } from '../../ui/Data';
import { Alert, StateView } from '../../ui/Feedback';
import { GvAvatar } from '../../ui/GvAvatar';
import { Select } from '../../ui/Overlays';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { REVIEW_SCORE_MAX } from './reviewChartLogic';
import { ClassStudentCards } from './ClassStudentCards';
import {
  filterStudents,
  percentText,
  pointText,
  STUDENT_STATUS_OPTIONS,
  studentRows,
  studentStatus,
  studentStatusTag,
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
        <span className="flex items-center gap-2 font-medium">
          <GvAvatar name={s.full_name} size="sm" tone="info" />
          <span>{s.full_name}</span>
        </span>
      ),
    },
    {
      key: 'attendance',
      header: 'Chuyên cần',
      cell: (s) => percentText(s.attendance.rate),
    },
    {
      key: 'homework',
      header: 'BTVN hoàn thành',
      cell: (s) => percentText(s.homework.rate),
    },
    {
      key: 'review',
      header: 'Nhận xét TB',
      cell: (s) =>
        s.review_avg === null ? '—' : `${pointText(s.review_avg)} / ${REVIEW_SCORE_MAX}`,
    },
    {
      // Artifact GV11: ba giá trị Tốt / Cần quan tâm / Điểm giảm, gom từ xu hướng và cảnh báo máy chủ đã tính.
      key: 'status',
      header: 'Trạng thái',
      cell: (s) => {
        const t = studentStatusTag(studentStatus(s));
        return <Tag tone={t.tone}>{t.label}</Tag>;
      },
    },
    {
      key: 'profile',
      header: '',
      cell: (s) => (
        <Link
          to={`/gv/lop/${classId}/hoc-sinh/${s.student_id}`}
          className="font-semibold text-brand-700 hover:underline"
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
  const [search, setSearch] = useState('');
  const [status, setStatus] = useState('');
  if (query.isError)
    return (
      <div className="flex flex-col gap-3">
        <Alert tone="danger">{errorOf(query.error).message}</Alert>
        <div>
          <Button onClick={() => void query.refetch()}>Thử lại</Button>
        </div>
      </div>
    );
  const rows = filterStudents(studentRows(query.data?.rows ?? [], students), search, status);
  const cards = narrow && (query.isPending || rows.length > 0);
  return (
    <section aria-labelledby="gv11-hs" className="flex flex-col gap-2">
      <h2 id="gv11-hs" className="sr-only">
        Học sinh · {students.length}
      </h2>
      {/* Artifact GV11: ô tìm và ô lọc trạng thái trên bảng. */}
      <div className="flex flex-wrap items-center gap-2">
        <input
          type="search"
          aria-label="Tìm học sinh trong lớp"
          placeholder="Tìm học sinh trong lớp..."
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          className="focus-ring tap h-control min-w-60 flex-1 rounded-control border border-border-strong bg-surface px-3 text-body placeholder:text-fg-muted focus-visible:border-focus"
        />
        <Select
          label="Trạng thái"
          value={status === '' ? 'all' : status}
          onChange={(v) => setStatus(v === 'all' ? '' : v)}
          options={[{ value: 'all', label: 'Tất cả trạng thái' }, ...STUDENT_STATUS_OPTIONS]}
        />
      </div>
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
