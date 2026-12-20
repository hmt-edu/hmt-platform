// Bước 6 của buổi dạy · «Gửi phụ huynh» (artifact PH00 anh Trường duyệt 15/12, Chat 15:25): xuất phiếu từng em và báo cáo cả lớp (PNG, PDF)
// để giáo viên tự gửi vào nhóm Zalo (R-V2-40, QĐ-Đ291: không tự gửi). Phiếu KHÔNG hiện sẵn trên màn (anh đã bỏ); «Xem» mở hộp xem phiếu.
// Em vắng không có phiếu (R-GV-04). Dữ liệu một lần gọi cho cả buổi. Tệp tạo trên trình duyệt, không lưu lên máy chủ.
import { useQueryClient } from '@tanstack/react-query';
import { useMemo, useRef, useState, type ReactNode } from 'react';
import { useParams } from 'react-router';
import { errorOf, FORBIDDEN_CODE, rpc, useBoolSetting, useDb } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { Spinner, StateView } from '../../ui/Feedback';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import { Dialog } from '../../ui/Overlays';
import { StickyActionBar } from '../../ui/StickyActionBar';
import { useToast } from '../../ui/toastContext';
import { PANEL, STEP_FOOTER } from './panelClass';
import { PhieuEmView, BaoCaoLop } from './phieu/PhieuCards';
import {
  buildClassCard,
  buildStudentCard,
  bundleFileName,
  classFileName,
  isExamData,
  studentFileName,
  type ParentReportData,
  type PhieuEm,
} from './phieu/parentReport';
import { sessionExportKey } from './classReport';
import { useParentReport } from './phieu/useParentReport';
import { buildMissing, exportBlockers } from './sessionCompletion';
import { SessionHeader } from './SessionHeader';
import { SessionStepBar } from './SessionStepBar';
import { useHomeworkScale } from './useHomeworkScale';
import { useSessionOverview } from './useSessionContent';
import { FitWidth } from './phieu/FitWidth';

const CLASS_KEY = 'LOP';
type Format = 'PNG' | 'PDF';
type Row = {
  studentId: string;
  name: string;
  attendanceCode: string | null;
  attendance: string;
  card: PhieuEm | null;
};

export function ParentReportPage() {
  const { sessionId = '' } = useParams();
  const query = useParentReport(sessionId);
  if (query.isPending) {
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
        title={forbidden ? 'Bạn không xem được buổi này' : 'Không mở được màn Gửi phụ huynh'}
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
        {forbidden
          ? 'Giáo viên và trợ giảng chỉ thấy buổi của lớp mình được phân công.'
          : error.message}
      </StateView>
    );
  }
  return <ParentReportView sessionId={sessionId} data={query.data} />;
}

function attendanceTone(code: string | null): 'success' | 'warning' | 'danger' {
  if (code === 'CO_MAT') return 'success';
  if (code === 'DI_MUON') return 'warning';
  return 'danger';
}

