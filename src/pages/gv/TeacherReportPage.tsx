// GV2-07 Báo cáo của tôi (cổng giáo viên, chỉ đọc; thay GV-16 Giờ dạy của tôi): năm tab Giờ dạy, Đúng hạn, Lớp học, Học sinh, Xuất báo cáo
// theo canvas GV2 v7. Lọc tháng và lớp; dữ liệu từ app.teacher_report_summary, _classes, _sessions (migration 738) và _students (739);
// thẻ «Lớp cần chú ý» ở tab Lớp học từ app.teacher_report_content_attention (769).
// Chỉ buổi của chính mình (giáo viên hoặc trợ giảng), máy chủ kiểm quyền và tính mọi số.
import { ReportTopCards } from './ReportTopCards';
import { useInfiniteQuery, useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { useSearchParams } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { vnDayBounds } from '../../lib/vnDay';
import { Button } from '../../ui/Button';
import { Alert, Spinner } from '../../ui/Feedback';
import { Select, Tabs } from '../../ui/Overlays';
import { downloadText } from '../lead/csv';
import { dataAsOfText, reportCsv, reportFileName } from './reportExport';
import { asExtras } from './reportExtrasLogic';
import { asClassAttention } from './reportAttentionLogic';
import type { AttentionState } from './reportExtras';
import { monthTitle, shiftMonth } from './hoursLogic';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';
import {
  REPORT_TABS,
  reportTab,
  subjectOptions,
  type Page,
  type ReportClass,
  type ReportSession,
  type ReportStudent,
  type ReportSummary,
} from './reportLogic';
import { asBreakdown } from './reportBreakdownLogic';
import { ClassesTab, ExportTab, HoursTab, OnTimeTab, StudentsTab } from './reportTabs';

const ALL = 'ALL';
const MONTHS_BACK = 11; // allow-number: số tháng cũ cho chọn trong ô tháng (hiển thị, một năm gồm tháng này)

/** Các tháng cho ô chọn: tháng sau, tháng này, rồi lùi 11 tháng; tháng đang chọn luôn có mặt. */
function monthChoices(selected: string, thisMonth: string) {
  const keys = Array.from({ length: MONTHS_BACK + 2 }, (_, i) => shiftMonth(thisMonth, 1 - i));
  if (!keys.includes(selected)) keys.push(selected);
  return keys.map((k) => ({ value: k, label: monthTitle(k) }));
}

export function TeacherReportPage() {
  const supabase = useDb();
  const [search, setSearch] = useSearchParams();
  const tab = reportTab(search.get('tab'));
  const todayKey = vnDayBounds().dateKey;
  const thisMonth = `${todayKey.slice(0, 8)}01`; // allow-number: cắt chuỗi yyyy-mm-dd
  const [month, setMonth] = useState(thisMonth);
  const [classId, setClassId] = useState(ALL);
  const [subject, setSubject] = useState(ALL);
  const filters = {
    p_month: month,
    p_class_id: classId === ALL ? null : classId,
    p_subject_code: subject === ALL ? null : subject,
  };

  const summary = useQuery({
    queryKey: ['gv-report-summary', filters],
    queryFn: () => rpc<ReportSummary>(supabase, 'teacher_report_summary', filters),
    refetchOnWindowFocus: true,
  });
  const classes = useQuery({
    queryKey: ['gv-report-classes', filters],
    queryFn: () => rpc<Page<ReportClass>>(supabase, 'teacher_report_classes', filters),
  });
  // Ô Lớp: các lớp có buổi của tôi trong tháng (không theo ô Lớp, ô Môn đang chọn). Khi chưa lọc, bộ tham số trùng với
  // danh sách ở trên nên hai ô dùng chung một lần gọi (D-30-16).
  const optionFilters = { p_month: month, p_class_id: null, p_subject_code: null };
  const classOptions = useQuery({
    queryKey: ['gv-report-classes', optionFilters],
    queryFn: () => rpc<Page<ReportClass>>(supabase, 'teacher_report_classes', optionFilters),
  });
  // Ô bổ sung của khung (migration 768): gọi riêng, không vào danh sách lỗi của màn; chưa có hàm thì các ô đó ẩn.
  const extrasQuery = useQuery({
    queryKey: ['gv-report-extras', filters],
    queryFn: () => rpc<unknown>(supabase, 'teacher_report_extras', filters),
    retry: false,
  });
  const extras = extrasQuery.isSuccess ? asExtras(extrasQuery.data) : undefined;
  // Giờ dạy theo loại buổi, loại lớp (migration 876): gọi riêng; lỗi hoặc chưa có hàm thì các khối đó ẩn.
  const breakdownQuery = useQuery({
    queryKey: ['gv-report-hours-breakdown', filters],
    queryFn: () => rpc<unknown>(supabase, 'teacher_report_hours_breakdown', filters),
    retry: false,
    enabled: tab === 'gio-day',
  });
  const breakdown = breakdownQuery.isSuccess ? asBreakdown(breakdownQuery.data) : undefined;
  // Thẻ «Lớp cần chú ý» (migration 769, B-30-36): chỉ tải ở tab Lớp học; lỗi thì báo ngay trong ô kèm «Thử lại», phần còn lại giữ nguyên.
  const attentionQuery = useQuery({
    queryKey: ['gv-report-attention', filters],
    queryFn: () => rpc<unknown>(supabase, 'teacher_report_content_attention', filters),
    enabled: tab === 'lop-hoc',
    retry: false,
  });
  const attentionData = attentionQuery.isSuccess
    ? asClassAttention(attentionQuery.data)
    : undefined;
  const attention: AttentionState = attentionData
    ? { status: 'ok', data: attentionData }
    : attentionQuery.isFetching || attentionQuery.isPending
      ? { status: 'loading' }
      : { status: 'error', onRetry: () => void attentionQuery.refetch() };
  const needSessions = tab === 'dung-han' || tab === 'xuat-bao-cao';
  const sessions = useInfiniteQuery({
    queryKey: ['gv-report-sessions', filters],
    initialPageParam: 0,
    queryFn: ({ pageParam }) =>
      rpc<Page<ReportSession>>(supabase, 'teacher_report_sessions', {
        ...filters,
        p_offset: pageParam,
      }),
    getNextPageParam: (last, pages) => {
      const loaded = pages.reduce((n, p) => n + p.rows.length, 0);
      return loaded < last.total && last.rows.length > 0 ? loaded : undefined;
    },
    enabled: needSessions,
  });
  const students = useQuery({
    queryKey: ['gv-report-students', filters],
    queryFn: () =>
      rpc<Page<ReportStudent>>(supabase, 'teacher_report_students', {
        ...filters,
        p_attention_only: true,
      }),
    enabled: tab === 'hoc-sinh',
  });

  const changeMonth = (m: string) => {
    setMonth(m);
    setClassId(ALL);
    setSubject(ALL);
  };
  // Chỉ xuất khi tab đang xem đã đủ số: tab có danh sách buổi phải tải hết, kẻo tệp thiếu dòng mà không ai biết.
  const pageList = sessions.data?.pages ?? [];
  const exportSessions = pageList.flatMap((p) => p.rows);
  const sessionsReady = !needSessions || (sessions.isSuccess && !sessions.hasNextPage);
  const studentsReady = tab !== 'hoc-sinh' || students.isSuccess;
  const stale = [summary, classes, sessions, students].some((q) => q.isError);
  const ready = Boolean(summary.data && classes.data) && sessionsReady && studentsReady && !stale;
  const exportExcel = () => {
    if (!summary.data || !classes.data) return;
    const classCode = classOptions.data?.rows.find((c) => c.class_id === classId)?.class_code;
    const subjectName = subjectOptions(classOptions.data?.rows ?? []).find(
      (o) => o.value === subject,
    )?.label;
    downloadText(
      reportFileName(tab, month),
      reportCsv(
        tab,
        {
          summary: summary.data,
          classes: classes.data.rows,
          sessions: exportSessions,
          students: students.data?.rows ?? [],
          studentTotal: students.data?.total ?? 0,
        },
        [
          monthTitle(month),
          `Lớp: ${classCode ?? 'Tất cả'}`,
          `Môn: ${subjectName ?? 'Tất cả'}`,
          `Dữ liệu đến ${dataAsOfText(summary.dataUpdatedAt)}`,
        ],
      ),
    );
  };

  const header = (
    <div className="flex flex-col gap-2">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h1 className="text-h2">Báo cáo</h1>
        <div className="flex flex-wrap gap-2 print:hidden">
          <Button variant="secondary" disabled={!ready} onClick={exportExcel}>
            Xuất Excel
          </Button>
          <Button variant="secondary" disabled={!ready} onClick={() => window.print()}>
            Xuất PDF
          </Button>
        </div>
      </div>
      <p className="text-caption text-fg-muted">
        Chỉ gồm dữ liệu giảng dạy của thầy cô. Báo cáo tổng hợp của cơ sở xem ở Looker Studio.
      </p>
      {/* Ô chọn tháng ẩn khi in, nên bản in/PDF cần một dòng chữ tháng riêng (Ra soát 13:40). */}
      <p data-print-month className="hidden text-body font-semibold print:block">
        {monthTitle(month)}
      </p>
      <div className="flex flex-wrap items-center gap-2">
        {/* Artifact GV16: một ô chọn tháng thay ba nút Tháng trước/này/sau. */}
        <Select
          label="Tháng"
          value={month}
          onChange={changeMonth}
          className="min-w-44 print:hidden"
          options={monthChoices(month, thisMonth)}
        />
        <Select
          label="Lớp"
          value={classId}
          onChange={setClassId}
          className="min-w-48"
          options={[
            { value: ALL, label: 'Lớp: Tất cả' },
            ...(classOptions.data?.rows ?? []).map((c) => ({
              value: c.class_id,
              label: c.class_code,
            })),
          ]}
        />
        <Select
          label="Môn"
          value={subject}
          onChange={setSubject}
          className="min-w-40"
          options={[
            { value: ALL, label: 'Môn: Tất cả' },
            ...subjectOptions(classOptions.data?.rows ?? []),
          ]}
        />
        {summary.data && (
          <p className="text-caption text-fg-muted">
            Dữ liệu đến {dataAsOfText(summary.dataUpdatedAt)}
          </p>
        )}
      </div>
      {needSessions && sessions.hasNextPage && (
        <p className="text-caption text-fg-muted print:hidden">
          Muốn xuất tệp đủ dòng: bấm «Xem thêm buổi» tới khi hết danh sách.
        </p>
      )}
      {/* UX BC-4: ô bổ sung (migration 768) lỗi thì nói ra, không ẩn lặng lẽ; phần còn lại của màn giữ nguyên. */}
      {extrasQuery.isError && (
        <div className="flex flex-wrap items-center gap-2 print:hidden">
          <p className="text-caption text-fg-muted">
            Một số ô số liệu bổ sung (biểu đồ theo tuần, Huỷ, Trễ trung bình, Hạn xuất, Tiến bộ
            nhiều nhất) chưa tải được.
          </p>
          <Button size="sm" onClick={() => void extrasQuery.refetch()}>
            Thử lại
          </Button>
        </div>
      )}
    </div>
  );

  const failed = [summary, classes, sessions, students].find((q) => q.isError);
  const body = (() => {
    if (failed?.error)
      return (
        <>
          {isForbidden(failed.error) ? (
            <GvForbidden kind="generic" />
          ) : (
            <Alert tone="danger">{errorOf(failed.error).message}</Alert>
          )}
          <div>
            <Button
              onClick={() => {
                void summary.refetch();
                void classes.refetch();
                if (needSessions) void sessions.refetch();
                if (tab === 'hoc-sinh') void students.refetch();
              }}
            >
              Thử lại
            </Button>
          </div>
        </>
      );
    const s = summary.data;
    const c = classes.data?.rows;
    if (!s || !c) return <Spinner />;
    const pages = sessions.data?.pages ?? [];
    const sessionRows = pages.flatMap((p) => p.rows);
    const more = {
      left: (pages[0]?.total ?? 0) - sessionRows.length,
      loading: sessions.isFetchingNextPage,
      onMore: () => void sessions.fetchNextPage(),
    };
    switch (tab) {
      case 'gio-day':
        return <HoursTab summary={s} classes={c} extras={extras} breakdown={breakdown} />;
      case 'dung-han':
        return sessions.isPending ? (
          <Spinner />
        ) : (
          <OnTimeTab summary={s} sessions={sessionRows} more={more} extras={extras} />
        );
      case 'lop-hoc':
        return <ClassesTab classes={c} extras={extras} attention={attention} />;
      case 'hoc-sinh':
        return students.data ? (
          <StudentsTab students={students.data.rows} total={students.data.total} extras={extras} />
        ) : (
          <Spinner />
        );
      case 'xuat-bao-cao':
        return sessions.isPending ? (
          <Spinner />
        ) : (
          <ExportTab summary={s} classes={c} sessions={sessionRows} more={more} extras={extras} />
        );
    }
  })();

  return (
    <div className="flex flex-col gap-4">
      {header}
      <ReportTopCards
        month={month}
        classId={filters.p_class_id}
        subject={filters.p_subject_code}
        summary={summary.data}
      />
      <Tabs
        label="Báo cáo"
        value={tab}
        onChange={(v) =>
          setSearch(
            (prev) => {
              const next = new URLSearchParams(prev);
              next.set('tab', v);
              return next;
            },
            { replace: true },
          )
        }
        items={REPORT_TABS.map((t) => ({
          value: t.value,
          label: t.label,
          content: t.value === tab ? <div className="flex flex-col gap-4">{body}</div> : null,
        }))}
      />
    </div>
  );
}
