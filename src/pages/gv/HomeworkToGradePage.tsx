// «Bài tập cần chấm» (cổng giáo viên): mọi bài BTVN chưa chấm của MỌI lớp mình dạy hoặc trợ giảng, nhóm theo lớp, mỗi dòng là một buổi giao bài
// bấm vào màn chấm BTVN của buổi đó (Chat 00:23 16/12). Một lần gọi hàm DB teacher_my_homework_to_grade (mig 887), phân trang ở máy chủ.
// «Chưa chấm» theo app.homework_roster (mig 888): em chưa có trạng thái nào, kể cả đặt sẵn. Dòng dẫn tới buổi CHẤM (buổi kế của buổi giao). Bài Nộp sau do màn Việc nợ theo dõi riêng (teacher_my_late_homework).
// Màn này CHƯA có khung thiết kế: dựng từ khuôn danh sách GV sẵn có, chờ Design vẽ khung.
import { useState } from 'react';
import { Link } from 'react-router';
import { errorOf, FORBIDDEN_CODE, useIntSetting } from '../../lib/db';
import { formatDate, formatNumber } from '../../lib/format';
import { Button, ButtonLink } from '../../ui/Button';
import { Pagination } from '../../ui/Data';
import { Spinner, StateView } from '../../ui/Feedback';
import { groupByClass, useHomeworkToGrade } from './useHomeworkToGrade';

export function HomeworkToGradePage() {
  const pageSize = useIntSetting('list_page_size_default');
  const [page, setPage] = useState(1);
  const query = useHomeworkToGrade(pageSize, pageSize === null ? 0 : (page - 1) * pageSize);
  if (pageSize === null || query.isPending) {
    return (
      <div className="flex min-h-40 items-center justify-center p-4">
        <Spinner />
      </div>
    );
  }
  if (query.isError) {
    const error = errorOf(query.error);
    const forbidden = error.code === FORBIDDEN_CODE;
    return (
      <StateView
        kind={forbidden ? 'forbidden' : 'error'}
        title={forbidden ? 'Bạn không xem được mục này' : 'Không mở được danh sách bài cần chấm'}
        actions={
          forbidden ? (
            <ButtonLink to="/gv" variant="primary">
              Về Trang chủ
            </ButtonLink>
          ) : (
            <Button variant="primary" onClick={() => void query.refetch()}>
              Thử lại
            </Button>
          )
        }
      >
        {forbidden ? 'Chỉ giáo viên, trợ giảng xem được bài cần chấm.' : error.message}
      </StateView>
    );
  }
  const { total, pending_total: pending, rows } = query.data;
  if (total === 0) {
    return (
      <StateView
        kind="empty"
        title="Không còn bài tập cần chấm"
        actions={
          <ButtonLink to="/gv" variant="primary">
            Về Trang chủ
          </ButtonLink>
        }
      >
        Mọi bài BTVN của các lớp bạn dạy đã được chọn trạng thái.
      </StateView>
    );
  }
  const groups = groupByClass(rows);
  return (
    <div className="mx-auto flex w-full max-w-3xl flex-col gap-4 p-4">
      <header>
        <h1 className="text-h3">Bài tập cần chấm</h1>
        <p className="text-caption text-fg-muted">
          {formatNumber(pending)} bài chưa chấm ở {formatNumber(total)} buổi giao bài. Chưa có em
          nào được chọn trạng thái; bấm một dòng để chấm ở buổi kế tiếp.
        </p>
      </header>
      {groups.map((g) => (
        <section key={g.classId} className="rounded-control border border-border bg-surface">
          <h2 className="border-b border-border px-3 py-2 text-body font-semibold">
            {g.code}
            {g.subject ? ` · ${g.subject}` : ''}
          </h2>
          <ul className="divide-y divide-border">
            {g.rows.map((r) => (
              <li key={r.session_id}>
                <Link
                  to={`/gv/buoi/${r.session_id}/cham-btvn`}
                  className="flex min-h-11 items-center justify-between gap-3 px-3 py-2 hover:bg-neutral-50"
                >
                  <span>
                    Bài buổi {r.given_session_no} · {formatDate(r.given_session_date)}
                    <span className="text-fg-muted"> · chấm ở buổi {r.session_no}</span>
                  </span>
                  <span className="tabular text-fg-muted">
                    <b className="text-fg">{formatNumber(r.to_grade)}</b> / {formatNumber(r.total)}{' '}
                    chưa chấm
                  </span>
                </Link>
              </li>
            ))}
          </ul>
        </section>
      ))}
      <Pagination page={page} pageSize={pageSize} total={total} onPageChange={setPage} />
    </div>
  );
}
