// GV-11 (canvas GV11 13/12) Chi tiết lớp (cổng giáo viên, chỉ đọc). Đầu trang và thẻ số: ClassHeader. Năm tab: «Tổng quan» (Thông tin lớp, Buổi học, biểu đồ nhận xét và ba thanh theo nhóm, Yêu cầu đang mở), «Học sinh», «Buổi học», «Nhận xét», «Bài tập về nhà». Yêu cầu của lớp xem ở Hỗ trợ đã lọc theo lớp; bài LMS (Giao bài, Bài đã giao) tạm ẩn.
// Máy chủ quyết lớp nào xem được (app.teacher_class_overview, R-GV-08) và tính mọi con số; trang chỉ đặt chữ.
import { useQuery } from '@tanstack/react-query';
import { Link, useParams, useSearchParams } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { useCrumbTail } from '../../layout/CrumbTail';
import { Button } from '../../ui/Button';
import { Alert, Spinner } from '../../ui/Feedback';
import { GvPillTabs } from '../../ui/GvPillTabs';
import { ClassHeader } from './ClassHeader';
import { ClassGroupBlock } from './ClassGroupBars';
import { ClassHomeworkTab } from './ClassHomeworkTab';
import { ClassReviewTab } from './ClassReviewTab';
import { ClassScoreChart } from './ClassScoreChart';
import { ClassSessions } from './ClassSessions';
import { ClassSessionsTab } from './ClassSessionsTab';
import { ClassStudentsTab } from './ClassStudentsTab';
import { classFacts, classSessionProgress, type ClassOverview } from './classOverviewLogic';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';

export function TeacherClassPage() {
  const supabase = useDb();
  const { classId = '' } = useParams();
  // Tab nằm trên địa chỉ để quay lại từ hồ sơ học sinh vẫn đúng tab.
  const [params, setParams] = useSearchParams();
  const asked = params.get('tab');
  const tab = ['buoi-hoc', 'hoc-sinh', 'btvn', 'nhan-xet'].includes(asked ?? '')
    ? (asked as string)
    : 'tong-quan';
  const query = useQuery({
    queryKey: ['gv-class', classId],
    queryFn: () => rpc<ClassOverview>(supabase, 'teacher_class_overview', { p_class_id: classId }),
    refetchOnWindowFocus: true,
  });
  // Thanh trên ghi «Lớp chi tiết» (artifact GV11); tên lớp nằm ở đầu trang.
  useCrumbTail(query.data ? 'Lớp chi tiết' : null);
  const back = (
    <Link className="text-link underline" to="/gv/lop">
      Lớp của tôi
    </Link>
  );
  if (query.isPending)
    return (
      <div className="flex max-w-xl flex-col gap-3">
        <h1 className="text-h2">Lớp</h1>
        <Spinner />
      </div>
    );
  if (query.isError)
    return (
      <div className="flex max-w-xl flex-col gap-3">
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
    <div className="flex w-full flex-col gap-5">
      <ClassHeader overview={o} />

      <GvPillTabs
        label="Nội dung lớp"
        soft
        value={tab}
        onChange={(v) => setParams(v === 'tong-quan' ? {} : { tab: v }, { replace: true })}
        items={[
          {
            value: 'tong-quan',
            label: 'Tổng quan',
            content: (
              // Artifact GV11: bốn khối (ba nhóm điểm nhận xét + BTVN & kiểm tra). Thông tin lớp, Buổi học nằm dưới cho tới khi Chat chốt nơi chuyển.
              <div className="flex flex-col gap-5">
                <div className="grid items-start gap-5 lg:grid-cols-2">
                  <ClassGroupBlock classId={classId} group="THAI_DO" />
                  <ClassScoreChart classId={classId} />
                  <ClassGroupBlock classId={classId} group="TIEP_THU" />
                  <ClassGroupBlock classId={classId} group="VAN_DUNG" />
                </div>
                <ClassSessions classId={classId} room={classFacts(o).rooms} />
              </div>
            ),
          },
          {
            value: 'hoc-sinh',
            label: 'Học sinh',
            count: o.students.length,
            content: <ClassStudentsTab classId={classId} students={o.students} />,
          },
          {
            value: 'buoi-hoc',
            label: 'Buổi học',
            content: (
              <ClassSessionsTab
                sessions={o.sessions}
                room={classFacts(o).rooms}
                progress={classSessionProgress(o)}
              />
            ),
          },
          {
            value: 'nhan-xet',
            label: 'Nhận xét',
            content: <ClassReviewTab classId={classId} students={o.students} />,
          },
          {
            value: 'btvn',
            label: 'Bài tập về nhà',
            // KHO #24 (RS-1205-05): giáo viên tìm chỗ giao bài ở tab BTVN trước, nên nút «Giao bài» đặt ngay đầu tab.
            content: (
              <div className="flex flex-col gap-4">
                <ClassHomeworkTab classId={classId} students={o.students} />
              </div>
            ),
          },
        ]}
      />
    </div>
  );
}
