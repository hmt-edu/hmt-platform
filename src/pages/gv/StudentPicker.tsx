// Thanh chọn em của màn Nhận xét từng em (Chat chốt 08/12 23:50, thay dải nút tên học sinh): «‹ Em trước» · ô «Em 3/15 · Tên ▾» ·
// «Em sau ›», dính đầu khi cuộn. Ô chọn mở danh sách có ô tìm theo tên, mỗi dòng một chấm trạng thái (xong, còn thiếu, vắng) và nút
// «Sang em chưa xong kế tiếp».
import { useState } from 'react';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Popover } from '../../ui/Overlays';
import { matchesSearch } from './scheduleListLogic';
import { nextUnfinished, type PickStatus } from './studentPick';

const STATUS_TEXT: Record<PickStatus, string> = {
  done: 'Xong',
  missing: 'Còn thiếu',
  absent: 'Vắng hoặc chưa điểm danh',
};
const DOT: Record<PickStatus, string> = {
  done: 'bg-success-solid',
  missing: 'bg-warning-solid',
  absent: 'bg-border-strong',
};

export function StudentPicker<S extends { student_id: string; full_name: string }>({
  students,
  index,
  onSelect,
  statusOf,
}: {
  students: S[];
  index: number;
  onSelect: (index: number) => void;
  statusOf: (student: S) => PickStatus;
}) {
  const [open, setOpen] = useState(false);
  const [search, setSearch] = useState('');
  const statuses = students.map(statusOf);
  const current = students[index];
  const next = nextUnfinished(statuses, index);
  const pick = (i: number) => {
    onSelect(i);
    setOpen(false);
    setSearch('');
  };
  return (
    <nav
      aria-label="Chọn học sinh"
      className="sticky top-topbar z-[4] -mx-4 flex flex-wrap items-center gap-2 border-b border-border bg-canvas px-4 py-2"
    >
      <Button size="sm" disabled={index === 0} onClick={() => onSelect(index - 1)}>
        ‹ Em trước
      </Button>
      <Popover
        open={open}
        onOpenChange={setOpen}
        label="Danh sách học sinh"
        className="flex w-80 flex-col gap-2"
        trigger={
          <Button size="sm" aria-haspopup="dialog" className="min-w-0">
            <span className="truncate">
              Em {index + 1}/{students.length} · {current?.full_name ?? ''} ▾
            </span>
          </Button>
        }
      >
        <input
          type="search"
          aria-label="Tìm em theo tên"
          placeholder="Tìm em theo tên"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          className="focus-ring h-control min-h-target w-full rounded-control border border-border-strong bg-surface px-3 text-body placeholder:text-fg-muted focus-visible:border-focus"
        />
        <ul className="flex max-h-72 flex-col overflow-y-auto">
          {students.map((s, i) =>
            matchesSearch(s.full_name, search) ? (
              <li key={s.student_id}>
                <button
                  type="button"
                  aria-current={i === index ? 'true' : undefined}
                  onClick={() => pick(i)}
                  className={cn(
                    'focus-ring flex min-h-target w-full items-center gap-2 rounded-control px-2 text-left text-body hover:bg-surface-subtle',
                    i === index && 'bg-selected font-semibold text-on-selected',
                  )}
                >
                  <span
                    aria-hidden="true"
                    className={cn('size-2.5 shrink-0 rounded-full', DOT[statuses[i] ?? 'absent'])}
                  />
                  <span className="min-w-0 flex-1 truncate">
                    {i + 1}. {s.full_name}
                  </span>
                  <span className="text-caption text-fg-muted">
                    {STATUS_TEXT[statuses[i] ?? 'absent']}
                  </span>
                </button>
              </li>
            ) : null,
          )}
        </ul>
        <Button size="sm" disabled={next === null} onClick={() => next !== null && pick(next)}>
          Sang em chưa xong kế tiếp
        </Button>
      </Popover>
      <Button size="sm" disabled={index >= students.length - 1} onClick={() => onSelect(index + 1)}>
        Em sau ›
      </Button>
    </nav>
  );
}
