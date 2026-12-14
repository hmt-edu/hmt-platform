// GV2-07 Báo cáo của tôi: nội dung năm tab theo khung GV2-07_gio_day, _dung_han, _lop_hoc, _hoc_sinh, _xuat_ph (canvas GV2 v7).
// Số do máy chủ tính (migration 738, 739); ô nào khung có mà hàm chưa trả thì chưa hiện (ghi trong PR).
import type { ReactNode } from 'react';
import { Link } from 'react-router';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { StateView } from '../../ui/Feedback';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import {
  ClassCards,
  ExportClassCards,
  ExportStatus,
  HoursCards,
  LateCards,
  PendingExportCards,
  StageCards,
  StudentCards,
} from './reportCards';
import {
  STAGES,
  dayText,
  hoursLabel,
  lateAmountText,
  lateSessions,
  lateStageCell,
  pctText,
  scoreText,
  sessionText,
  studentProfilePath,
  slipsText,
  stageRatio,
  unexportedSessions,
  type ReportClass,
  type ReportSession,
  type ReportStudent,
  type ReportSummary,
} from './reportLogic';
import { hoursText } from './hoursLogic';
import { HoursByGroup, HoursByKind } from './reportBreakdown';
import type { HoursBreakdown } from './reportBreakdownLogic';
import { askCskhUrl } from './ticketLogic';
import {
  AttentionClassesTile,
  ClassesOverview,
  TopImprovers,
  WeeklyHours,
  type AttentionState,
} from './reportExtras';
import {
  cancelledOf,
  classTrendText,
  lateAvgText,
  sendDueText,
  type ReportExtras,
} from './reportExtrasLogic';

const TH = 'px-3 py-2';
const TD = 'px-3 py-2';
const NUM = 'tabular px-3 py-2 text-right';

export function Tile({
  label,
  value,
  note,
}: {
  label: string;
  value: string;
  note?: string | undefined;
}) {
  return (
    <div className="rounded-control border border-border bg-surface p-3">
      <p className="text-caption text-fg-muted">{label}</p>
      <p className="text-h3 tabular font-semibold">{value}</p>
      {note && <p className="text-caption text-fg-muted">{note}</p>}
    </div>
  );
}

function Tiles({ label, children }: { label: string; children: ReactNode }) {
  return (
    <section aria-label={label} className="grid grid-cols-2 gap-2 md:grid-cols-4">
      {children}
    </section>
  );
}

function TableBox({
  title,
  note,
  head,
  children,
}: {
  title: string;
  note?: string;
  head: ReactNode;
  children: ReactNode;
}) {
  return (
    <section aria-label={title} className="flex flex-col gap-1">
      <h2 className="text-h4">{title}</h2>
      {note && <p className="text-caption text-fg-muted">{note}</p>}
      <div className="overflow-x-auto rounded-control border border-border">
        <table aria-label={title} className="w-full text-body">
          <thead className="bg-surface-subtle text-left text-caption text-fg-muted">
            <tr>{head}</tr>
          </thead>
          <tbody>{children}</tbody>
        </table>
      </div>
    </section>
  );
}

function Empty({ title, children }: { title: string; children?: ReactNode }) {
  return (
    <StateView kind="empty" title={title} headingLevel={2}>
      {children}
    </StateView>
  );
}

/** Nút «Xem thêm buổi» khi danh sách buổi của tháng chưa tải hết (máy chủ phân trang). */
export type MoreSessions = { left: number; loading: boolean; onMore: () => void };
function More({ more }: { more: MoreSessions }) {
  if (more.left <= 0) return null;
  return (
    <div>
      <Button variant="secondary" loading={more.loading} onClick={more.onMore}>
        Xem thêm buổi ({more.left})
      </Button>
    </div>
  );
}

const openSession = (id: string) => `/gv/buoi/${id}`;
const STAGE_NOTE =
  'Tách khâu để thấy khâu nào hay trễ. Dấu Đúng hạn hay Trễ hạn của buổi chỉ tính theo hạn hoàn tất. Xuất báo cáo lớp xem ở tab Xuất báo cáo.';
