// Thành phần riêng cổng Giáo viên (/gv): tab dạng viên thuốc (tab đang chọn nền cam đặc), dựng theo artifact «Trải nghiệm luồng»
// (anh giao 09:23 14/12; Chat chốt 11:12 phương án thành phần GvXxx). Cùng cách dùng với Tabs chung của CRM (giữ nguyên, không đổi).
import * as RadixTabs from '@radix-ui/react-tabs';
import { cn } from './cn';
import { type TabItem } from './Overlays';

export function GvPillTabs({
  label,
  items,
  value,
  onChange,
  soft = false,
}: {
  label: string;
  items: TabItem[];
  value: string;
  onChange: (value: string) => void;
  /** Tab đang chọn nền cam NHẠT (artifact Lớp chi tiết) thay vì cam đặc. */
  soft?: boolean;
}) {
  return (
    <RadixTabs.Root value={value} onValueChange={onChange} className="flex flex-1 flex-col gap-3">
      <RadixTabs.List aria-label={label} className="flex gap-2 overflow-x-auto py-1">
        {items.map((item) => (
          <RadixTabs.Trigger
            key={item.value}
            value={item.value}
            className={cn(
              'focus-ring tap inline-flex h-control items-center gap-2 rounded-full border border-border bg-surface px-4 text-body font-medium whitespace-nowrap text-fg-label data-[state=active]:font-semibold',
              soft
                ? 'data-[state=active]:border-brand-200 data-[state=active]:bg-brand-50 data-[state=active]:text-brand-800'
                : 'data-[state=active]:border-brand-600 data-[state=active]:bg-brand-600 data-[state=active]:text-on-solid',
            )}
          >
            {item.label}
            {item.count !== undefined && (
              <span className="tabular rounded-full bg-surface-subtle px-1.5 text-caption text-fg">
                {item.count}
              </span>
            )}
          </RadixTabs.Trigger>
        ))}
      </RadixTabs.List>
      {items.map((item) => (
        <RadixTabs.Content
          key={item.value}
          value={item.value}
          className="flex flex-1 flex-col focus:outline-none"
        >
          {item.content}
        </RadixTabs.Content>
      ))}
    </RadixTabs.Root>
  );
}
