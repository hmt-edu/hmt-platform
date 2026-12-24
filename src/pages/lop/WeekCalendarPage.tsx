// LOP-08 Lịch tuần cơ sở (khuôn K05): mọi buổi trong tuần theo phòng hoặc theo giáo viên; lịch chỉ đánh dấu trùng phòng, trùng giáo viên để xem lại; chặn nằm ở lúc lưu buổi (luật phòng mig 1082, R-LOP-08)
// (R-LOP-08); hai lớp cùng nhóm cùng màu viền (R-LOP-14). Dữ liệu một lần gọi app.week_sessions cho cả tuần.
import { useMemo, useState } from 'react';
import { FromLink } from '../../layout/FromLink';
import { ListForbidden } from '../../list/ListForbidden';
import { listForbiddenOf } from '../../list/forbiddenSpec';
import { Button } from '../../ui/Button';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { errorOf } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { vnDayBounds } from '../../lib/vnDay';
import { useAccess } from '../../nav/AccessContext';
import { Tag } from '../../ui/Data';
import { WEEKDAY_LABEL, timeText } from './classLabels';
import {
  addDays,
  buildRows,
  clashCount,
  groupColor,
  weekDays,
  weekStart,
  unassignedNotice,
  type GroupBy,
} from './weekLogic';
import type { WeekSession } from './classTypes';
import { Icon } from '../../ui/icons';
import { useWeekSessions } from './useClassData';

/** Hàng «Chưa có…» mở ra: mỗi ngày hiện tối đa bấy nhiêu buổi rồi «+N buổi nữa» (khung SOI2_BUOI04_lich_tuan_mo_hang). */
const UNASSIGNED_SHOWN = 4; // allow-number: số thẻ mỗi ô theo khung đã duyệt

/** Mã lớp dài: cho phép xuống dòng ngay sau mỗi dấu «-» thay vì giữa chữ. */
function codeBreaks(code: string) {
  return code.split('-').map((part, i, all) => (
    <span key={i}>
      {part}
      {i < all.length - 1 && (
        <>
          -<wbr />
        </>
      )}
    </span>
  ));
}