const CLASS_NOTE =
  'Điểm TB nhận xét theo 3 nhóm. Điểm BTVN tính riêng, không gộp vào điểm nhận xét.';

// ---------------------------------------------------------------------------
// Tab Giờ dạy (GV2-07_gio_day): giờ tính lương chỉ từ buổi Done, theo lớp.
/** Cột «Tỷ lệ» của bảng giờ dạy theo lớp (artifact GV16): phần giờ của lớp trên tổng giờ tháng, có thanh. Máy chủ đã cộng giờ, ở đây chỉ chia. */
function HoursShare({ part, total }: { part: number; total: number }) {
  const pct = total > 0 ? (part / total) * 100 : null; // allow-number: đổi tỉ lệ sang phần trăm
  return (
    <span className="flex items-center gap-2">
      <span
        aria-hidden="true"
        className="h-1.5 w-20 overflow-hidden rounded-full bg-surface-subtle"
      >
        <span
          className="block h-full rounded-full bg-brand-500"
          style={{ width: `${pct ?? 0}%` }}
        />
      </span>
      <span className="tabular text-caption">{pct === null ? '—' : pctText(pct)}</span>
    </span>
  );
}

export function HoursTab({
  summary,
  classes,
  extras,
  breakdown,
}: {
  summary: ReportSummary;
  classes: ReportClass[];
  extras?: ReportExtras | undefined;
  breakdown?: HoursBreakdown | undefined;
}) {
  const narrow = useMedia(NARROW_TABLE);
  const h = summary.hours;
  const kindOf = (id: string) => breakdown?.by_class.find((b) => b.class_id === id)?.kind_code;
  return (
    <>
      <Tiles label="Tóm tắt giờ dạy">
        <Tile
          label="Giờ dạy tính lương (Hoàn thành)"
          value={hoursLabel(h.hours)}
          note={`${h.sessions} buổi Hoàn thành`}
        />
        {h.substitute !== undefined && (
          <Tile
            label="Buổi dạy thay"
            value={String(h.substitute)}
            note={`Đã nằm trong ${h.sessions} buổi Hoàn thành`}
          />
        )}
        {h.cancelled !== undefined && (
          <Tile label="Buổi huỷ" value={String(h.cancelled)} note="Không tính vào giờ dạy" />
        )}
        {h.not_done && (
          <Tile
            label="Buổi chưa Hoàn thành"
            value={String(h.not_done.sessions)}
            note={
              h.not_done.first ? `${sessionText(h.not_done.first)} · chưa tính giờ dạy` : undefined
            }
          />
        )}
      </Tiles>
      {breakdown && breakdown.total_hours > 0 && (
        <div className="grid gap-3 lg:grid-cols-2">
          <HoursByGroup data={breakdown} />
          <HoursByKind data={breakdown} />
        </div>
      )}
      {extras && <WeeklyHours weeks={extras.hours_by_week} />}
      {classes.length === 0 ? (
        <Empty title="Tháng này chưa có buổi Hoàn thành">
          Buổi chưa Hoàn thành chưa được tính giờ dạy. Chọn tháng khác ở ô Tháng.
        </Empty>
      ) : narrow ? (
        <HoursCards classes={classes} total={h} extras={extras} />
      ) : (
        <TableBox
          title="Giờ dạy theo lớp (buổi Hoàn thành)"
          head={
            <>
              <th className={TH}>Lớp</th>
              {breakdown && <th className={TH}>Loại</th>}
              <th className={`${TH} text-right`}>Buổi Hoàn thành</th>
              <th className={`${TH} text-right`}>Giờ dạy</th>
              <th className={`${TH} text-right`}>Dạy thay</th>
              {extras && <th className={`${TH} text-right`}>Huỷ</th>}
              <th className={TH}>Tỷ lệ</th>
            </>
          }
        >
          {classes.map((c) => (
            <tr key={c.class_id} className="border-t border-border">
              <td className={TD}>{c.class_code}</td>
              {breakdown && (
                <td className={TD}>
                  {kindOf(c.class_id) === undefined ? (
                    '—'
                  ) : kindOf(c.class_id) === 'RIENG' ? (
                    <Tag tone="info">Riêng</Tag>
                  ) : (
                    <Tag tone="brand">Chung</Tag>
                  )}
                </td>
              )}
              <td className={NUM}>{c.sessions}</td>
              <td className={NUM}>{hoursText(c.hours)}</td>
              <td className={NUM}>{c.substitute ? c.substitute : '—'}</td>
              {extras && <td className={NUM}>{cancelledOf(extras, c.class_id)}</td>}
              <td className={TD}>
                <HoursShare part={c.hours} total={h.hours} />
              </td>
            </tr>
          ))}
          <tr className="border-t border-border font-semibold">
            <td className={TD}>Tổng</td>
            {breakdown && <td className={TD} />}
            <td className={NUM}>{h.sessions}</td>
            <td className={NUM}>{hoursText(h.hours)}</td>
            <td className={NUM}>{h.substitute ? h.substitute : '—'}</td>
            {extras && <td className={NUM}>{h.cancelled ? h.cancelled : '—'}</td>}
            <td className={TD}>
              <HoursShare part={h.hours} total={h.hours} />
            </td>
          </tr>
        </TableBox>
      )}
      <p className="text-caption text-fg-muted">
        Giờ dạy chỉ tính buổi đã Hoàn thành, nên khớp với số buổi Hoàn thành ở tab Đúng hạn. Buổi
        huỷ không tính. Báo cáo chỉ hiện số buổi và số giờ, thù lao và tiền không hiển thị cho giáo
        viên. Cần hỏi về thù lao giờ, thầy cô tạo yêu cầu ở mục Hỗ trợ.{' '}
        <Link to="/gv/ho-tro/tao" className="focus-ring text-link underline">
          Tạo yêu cầu
        </Link>
      </p>
    </>
  );
}

