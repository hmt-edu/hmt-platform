// GV2-05 Chi tiết lớp trên điện thoại (ảnh GV2-05_dt_tab_hoc_sinh, _btvn, _nhan_xet): mỗi em một thẻ «số thứ tự  tên», số liệu hai cột,
// nhãn trạng thái và cảnh báo xếp dưới (không có thì không hiện), nút cuối thẻ nếu có. Máy tính dùng bảng.
import { GvAvatar } from '../../ui/GvAvatar';
import type { ReactNode } from 'react';
import { Skeleton } from '../../ui/Data';
import type { StudentRow } from './classStudentsLogic';

export function ClassStudentCards({
  label,
  rows,
  loading,
  fields,
  extra,
}: {
  label: string;
  rows: StudentRow[];
  loading: boolean;
  fields: (s: StudentRow) => [string, ReactNode][];
  /** Nhãn, cảnh báo, nút ở cuối thẻ. */
  extra?: (s: StudentRow) => ReactNode;
}) {
  if (loading)
    return (
      <div aria-busy className="rounded-card border border-border bg-surface p-3">
        <Skeleton className="mb-2 w-1/2" />
        <Skeleton className="w-3/4" />
      </div>
    );
  return (
    <ul aria-label={label} className="flex flex-col gap-2">
      {rows.map((s) => (
        <li
          key={s.student_id}
          className="flex flex-col gap-2 rounded-card border border-border bg-surface p-3"
        >
          <p className="flex items-center gap-2">
            <GvAvatar name={s.full_name} size="sm" />
            <span className="tabular text-fg-muted">{s.no}</span>
            <span className="font-semibold">{s.full_name}</span>
          </p>
          <dl className="grid grid-cols-2 gap-x-3 gap-y-2">
            {fields(s).map(([name, value]) => (
              <div key={name} className="min-w-0">
                <dt className="text-caption text-fg-muted">{name}</dt>
                <dd className="tabular font-semibold">{value}</dd>
              </div>
            ))}
          </dl>
          {extra?.(s)}
        </li>
      ))}
    </ul>
  );
}