export function WeekCalendarPage() {
  const access = useAccess();
  const today = vnDayBounds().dateKey;
  const [start, setStart] = useState(() => weekStart(today));
  const [by, setBy] = useState<GroupBy>('ROOM');
  const branches = access.viewableBranches;
  // Soi UX Đào tạo vòng 2 dòng 146 (Chat 11:41): cơ sở của lịch theo ô «Cơ sở đang xem» ở thanh trên; thanh trên là Tất cả thì lấy cơ sở
  // mặc định; chọn ở đây thì đổi luôn thanh trên (một nguồn, không lệch nhau).
  const branchId = access.selectedBranch !== 'all' ? access.selectedBranch : access.defaultBranchId;
  const days = useMemo(() => weekDays(start), [start]);
  const query = useWeekSessions(branchId, days[0] ?? start, days[6] ?? start);
  const sessions = useMemo(() => query.data ?? [], [query.data]);
  const rows = useMemo(() => buildRows(sessions, days, by), [sessions, days, by]);
  const clashes = clashCount(sessions);
  const notice = unassignedNotice(sessions, by);
  // Soi UX dòng 146 (khung SOI2_BUOI04): hàng «Chưa có…» thu gọn thành số buổi theo ngày, bấm mới mở; ô mở đủ khi bấm «+N buổi nữa».
  const [unassignedOpen, setUnassignedOpen] = useState(false);
  const [fullCells, setFullCells] = useState<Set<string>>(() => new Set());

  if (query.isError) {
    // Khung LOP08_quyen: thiếu quyền thì nói rõ là không có quyền, không mời «Thử lại».
    const forbidden = listForbiddenOf(query.error, 'lịch tuần cơ sở', 'Đào tạo');
    if (forbidden) return <ListForbidden {...forbidden} />;
    return (
      <StateView
        kind="error"
        title="Không tải được lịch tuần"
        actions={<Button onClick={() => void query.refetch()}>Thử lại</Button>}
      >
        {errorOf(query.error).message}
      </StateView>
    );
  }

  return (
    <div className="flex flex-col gap-3 p-4">
      <header className="flex flex-wrap items-center gap-3">
        <h1 className="text-h3">Lịch tuần cơ sở</h1>
        <div className="flex items-center gap-2">
          <Button onClick={() => setStart(addDays(start, -7))}>Tuần trước</Button>
          <Button onClick={() => setStart(weekStart(today))}>Tuần này</Button>
          <Button onClick={() => setStart(addDays(start, 7))}>Tuần sau</Button>
        </div>
        <span className="text-caption text-fg-muted">
          {formatDate(days[0] ?? start)} – {formatDate(days[6] ?? start)}
        </span>
        <div className="ml-auto flex flex-wrap items-center gap-2">
          {branches.length > 1 && (
            <select
              aria-label="Cơ sở"
              className="h-control rounded-control border border-border bg-surface px-2"
              value={branchId ?? ''}
              onChange={(e) => access.setSelectedBranch(e.target.value)}
            >
              {branches.map((b) => (
                <option key={b.id} value={b.id}>
                  {b.code} {b.name}
                </option>
              ))}
            </select>
          )}
          <div role="group" aria-label="Xem theo" className="flex gap-1">
            <Button
              variant={by === 'ROOM' ? 'primary' : 'secondary'}
              aria-pressed={by === 'ROOM'}
              onClick={() => setBy('ROOM')}
            >
              Theo phòng
            </Button>
            <Button
              variant={by === 'TEACHER' ? 'primary' : 'secondary'}
              aria-pressed={by === 'TEACHER'}
              onClick={() => setBy('TEACHER')}
            >
              Theo giáo viên
            </Button>
          </div>
        </div>
      </header>

      <ul
        className="flex flex-wrap gap-x-4 gap-y-1 text-caption text-fg-muted"
        aria-label="Chú giải"
      >
        <li>Cùng nhóm: cùng màu viền</li>
        <li>Luân phiên: không báo trùng giáo viên</li>
        <li>Cảnh báo trùng phòng hoặc giáo viên</li>
      </ul>

      {notice && <Alert tone="warning">{notice}</Alert>}

      {clashes > 0 && (
        <Alert tone="warning" title={`${clashes} buổi trùng phòng hoặc giáo viên`}>
          Lịch chỉ đánh dấu để xem lại. Lưu buổi mới hoặc đổi buổi mà sai luật phòng học hay trùng
          giờ giáo viên thì bị chặn. Lớp luân phiên cùng nhóm không báo trùng giáo viên.
        </Alert>
      )}

      {query.isPending ? (
        <div className="flex min-h-40 items-center justify-center">
          <Spinner />
        </div>
      ) : rows.length === 0 ? (
        <StateView kind="empty" title="Không có buổi nào trong tuần này" headingLevel={2}>
          Đổi tuần hoặc cơ sở để xem tiếp.
        </StateView>
      ) : (
        <div className="overflow-x-auto">
          <table className="w-full min-w-[56rem] border-collapse text-body" aria-label="Lịch tuần">
            <thead>
              <tr>
                <th className="w-40 border-b border-border p-2 text-left">
                  {by === 'ROOM' ? 'Phòng' : 'Giáo viên'}
                </th>
                {days.map((d, i) => (
                  <th key={d} className="border-b border-border p-2 text-left">
                    {WEEKDAY_LABEL[i + 1]}{' '}
                    <span className="text-caption font-normal text-fg-muted">{formatDate(d)}</span>
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {rows.map((row) => {
                const collapsed = row.unassigned && !unassignedOpen;
                const total = row.cells.reduce((n, c) => n + c.length, 0);
                return (
                  <tr
                    key={row.label}
                    className={row.unassigned ? 'bg-warning-subtle align-top' : 'align-top'}
                  >
                    <th scope="row" className="border-b border-border p-2 text-left font-medium">
                      {row.unassigned ? (
                        <button
                          type="button"
                          aria-expanded={unassignedOpen}
                          onClick={() => setUnassignedOpen((o) => !o)}
                          className="focus-ring flex items-start gap-1 rounded-control text-left"
                        >
                          <Icon
                            name={unassignedOpen ? 'chevronDown' : 'chevronRight'}
                            size={16}
                            className="mt-0.5 shrink-0"
                          />
                          <span>
                            {row.label}
                            <span className="block text-caption font-normal">{total} buổi</span>
                          </span>
                        </button>
                      ) : (
                        row.label
                      )}
                    </th>
                    {row.cells.map((cell, i) => {
                      const key = `${row.label}|${days[i] ?? i}`;
                      if (collapsed)
                        return (
                          <td
                            key={days[i]}
                            className="border-b border-border p-2 text-caption font-semibold"
                          >
                            {cell.length > 0 ? `${cell.length} buổi` : ''}
                          </td>
                        );
                      const shown: WeekSession[] =
                        row.unassigned && !fullCells.has(key)
                          ? cell.slice(0, UNASSIGNED_SHOWN)
                          : cell;
                      return (
                        <td key={days[i]} className="border-b border-border p-1">
                          <ul className="flex flex-col gap-1">
                            {shown.map((s) => (
                              <li
                                key={s.session_id}
                                className="rounded-control border border-border bg-surface p-1.5"
                                style={{ borderLeft: `4px solid ${groupColor(s.group_id)}` }}
                              >
                                {/* Soi UX Đào tạo vòng 2 dòng 147: thẻ mở chi tiết buổi (từ buổi có lối sang lớp); mã lớp ngắt ở dấu «-». */}
                                <FromLink
                                  to={`/crm/buoi-hoc/${s.session_id}`}
                                  className="font-medium text-link hover:underline"
                                >
                                  {codeBreaks(s.class_code)}
                                </FromLink>
                                <div className="text-caption text-fg-muted">
                                  {timeText(s.start_time)}–{timeText(s.end_time)}
                                  {by === 'ROOM'
                                    ? s.teacher_name
                                      ? ` · ${s.teacher_name}`
                                      : ''
                                    : s.room_name
                                      ? ` · ${s.room_name}`
                                      : ''}
                                </div>
                                {(s.room_clash || s.teacher_clash) && (
                                  <Tag tone="warning">
                                    {s.room_clash ? 'Trùng phòng' : 'Trùng giáo viên'}
                                  </Tag>
                                )}
                              </li>
                            ))}
                          </ul>
                          {shown.length < cell.length && (
                            <Button
                              variant="text"
                              onClick={() => setFullCells((prev) => new Set(prev).add(key))}
                            >
                              +{cell.length - shown.length} buổi nữa
                            </Button>
                          )}
                        </td>
                      );
                    })}
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}