// ---------------------------------------------------------------------------
// Tab Đúng hạn (GV2-07_dung_han): dấu Đúng/Trễ của buổi theo hạn hoàn tất; bảng tách khâu; buổi trễ trong tháng.
export function OnTimeTab({
  summary,
  sessions,
  more,
  extras,
}: {
  summary: ReportSummary;
  sessions: ReportSession[];
  more: MoreSessions;
  extras?: ReportExtras | undefined;
}) {
  const narrow = useMedia(NARROW_TABLE);
  const o = summary.on_time;
  const stamped = o.sessions - o.unstamped;
  const late = lateSessions(sessions);
  return (
    <>
      <Tiles label="Tóm tắt đúng hạn">
        <Tile
          label="Buổi Hoàn thành đúng hạn"
          value={`${o.on_time}/${stamped}`}
          note={pctText(stamped === 0 ? null : (o.on_time / stamped) * 100)} // allow-number: phần trăm
        />
        <Tile
          label="Buổi trễ hạn"
          value={String(o.late)}
          note={`Tổng trễ ${hoursText(o.late_hours)} giờ`}
        />
        {o.max_late && (
          <Tile
            label="Trễ nhiều nhất"
            value={hoursLabel(o.max_late.hours)}
            note={sessionText(o.max_late)}
          />
        )}
        {o.overdue_open && (
          <Tile
            label="Còn quá hạn chưa Hoàn thành"
            value={String(o.overdue_open.sessions)}
            note={o.overdue_open.first ? sessionText(o.overdue_open.first) : undefined}
          />
        )}
        {o.unstamped > 0 && (
          <Tile label="Chưa ghi nhận" value={String(o.unstamped)} note="Buổi cũ chưa có dấu hạn" />
        )}
      </Tiles>
      {narrow ? (
        <StageCards stages={o.stages} note={STAGE_NOTE} extras={extras} />
      ) : (
        <TableBox
          title="Đúng hạn theo từng khâu"
          note={STAGE_NOTE}
          head={
            <>
              <th className={TH}>Khâu</th>
              <th className={TH}>Hạn</th>
              <th className={`${TH} text-right`}>Đúng hạn</th>
              <th className={`${TH} text-right`}>Tỷ lệ</th>
              {extras && <th className={`${TH} text-right`}>Trễ TB (giờ)</th>}
            </>
          }
        >
          {STAGES.map((st) => {
            const r = stageRatio(o.stages[st.key]);
            return (
              <tr key={st.key} className="border-t border-border">
                <td className={TD}>{st.label}</td>
                <td className={TD}>{st.due}</td>
                <td className={NUM}>{r.total === 0 ? '—' : `${r.done}/${r.total}`}</td>
                <td className={NUM}>{pctText(r.rate)}</td>
                {extras && (
                  <td className={NUM}>{lateAvgText(extras.stage_late_avg_hours[st.key])}</td>
                )}
              </tr>
            );
          })}
        </TableBox>
      )}
      {late.length === 0 && more.left <= 0 ? (
        <Empty title="Tháng này không có buổi trễ hạn" />
      ) : narrow ? (
        <LateCards rows={late} />
      ) : (
        <TableBox
          title="Buổi trễ hạn trong tháng"
          head={
            <>
              <th className={TH}>Ngày</th>
              <th className={TH}>Buổi</th>
              <th className={TH}>Khâu trễ</th>
              <th className={TH}>Mức trễ</th>
              <th className={TH}>
                <span className="sr-only">Mở</span>
              </th>
            </>
          }
        >
          {late.map((s) => (
            <tr key={s.session_id} className="border-t border-border">
              <td className={TD}>{dayText(s.session_date)}</td>
              <td className={TD}>{sessionText(s)}</td>
              <td className={TD}>{lateStageCell(s)}</td>
              <td className={TD}>{lateAmountText(s.late_hours)}</td>
              <td className={TD}>
                <Link
                  to={openSession(s.session_id)}
                  className="focus-ring text-link hover:underline"
                >
                  Mở buổi
                </Link>
              </td>
            </tr>
          ))}
        </TableBox>
      )}
      <More more={more} />
    </>
  );
}

