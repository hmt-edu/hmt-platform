// Time Table theo thứ, dùng chung cho LOP-02 bản ghi lớp (chỉ đọc) và LOP-03 tạo, sửa lớp (ô sửa trong dòng): hàng tab Thứ 2 … Chủ nhật kèm số khung,
// mỗi tab một bảng cùng cột. Anh Trường chốt 28/11/2026: màn tạo, sửa giống bản ghi (thay 7 khối xếp dọc ở khung LOP03_*).
import type { ReactNode } from 'react';
import { LineTable, type LineColumn } from '../../ui/LineTable';
import { Tabs } from '../../ui/Overlays';
import { NO_TIME_TABLE_TEXT, WEEKDAY_LABEL } from './classLabels';

const WEEKDAYS = [1, 2, 3, 4, 5, 6, 7];

export type TimeTableCells<Row> = Record<
  'time' | 'teacher' | 'assistant' | 'room' | 'repeat' | 'first',
  (row: Row) => ReactNode
>;

const HEADERS: { key: keyof TimeTableCells<unknown>; header: string }[] = [
  { key: 'time', header: 'Giờ' },
  { key: 'teacher', header: 'Giáo viên' },
  { key: 'assistant', header: 'Trợ giảng' },
  { key: 'room', header: 'Phòng' },
  { key: 'repeat', header: 'Cách lặp' },
  { key: 'first', header: 'Buổi đầu tiên' },
];

export function ClassTimeTable<Row extends { weekday: number }>({
  rows,
  day,
  onDayChange,
  rowKey,
  cells,
  action,
  below,
  errorCount,
  footer,
}: {
  rows: Row[];
  day: string;
  onDayChange: (day: string) => void;
  rowKey: (row: Row) => string;
  cells: TimeTableCells<Row>;
  /** Cột nút cuối dòng (xoá dòng) khi đang sửa. */
  action?: ((row: Row) => ReactNode) | undefined;
  /** Hàng phụ dưới dòng: lỗi, cảnh báo. */
  below?: ((row: Row) => ReactNode) | undefined;
  /** Số dòng lỗi của một thứ, ghi ngay trên tab để không bị khuất. */
  errorCount?: ((weekday: number) => number) | undefined;
  /** Dưới bảng của thứ đang chọn (nút thêm khung giờ). */
  footer?: ((weekday: number) => ReactNode) | undefined;
}) {
  const columns: LineColumn<Row>[] = HEADERS.map((h) => ({
    key: h.key,
    header: h.header,
    cell: cells[h.key],
  }));
  if (action) columns.push({ key: 'action', header: '', headerSrOnly: 'Xoá', cell: action });

  // Soi UX Đào tạo vòng 2 dòng 141: bảng chỉ đọc của lớp chưa có khung giờ nào: một câu chung, không «Thứ 2 không có khung giờ».
  if (rows.length === 0 && !action && !footer) {
    return <p className="py-2 text-fg-muted">{NO_TIME_TABLE_TEXT}</p>;
  }
  // Soi UX Đào tạo vòng 2 dòng 148: màn xem gộp mọi khung giờ vào một bảng (cột Thứ), không phải bấm từng thẻ thứ; thẻ thứ chỉ ở màn sửa.
  if (!action && !footer) {
    const sorted = [...rows].sort((a, b) => a.weekday - b.weekday);
    // Soát khổ 1280 (Chat 13:19 25/12, kho-1280-1440.csv dòng LOP-02): 7 cột rộng 624px trong cột trái 543px, «Buổi đầu tiên»
    // khuất sau cuộn ngang. Bảng xem cho chữ xuống dòng vừa khung (Giáo viên, Cách lặp, Buổi đầu tiên); Thứ và Giờ giữ một dòng.
    const keepLine =
      (cell: LineColumn<Row>['cell']): LineColumn<Row>['cell'] =>
      (row, index) => <span className="whitespace-nowrap">{cell(row, index)}</span>;
    return (
      <div className="w-full min-w-0">
        <LineTable
          caption="Khung giờ của lớp"
          rows={sorted}
          rowKey={rowKey}
          columns={[
            {
              key: 'weekday',
              header: 'Thứ',
              cell: keepLine((r) => WEEKDAY_LABEL[r.weekday] ?? ''),
            },
            ...columns.map((c) => (c.key === 'time' ? { ...c, cell: keepLine(c.cell) } : c)),
          ]}
          below={below}
          wrap
          scrollFocusable
        />
      </div>
    );
  }
  return (
    <Tabs
      label="Time Table theo thứ"
      value={day}
      onChange={onDayChange}
      items={WEEKDAYS.map((weekday) => {
        const name = WEEKDAY_LABEL[weekday] ?? '';
        const own = rows.filter((x) => x.weekday === weekday);
        const bad = errorCount?.(weekday) ?? 0;
        return {
          value: String(weekday),
          label: bad > 0 ? `${name} · ${bad} lỗi` : name,
          count: own.length > 0 ? own.length : undefined,
          content: (
            <div className="flex flex-col items-start gap-2">
              {own.length === 0 ? (
                <p className="py-2 text-fg-muted">{name} không có khung giờ.</p>
              ) : (
                <div className="w-full min-w-0">
                  <LineTable
                    caption={`Khung giờ ${name}`}
                    rows={own}
                    rowKey={rowKey}
                    columns={columns}
                    below={below}
                    // Bảng chỉ đọc không có ô nào bấm được: vùng cuộn phải nhận bàn phím.
                    scrollFocusable={!action}
                  />
                </div>
              )}
              {footer?.(weekday)}
            </div>
          ),
        };
      })}
    />
  );
}