function ParentReportView({ sessionId, data }: { sessionId: string; data: ParentReportData }) {
  const toast = useToast();
  const overview = useSessionOverview(sessionId).data;
  const requiresReview = useBoolSetting('session_done_requires_review');
  const scale = useHomeworkScale();
  const exam = isExamData(data);
  const merged: ParentReportData = useMemo(
    () => ({
      ...data,
      session: {
        ...data.session,
        branch_name: data.session.branch_name ?? overview?.branch_name ?? null,
      },
    }),
    [data, overview?.branch_name],
  );
  const rows: Row[] = useMemo(
    () =>
      merged.students.map((st) => ({
        studentId: st.student_id,
        name: st.full_name,
        attendanceCode: st.attendance_code,
        attendance: st.attendance_name ?? 'Chưa điểm danh',
        card: buildStudentCard(merged, st, scale?.max ?? null),
      })),
    [merged, scale?.max],
  );
  const classCard = useMemo(() => buildClassCard(merged), [merged]);
  const withCard = rows.filter((r) => r.card !== null);
  // «Đã xuất» dùng lại cờ có sẵn (Chat 16:15 mục 3): phiếu em app.set_reviews_exported (mig 823), báo cáo lớp app.mark_class_report_exported
  // (mig 731/748), khớp số với màn Nhận xét. Trạng thái trên màn cập nhật ngay sau khi ghi cờ.
  const [exported, setExported] = useState<Set<string>>(
    () =>
      new Set([...(data.exported_student_ids ?? []), ...(data.report_exported ? [CLASS_KEY] : [])]),
  );
  const supabase = useDb();
  const client = useQueryClient();
  const [busy, setBusy] = useState<string | null>(null);
  const [preview, setPreview] = useState<string | null>(null);
  const shelf = useRef<HTMLDivElement>(null);
  const date = data.session.session_date;
  const classCode = data.session.class_code;

  const complete = overview ? buildMissing(overview, null, requiresReview).length === 0 : true;
  // Chặn xuất khi các bước trước chưa đủ (anh Trường 00:34 16/12): cả phiếu một em, vì khối TB lớp / cao nhất lớp sai khi lớp chưa chấm xong.
  const blockers = overview ? exportBlockers(overview) : null;
  const blockReason =
    blockers === null
      ? 'Đang kiểm các bước của buổi'
      : blockers.length > 0
        ? `Chưa xuất được, còn thiếu: ${blockers.map((b) => `${b.title} (${b.summary})`).join('; ')}`
        : undefined;
  const blocked = blockReason !== undefined;
  /** Thuộc tính nút xuất khi bị chặn: vẫn rê chuột đọc được lý do (aria-disabled, không disabled). */
  const lockProps = blocked
    ? {
        'aria-disabled': 'true' as const,
        title: blockReason,
        className: 'cursor-not-allowed opacity-45',
      }
    : {};
  const kindName = exam ? 'Kết quả kiểm tra (buổi kiểm tra)' : 'Nhận xét học tập (buổi thường)';

  /** Phần tử phiếu đã dựng sẵn (khối ẩn cuối màn) của một em hoặc của lớp. */
  function nodeOf(key: string): HTMLElement | null {
    return shelf.current?.querySelector<HTMLElement>(`[data-phieu="${CSS.escape(key)}"]`) ?? null;
  }
  function fileOf(key: string, ext: 'png' | 'pdf'): string {
    if (key === CLASS_KEY) return classFileName(classCode, date, ext);
    const row = rows.find((r) => r.studentId === key);
    return studentFileName(row?.name ?? key, date, ext);
  }
  /** Ghi cờ Đã xuất sau khi tệp đã tải (một lần gọi cho cả mảng em, mig 823). Lỗi thì báo, tệp vẫn đã tải. */
  async function markExported(keys: string[]): Promise<boolean> {
    const students = keys.filter((k) => k !== CLASS_KEY);
    try {
      if (students.length > 0)
        await rpc(supabase, 'set_reviews_exported', {
          p_session_id: sessionId,
          p_student_ids: students,
          p_exported: true,
        });
      if (keys.includes(CLASS_KEY))
        await rpc(supabase, 'mark_class_report_exported', { p_session_id: sessionId });
      return true;
    } catch (e) {
      toast({
        tone: 'warning',
        title: `Đã tải tệp nhưng chưa ghi được dấu Đã xuất. ${errorOf(e).message}`,
      });
      return false;
    } finally {
      void client.invalidateQueries({ queryKey: ['gv-exported', sessionId] });
      void client.invalidateQueries({ queryKey: sessionExportKey(sessionId) });
    }
  }
  async function run(task: string, keys: string[], job: () => Promise<void>) {
    setBusy(task);
    try {
      await job();
    } catch (e) {
      toast({ tone: 'danger', title: `Không xuất được phiếu. ${errorOf(e).message}` });
      setBusy(null);
      return;
    }
    if (await markExported(keys)) setExported((cur) => new Set([...cur, ...keys]));
    setBusy(null);
  }
  function exportOne(key: string, format: Format) {
    if (blocked) return;
    const node = nodeOf(key);
    if (!node) return;
    void run(`${key}-${format}`, [key], async () => {
      const lib = await import('./phieu/exportPhieu');
      if (format === 'PNG') await lib.downloadPng({ node, fileName: fileOf(key, 'png') });
      else await lib.downloadPdf([node], fileOf(key, 'pdf'));
    });
  }
  function exportAll(format: Format) {
    if (blocked) return;
    const keys = withCard.map((r) => r.studentId);
    const list = keys.flatMap((key) => {
      const node = nodeOf(key);
      return node ? [{ node, fileName: fileOf(key, 'png') }] : [];
    });
    if (list.length === 0) return;
    void run(`ALL-${format}`, keys, async () => {
      const lib = await import('./phieu/exportPhieu');
      if (format === 'PNG') await lib.downloadPngZip(list, bundleFileName(classCode, date, 'zip'));
      else
        await lib.downloadPdf(
          list.map((f) => f.node),
          bundleFileName(classCode, date, 'pdf'),
        );
    });
  }

  const exportButtons = (key: string, name: string) => (
    <>
      <Button
        size="sm"
        loading={busy === `${key}-PNG`}
        disabled={busy !== null}
        {...lockProps}
        aria-label={`Tải PNG ${name}`}
        onClick={() => exportOne(key, 'PNG')}
      >
        PNG
      </Button>
      <Button
        size="sm"
        loading={busy === `${key}-PDF`}
        disabled={busy !== null}
        {...lockProps}
        aria-label={`Tải PDF ${name}`}
        onClick={() => exportOne(key, 'PDF')}
      >
        PDF
      </Button>
    </>
  );

  const previewRow = rows.find((r) => r.studentId === preview);
  const previewTitle =
    preview === CLASS_KEY
      ? 'Báo cáo cả lớp'
      : previewRow?.card
        ? `${previewRow.card.kind === 'KIEM_TRA' ? 'Kết quả kiểm tra' : 'Phiếu nhận xét'} · ${previewRow.name}`
        : '';
  const exportedCount = withCard.filter((r) => exported.has(r.studentId)).length;

  return (
    <div className="flex w-full flex-1 flex-col gap-3 p-4 lg:p-0">
      <SessionHeader
        sessionId={sessionId}
        heading={`${data.session.session_no ? `Buổi ${data.session.session_no} · ` : ''}Gửi phụ huynh`}
        session={data.session}
        badge={
          complete && (
            <Tag pill tone="success">
              <Icon name="check" size={16} /> Buổi đã hoàn tất
            </Tag>
          )
        }
      />
      <SessionStepBar sessionId={sessionId} current={5} exam={exam} />

      {blockers && blockers.length > 0 ? (
        <Band
          tone="warning"
          title="Chưa đủ các bước nên chưa xuất phiếu"
          actions={blockers.map((b) =>
            b.path ? (
              <ButtonLink key={b.key} size="sm" to={b.path}>
                Mở bước {b.title}
              </ButtonLink>
            ) : null,
          )}
        >
          Xuất lúc này phiếu sẽ thiếu nội dung, TB lớp và cao nhất lớp chưa đúng. Còn thiếu:{' '}
          {blockers.map((b) => `${b.title} (${b.summary})`).join('; ')}.
        </Band>
      ) : complete ? (
        <Band tone="success" title="Buổi đã xong. Xuất phiếu gửi phụ huynh">
          Phiếu tự điền từ điểm danh, nội dung, nhận xét và BTVN của buổi. Mẫu phiếu: {kindName}.
        </Band>
      ) : (
        <Band tone="warning" title="Buổi chưa xong. Phiếu lấy theo dữ liệu đã lưu">
          Còn bước chưa làm xong nên phiếu có thể thiếu nhận xét hoặc BTVN. Mẫu phiếu: {kindName}.
        </Band>
      )}

      <section
        aria-label="Báo cáo cả lớp"
        className={cn(PANEL, 'flex flex-wrap items-center gap-3 bg-surface px-4 py-3')}
      >
        <span
          aria-hidden="true"
          className="flex size-10 shrink-0 items-center justify-center rounded-box bg-info-subtle text-info"
        >
          <Icon name="customers" size={20} />
        </span>
        <div className="min-w-0 flex-1">
          <h2 className="text-body-lg font-semibold">Báo cáo cả lớp</h2>
          <p className="text-caption text-fg-muted">
            Một phiếu chung gửi nhóm Zalo phụ huynh của lớp ·{' '}
            {exported.has(CLASS_KEY) ? 'Đã xuất' : 'Chưa xuất'}
          </p>
        </div>
        <div className="flex items-center gap-2">
          <Button variant="text" onClick={() => setPreview(CLASS_KEY)}>
            Xem phiếu
          </Button>
          {exportButtons(CLASS_KEY, 'báo cáo cả lớp')}
        </div>
      </section>

      <section
        aria-label="Phiếu từng em"
        className={cn(PANEL, 'overflow-hidden bg-surface lg:flex-1')}
      >
        <div className="flex flex-wrap items-center gap-3 px-4 py-3">
          <div className="min-w-0 flex-1">
            <h2 className="text-body-lg font-semibold">Phiếu từng em</h2>
            <p className="text-caption text-fg-muted">
              Đã xuất {exportedCount} / {withCard.length} phiếu · em vắng không có phiếu
            </p>
          </div>
          <Button
            loading={busy === 'ALL-PDF'}
            disabled={busy !== null || withCard.length === 0}
            {...lockProps}
            onClick={() => exportAll('PDF')}
          >
            Tải tất cả PDF
          </Button>
          <Button
            variant="primary"
            icon="download"
            loading={busy === 'ALL-PNG'}
            disabled={busy !== null || withCard.length === 0}
            {...lockProps}
            onClick={() => exportAll('PNG')}
          >
            Tải tất cả PNG (ZIP)
          </Button>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-body">
            {/* Artifact PH00: tiêu đề bảng nền xám xanh nhạt, không nền be (Ra soát 10:19 16/12). */}
            <thead className="bg-info-subtle text-left">
              <tr>
                <th scope="col" className="w-12 px-4 py-2.5 font-semibold">
                  #
                </th>
                <th scope="col" className="px-4 py-2.5 font-semibold">
                  Học sinh
                </th>
                <th scope="col" className="px-4 py-2.5 font-semibold">
                  Điểm danh
                </th>
                <th scope="col" className="px-4 py-2.5 font-semibold">
                  Phiếu
                </th>
                <th scope="col" className="px-4 py-2.5 text-right font-semibold">
                  Xuất phiếu
                </th>
              </tr>
            </thead>
            <tbody>
              {rows.map((row, i) => (
                <tr key={row.studentId} className="border-t border-border">
                  <td className="px-4 py-2 text-fg-muted">{i + 1}</td>
                  <td className="px-4 py-2 font-medium">{row.name}</td>
                  <td className="px-4 py-2">
                    <Tag pill tone={attendanceTone(row.attendanceCode)}>
                      {row.attendance}
                    </Tag>
                  </td>
                  {row.card ? (
                    <>
                      <td className="px-4 py-2">
                        <Tag pill tone={exported.has(row.studentId) ? 'success' : 'neutral'}>
                          {exported.has(row.studentId) ? 'Đã xuất' : 'Chưa xuất'}
                        </Tag>
                      </td>
                      <td className="px-4 py-2">
                        <div className="flex items-center justify-end gap-2">
                          <Button
                            variant="text"
                            aria-label={`Xem phiếu ${row.name}`}
                            onClick={() => setPreview(row.studentId)}
                          >
                            Xem
                          </Button>
                          {exportButtons(row.studentId, row.name)}
                        </div>
                      </td>
                    </>
                  ) : (
                    <td colSpan={2} className="px-4 py-2 text-fg-muted">
                      Không có phiếu
                    </td>
                  )}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>

      <StickyActionBar className={STEP_FOOTER}>
        <ButtonLink to={`/gv/buoi/${sessionId}/cham-btvn`} variant="secondary" className="ml-auto">
          Về Chấm BTVN
        </ButtonLink>
        <ButtonLink to="/gv" variant="primary">
          Xong, về Trang chủ
        </ButtonLink>
      </StickyActionBar>

      <Dialog
        open={preview !== null}
        onOpenChange={(open) => !open && setPreview(null)}
        title={previewTitle}
        wide
        headerActions={preview && exportButtons(preview, previewTitle)}
      >
        {preview === CLASS_KEY ? (
          <FitWidth width={PHIEU_WIDTH}>
            <BaoCaoLop data={classCard} />
          </FitWidth>
        ) : previewRow?.card ? (
          <FitWidth width={PHIEU_WIDTH}>
            <PhieuEmView data={previewRow.card} />
          </FitWidth>
        ) : null}
      </Dialog>

      {/* Bản dựng để xuất (không hiện, không đọc): hàm xuất chụp đúng phần tử phiếu khổ 794px. */}
      <div
        ref={shelf}
        inert
        aria-hidden="true"
        className="pointer-events-none fixed top-0 -left-[10000px]"
      >
        <BaoCaoLop data={classCard} exportKey={CLASS_KEY} />
        {withCard.map(
          (r) => r.card && <PhieuEmView key={r.studentId} data={r.card} exportKey={r.studentId} />,
        )}
      </div>
    </div>
  );
}

const PHIEU_WIDTH = 794; // allow-number: khổ phiếu của artifact (px)

function Band({
  tone,
  title,
  children,
  actions,
}: {
  tone: 'success' | 'warning';
  title: string;
  children: ReactNode;
  /** Nút «Mở bước …» bên phải (khi chặn xuất). */
  actions?: ReactNode;
}) {
  const ok = tone === 'success';
  return (
    <div
      role="status"
      className={
        ok
          ? 'flex items-center gap-3 rounded-panel border border-success/40 shadow-panel bg-success-subtle px-4 py-3'
          : 'flex items-center gap-3 rounded-panel border border-warning/40 shadow-panel bg-warning-subtle px-4 py-3'
      }
    >
      <span
        aria-hidden="true"
        className={
          ok
            ? 'flex size-9 shrink-0 items-center justify-center rounded-full bg-success-solid text-neutral-0'
            : 'flex size-9 shrink-0 items-center justify-center rounded-full bg-warning-solid text-fg'
        }
      >
        <Icon name={ok ? 'check' : 'clock'} size={20} />
      </span>
      <div className="min-w-0">
        <p
          className={
            ok ? 'font-semibold text-on-success-subtle' : 'font-semibold text-on-warning-subtle'
          }
        >
          {title}
        </p>
        <p className="text-caption text-fg-muted">{children}</p>
      </div>
      {actions && <div className="ml-auto flex flex-wrap justify-end gap-2">{actions}</div>}
    </div>
  );
}