// ---------------------------------------------------------------------------
// Tab Lớp học (GV2-07_lop_hoc): chuyên cần (R-GV-26), BTVN (R-GV-12), Điểm TB nhận xét theo 3 nhóm (chữ canvas v9).
export function ClassesTab({
  classes,
  extras,
  attention,
}: {
  classes: ReportClass[];
  extras?: ReportExtras | undefined;
  attention?: AttentionState | undefined;
}) {
  const narrow = useMedia(NARROW_TABLE);
  if (classes.length === 0) return <Empty title="Tháng này chưa có lớp có buổi Hoàn thành" />;
  const attentionTile = attention && <AttentionClassesTile state={attention} />;
  return (
    <>
      {extras ? (
        <ClassesOverview overview={extras.classes_overview}>{attentionTile}</ClassesOverview>
      ) : (
        attentionTile && (
          <div className="grid grid-cols-2 gap-2 md:grid-cols-3">{attentionTile}</div>
        )
      )}
      {narrow ? (
        <ClassCards classes={classes} note={CLASS_NOTE} extras={extras} />
      ) : (
        <TableBox
          title="Kết quả theo lớp"
          note={CLASS_NOTE}
          head={
            <>
              <th className={TH}>Lớp</th>
              <th className={`${TH} text-right`}>Chuyên cần</th>
              <th className={`${TH} text-right`}>Làm BTVN</th>
              <th className={`${TH} text-right`}>Điểm BTVN TB</th>
              <th className={`${TH} text-right`}>Thái độ</th>
              <th className={`${TH} text-right`}>Kiến thức</th>
              <th className={`${TH} text-right`}>Kỹ năng</th>
              {extras && <th className={TH}>Xu hướng nhận xét</th>}
            </>
          }
        >
          {classes.map((c) => (
            <tr key={c.class_id} className="border-t border-border">
              <td className={TD}>{c.class_code}</td>
              <td className={NUM}>{pctText(c.attendance.rate)}</td>
              <td className={NUM}>{pctText(c.homework.rate)}</td>
              <td className={NUM}>{scoreText(c.homework.avg_score)}</td>
              <td className={NUM}>{scoreText(c.review_avg.THAI_DO)}</td>
              <td className={NUM}>{scoreText(c.review_avg.TIEP_THU)}</td>
              <td className={NUM}>{scoreText(c.review_avg.VAN_DUNG)}</td>
              {extras && <td className={TD}>{classTrendText(extras, c.class_id)}</td>}
            </tr>
          ))}
        </TableBox>
      )}
      <p className="text-caption text-fg-muted">
        Chuyên cần tính cả em đi muộn là có mặt; vắng có phép vẫn tính là vắng.
      </p>
    </>
  );
}

