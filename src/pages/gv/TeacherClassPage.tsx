// GV-11, GV2-05 Chi tiết lớp (cổng giáo viên, chỉ đọc). Đầu trang và thẻ số: ClassHeader. «Tổng quan»: Thông tin lớp, Buổi học, biểu đồ nhận xét, Yêu cầu của lớp, Bài đã giao (khi bật Học tập). Tab «Buổi học», «Học sinh», «BTVN» (đầu tab có nút Giao bài khi bật Học tập), «Nhận xét», «Yêu cầu».
// Máy chủ quyết lớp nào xem được (app.teacher_class_overview, R-GV-08) và tính mọi con số; trang chỉ đặt chữ.
import { useQuery } from '@tanstack/react-query';
import { Link, useParams, useSearchParams } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { useCrumbTail } from '../../layout/CrumbTail';
import { Button, ButtonLink } from '../../ui/Button';
import { Alert, Spinner } from '../../ui/Feedback';
import { Tabs } from '../../ui/Overlays';
import { ClassHeader, ClassInfo } from './ClassHeader';
import { ClassHomeworkTab } from './ClassHomeworkTab';
import { ClassRequestsTab } from './ClassRequestsTab';
import { ClassReviewTab, ClassReviewTrend } from './ClassReviewTab';
import { ClassSessions } from './ClassSessions';
import { ClassSessionsTab } from './ClassSessionsTab';
import { ClassStudentsTab } from './ClassStudentsTab';
import type { ClassOverview } from './classOverviewLogic';
import { classTitle } from './classesLogic';
import { useAccess } from '../../nav/AccessContext';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';

export function TeacherClassPage() {
  const supabase = useDb();
  const hocTapOn = useAccess().featureOn('HOC_TAP'); // công tắc Học tập: kiểm ở giao diện (hàm DB đã kiểm)
  const { classId = '' } = useParams();
  // Tab nằm trên địa chỉ để quay lại từ hồ sơ học sinh vẫn đúng tab.
  const [params, setParams] = useSearchParams();
  const asked = params.get('tab');
  const tab = ['buoi-hoc', 'hoc-sinh', 'btvn', 'nhan-xet', 'yeu-cau'].includes(asked ?? '')
    ? (asked as string)
    : 'tong-quan';
  const query = useQuery({
    queryKey: ['gv-class', classId],
    queryFn: () => rpc<ClassOverview>(supabase, 'teacher_class_overview', { p_class_id: classId }),
    refetchOnWindowFocus: true,
  });
  useCrumbTail(query.data ? classTitle(query.data.class) || query.data.class.code : null);
  const back = (
    <Link className="text-link underline" to="/gv/lop">
      Lớp học
    </Link>
  );
  if (query.isPending)
    return (
      <div className="mx-auto flex max-w-xl flex-col gap-3">
        <h1 className="text-h2">Lớp</h1>
        <Spinner />
      </div>
    );
  if (query.isError)
    return (
      <div className="mx-auto flex max-w-xl flex-col gap-3">
        <h1 className="text-h2">Lớp</h1>
        {isForbidden(query.error) ? (
          <GvForbidden kind="generic" />
        ) : (
          <Alert tone="danger">{errorOf(query.error).message}</Alert>
        )}
        <div className="flex gap-3">
          <Button onClick={() => void query.refetch()}>Thử lại</Button>
          {back}
        </div>
      </div>
    );

  const o = query.data;
  return (
    <div className="mx-auto flex w-full max-w-6xl flex-col gap-5">
      <ClassHeader overview={o} onOpenTab={(v) => setParams({ tab: v }, { replace: true })} />

      <Tabs
        label="Nội dung lớp"
        value={tab}
        onChange={(v) => setParams(v === 'tong-quan' ? {} : { tab: v }, { replace: true })}
        items={[
          {
            value: 'tong-quan',
            label: 'Tổng quan',
            content: (
              // UX LH-2 (khung GV2-05_chi_tiet_lop): laptop hai cột 1,5fr | 1fr; cột trái Thông tin lớp + Buổi học,
              // cột phải Điểm nhận xét + Yêu cầu (Tester 11:35: bản trước xếp theo hàng, trống dưới Thông tin lớp).
              // Điện thoại một cột, thứ tự Thông tin lớp → Buổi học → Điểm nhận xét → Yêu cầu như cũ.
              // Hai cột cao bằng nhau: khối cuối mỗi cột kéo hết chiều cao (B1).
              <div className="grid items-stretch gap-5 lg:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)]">
                <div className="flex min-w-0 flex-col gap-5">
                  <ClassInfo overview={o} />
                  <ClassSessions classId={classId} />
                </div>
                <div className="flex min-w-0 flex-col gap-5">
                  <ClassReviewTrend classId={classId} />
                  <ClassRequestsTab
                    classId={classId}
                    onShowAll={() => setParams({ tab: 'yeu-cau' }, { replace: true })}
                  />
                </div>
                {hocTapOn && (
                  <section className="flex flex-col gap-2 lg:col-span-2">
                    <h2 className="text-h3">Bài đã giao trên LMS</h2>
                    <p className="text-fg-muted">
                      Giao bài cho cả lớp hoặc từng em, xem em nào đã nộp.
                    </p>
                    <LmsEntryButtons classId={classId} />
                  </section>
                )}
              </div>
            ),
          },
          {
            value: 'buoi-hoc',
            label: 'Buổi học',
            content: <ClassSessionsTab sessions={o.sessions} />,
          },
          {
            value: 'hoc-sinh',
            label: 'Học sinh',
            count: o.students.length,
            content: <ClassStudentsTab classId={classId} students={o.students} />,
          },
          {
            value: 'btvn',
            label: 'BTVN',
            // KHO #24 (RS-1205-05): giáo viên tìm chỗ giao bài ở tab BTVN trước, nên nút «Giao bài» đặt ngay đầu tab.
            content: (
              <div className="flex flex-col gap-4">
                {hocTapOn && (
                  <div className="flex flex-wrap items-center justify-between gap-3">
                    <p className="text-fg-muted">Giao bài trên LMS cho cả lớp hoặc từng em.</p>
                    <LmsEntryButtons classId={classId} />
                  </div>
                )}
                <ClassHomeworkTab classId={classId} students={o.students} />
              </div>
            ),
          },
          {
            value: 'nhan-xet',
            label: 'Nhận xét',
            content: <ClassReviewTab classId={classId} students={o.students} />,
          },
          {
            value: 'yeu-cau',
            label: 'Yêu cầu',
            content: <ClassRequestsTab classId={classId} />,
          },
        ]}
      />
    </div>
  );
}

/** Lối vào LMS của lớp (GV-17): «Giao bài» mở thẳng form giao, «Bài đã giao» mở danh sách. Dùng ở tab Tổng quan và tab BTVN. */
function LmsEntryButtons({ classId }: { classId: string }) {
  return (
    <div className="flex flex-wrap gap-2">
      <ButtonLink variant="primary" icon="plus" to={`/gv/lop/${classId}/bai-giao/moi`}>
        Giao bài
      </ButtonLink>
      <ButtonLink variant="secondary" to={`/gv/lop/${classId}/bai-giao`}>
        Bài đã giao
      </ButtonLink>
    </div>
  );
}