// ---------------------------------------------------------------------------
// Tab Học sinh (GV2-07_hoc_sinh): học sinh cần chú ý (migration 739, ngưỡng là tham số Admin đặt).
export function StudentsTab({
  students,
  total,
  extras,
}: {
  students: ReportStudent[];
  total: number;
  extras?: ReportExtras | undefined;
}) {
  const narrow = useMedia(NARROW_TABLE);
  return (
    <>
      {extras && <TopImprovers rows={extras.top_improvers} />}
      {students.length === 0 ? (
        <Empty title="Tháng này không có học sinh cần chú ý" />
      ) : narrow ? (
        <StudentCards students={students} total={total} />
      ) : (
        <TableBox
          title={`Cần chú ý (${total})`}
          head={
            <>
              <th className={TH}>Học sinh</th>
              <th className={TH}>Lý do</th>
              <th className={TH}>
                <span className="sr-only">Việc tiếp</span>
              </th>
            </>
          }
        >
          {students.map((s) => (
            <tr key={`${s.student_id}-${s.class_id}`} className="border-t border-border">
              <td className={TD}>
                {/* UX BC-2: tên em mở Hồ sơ học sinh (như Trang chủ). */}
                <Link
                  to={studentProfilePath(s)}
                  className="font-medium text-link underline-offset-2 hover:underline"
                >
                  {s.full_name}
                </Link>
                <p className="text-caption text-fg-muted">{s.class_code}</p>
              </td>
              <td className={TD}>
                <span className="flex flex-wrap gap-1">
                  {s.attention.map((a) => (
                    <Tag key={a.code} tone="warning" icon="warning">
                      {a.text}
                    </Tag>
                  ))}
                </span>
              </td>
              <td className={`${TD} text-right`}>
                {/* UX BC-2 (khung GV2-07_hoc_sinh): mỗi em cần chú ý có «Nhờ CSKH liên hệ». */}
                <ButtonLink to={askCskhUrl(s.class_id, s.student_id, 'bao-cao')} icon="headset">
                  Nhờ CSKH liên hệ
                </ButtonLink>
              </td>
            </tr>
          ))}
        </TableBox>
      )}
      {students.length > 0 && students.length < total && (
        // UX BC-3: máy chủ trả theo trang; nói rõ đang hiện bao nhiêu em trong số cần chú ý.
        <p className="text-caption text-fg-muted">
          Đang hiện {students.length}/{total} em cần chú ý.
        </p>
      )}
      <p className="text-caption text-fg-muted">
        Ngưỡng «cần chú ý» (vắng liên tiếp, số lần không làm BTVN, mức điểm giảm) là tham số do
        Admin đặt. Giáo viên không thấy thông tin liên hệ phụ huynh.
      </p>
    </>
  );
}

// ---------------------------------------------------------------------------
// Tab Xuất báo cáo (GV2-07_xuat_ph): báo cáo lớp một bản mỗi buổi; theo lớp; buổi chưa xuất.
export function ExportTab({
  summary,
  classes,
  sessions,
  more,
  extras,
}: {
  summary: ReportSummary;
  classes: ReportClass[];
  sessions: ReportSession[];
  more: MoreSessions;
  extras?: ReportExtras | undefined;
}) {
  const narrow = useMedia(NARROW_TABLE);
  const r = summary.class_report;
  const pending = unexportedSessions(sessions);
  return (
    <>
      <Tiles label="Tóm tắt xuất báo cáo">
        <Tile
          label="Báo cáo lớp đã xuất"
          value={`${r.exported}/${r.sessions}`}
          note={`${pctText(r.rate)} buổi Hoàn thành`}
        />
        {r.slips_total !== undefined && r.slips_exported !== undefined && (
          <Tile
            label="Phiếu từng em đã xuất"
            value={`${r.slips_exported}/${r.slips_total}`}
            note={`${pctText(r.slips_total === 0 ? null : (r.slips_exported / r.slips_total) * 100)} số em có mặt`} // allow-number: phần trăm
          />
        )}
        <Tile
          label="Buổi chưa xuất báo cáo lớp"
          value={String(r.sessions - r.exported)}
          note={
            extras
              ? `Hạn xuất: ${extras.class_report.send_due_hours} giờ sau giờ kết thúc`
              : undefined
          }
        />
        {extras ? (
          <Tile
            label="Xuất trễ"
            value={
              extras.class_report.late_avg_hours === null
                ? '—'
                : `${lateAvgText(extras.class_report.late_avg_hours)} giờ`
            }
            note="Trung bình các buổi xuất trễ"
          />
        ) : (
          // UX BC-4: ô dự phòng khi chưa có ô bổ sung ghi kèm mẫu số (số buổi đã xuất).
          <Tile label="Xuất đúng hạn" value={`${r.exported_on_time}/${r.exported}`} />
        )}
      </Tiles>
      {classes.length > 0 &&
        (narrow ? (
          <ExportClassCards classes={classes} />
        ) : (
          <TableBox
            title="Xuất báo cáo lớp và phiếu theo lớp"
            head={
              <>
                <th className={TH}>Lớp</th>
                <th className={`${TH} text-right`}>Báo cáo lớp đã xuất</th>
                <th className={`${TH} text-right`}>Phiếu từng em đã xuất</th>
                <th className={TH}>Tình trạng</th>
              </>
            }
          >
            {classes.map((c) => (
              <tr key={c.class_id} className="border-t border-border">
                <td className={TD}>{c.class_code}</td>
                <td className={NUM}>
                  {c.class_report.exported}/{c.class_report.sessions}
                </td>
                <td className={NUM}>{slipsText(c.class_report)}</td>
                <td className={TD}>
                  <ExportStatus report={c.class_report} />
                </td>
              </tr>
            ))}
          </TableBox>
        ))}
      {pending.length > 0 &&
        (narrow ? (
          <PendingExportCards rows={pending} extras={extras} />
        ) : (
          <TableBox
            title="Buổi chưa xuất báo cáo lớp"
            head={
              <>
                <th className={TH}>Ngày</th>
                <th className={TH}>Buổi</th>
                <th className={TH}>Nhãn</th>
                {extras && <th className={TH}>Hạn xuất</th>}
                <th className={TH}>
                  <span className="sr-only">Mở</span>
                </th>
              </>
            }
          >
            {pending.map((s) => (
              <tr key={s.session_id} className="border-t border-border">
                <td className={TD}>{dayText(s.session_date)}</td>
                <td className={TD}>{sessionText(s)}</td>
                <td className={TD}>
                  <Tag tone="warning" icon="warning">
                    Chưa xuất báo cáo lớp
                  </Tag>
                </td>
                {extras && <td className={TD}>{sendDueText(extras, s.session_id)}</td>}
                <td className={TD}>
                  <Link
                    to={openSession(s.session_id)}
                    className="focus-ring text-link hover:underline"
                  >
                    Mở và xuất
                  </Link>
                </td>
              </tr>
            ))}
          </TableBox>
        ))}
      <More more={more} />
      <p className="text-caption text-fg-muted">
        Giáo viên là người xuất báo cáo lớp và phiếu từng em. Hệ thống chỉ ghi nhận việc xuất, không
        theo dõi bước tiếp theo.
      </p>
    </>
  );
}
