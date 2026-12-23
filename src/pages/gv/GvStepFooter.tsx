// Thanh chân các màn bước của buổi (artifact S05, S07, S08, S09; RS-1416 «lỗi lặp (4)», Chat 19:22 14/12): «Về buổi dạy» bên trái,
// bên phải trạng thái lưu («Đã lưu hh:mm»), «Lưu nháp» và nút cam «Đánh dấu đã xong» mở hộp «Kiểm và hoàn tất buổi» (GV09).
// Chỉ giao diện: «Lưu nháp» gọi cơ chế tự lưu có sẵn; «Đánh dấu đã xong» không đổi tình trạng buổi (R-GV-08, hệ thống tự chuyển Hoàn thành).
import { useState, type ReactNode } from 'react';
import { Button, ButtonLink } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import { DropdownMenu, type MenuItem } from '../../ui/Overlays';
import { StickyActionBar } from '../../ui/StickyActionBar';
import { AutoSaveStatusView } from './AutoSaveStatusView';
import { BackToSessionButton } from './BackToSessionButton';
import { CompleteDialog } from './CompleteDialog';
import { STEP_FOOTER } from './panelClass';
import { useSessionOverview } from './useSessionContent';
import type { AutoSaveStatus } from './useAutoSave';

export function GvStepFooter({
  sessionId,
  status,
  flush,
  unsaved,
  hint,
  extra,
  canComplete,
  middle,
  showStatus = true,
  prevPath,
  menu,
  start,
  blocked,
  showBack = true,
  showDraft = true,
  prevAtEnd = false,
  backAtEnd = false,
  autoLabel = false,
  unsavedNote,
}: {
  sessionId: string;
  status: AutoSaveStatus;
  /** Lưu ngay phần tự lưu đang chờ (cơ chế có sẵn); false khi lưu lỗi. */
  flush: () => Promise<boolean>;
  /** Còn thay đổi chưa lưu: hộp «Kiểm và hoàn tất» tính theo bản đã lưu. */
  unsaved: boolean;
  /** Câu nhắc bên trái nút (ví dụ «Cần nhận xét đủ cả lớp mới đi tiếp»). */
  hint?: string | undefined;
  /** Nút phụ cạnh câu nhắc (ví dụ «Xem mô tả tiêu chí»). */
  extra?: ReactNode | undefined;
  /** Buổi còn Chốt lịch và người này chấm được. */
  canComplete: boolean;
  /** Nội dung chen giữa (điện thoại: «Em sau ›»). */
  middle?: ReactNode | undefined;
  /** Tắt khi màn đã báo lỗi lưu ở chỗ khác (tránh hai báo lỗi). */
  showStatus?: boolean;
  /** Đoạn đường dẫn của bước trước (ví dụ «noi-dung»); có thì chân có «Quay lại» sang bước đó (artifact S07, không dấu ‹, Ra soát 01:12 16/12). */
  prevPath?: string;
  /** Mục của phần ⌄ dính bên phải «Đánh dấu đã xong» (artifact S08 vẽ dấu ⌄; Chat 03:24 15/12: hai mục xuất của buổi kiểm tra). */
  menu?: MenuItem[] | undefined;
  /** Nút đứng đầu bên trái chân (ví dụ «↺ Làm lại» ở S07, Chat 03:47 15/12). */
  start?: ReactNode | undefined;
  /** Lý do không cho đánh dấu xong (buổi không còn em nào, anh chốt 09:47 15/12): nút mờ, không mở hộp hoàn tất, rê chuột đọc lý do. */
  blocked?: string | undefined;
  /** Artifact S07 (Ra soát 11:58 15/12): chân không có «‹ Về buổi dạy» và «Lưu nháp» (đã tự lưu). */
  showBack?: boolean;
  showDraft?: boolean;
  /** Artifact S07: «Quay lại» đứng ngay trước «Đánh dấu đã xong» bên phải, không ở nhóm trái. */
  prevAtEnd?: boolean;
  /** Artifact S09 (Ra soát 01:13 16/12): «Về Buổi dạy» (không dấu ‹) đứng bên phải, trước «Đánh dấu đã xong». */
  backAtEnd?: boolean;
  /** Artifact S09: trạng thái lưu ghi «Đã lưu tự động ✓». */
  autoLabel?: boolean;
  /** Còn ô nhập sai chưa lưu: hiện thay chữ «Đã lưu tự động». */
  unsavedNote?: string | undefined;
}) {
  const overview = useSessionOverview(sessionId).data;
  const [open, setOpen] = useState(false);
  const marking = overview?.status_code === 'DA_CHOT';
  const back = showBack && (
    <BackToSessionButton
      sessionId={sessionId}
      flush={flush}
      canComplete={canComplete}
      {...(backAtEnd ? { label: 'Về Buổi dạy' } : {})}
    />
  );
  const prev = prevPath && (
    <ButtonLink to={`/gv/buoi/${sessionId}/${prevPath}`} variant="secondary">
      Quay lại
    </ButtonLink>
  );
  return (
    // Từ 1280px: chân luôn MỘT dòng, nút «Về buổi dạy» bám đáy (RS-511 L11). Sau thang chữ #1393, S07 có thêm «↺ Làm lại» và
    // «Xem mô tả tiêu chí» nên tràn 1440px; câu nhắc tự rút gọn (rê chuột đọc đủ). 1024–1279px (thanh trái 240px) vẫn xuống dòng,
    // không ép một dòng kẻo tràn ngang (Ra soát 05:30 15/12).
    <StickyActionBar className={cn(STEP_FOOTER, 'xl:flex-nowrap')}>
      <div className="mr-auto flex shrink-0 flex-wrap items-center gap-3">
        {start}
        {prevPath && !prevAtEnd && prev}
        {!backAtEnd && back}
        {middle}
      </div>
      {hint && (
        <span title={hint} className="min-w-0 truncate text-caption text-fg-muted">
          {hint}
        </span>
      )}
      {extra}
      {/* Giữ «Đang lưu… / Đã lưu hh:mm / Chưa lưu được · Thử lại» (nhiều bài e2e và báo lỗi dựa vào đây). */}
      {showStatus && (
        <AutoSaveStatusView
          status={status}
          onRetry={() => void flush()}
          autoLabel={autoLabel}
          unsavedNote={unsavedNote}
        />
      )}
      {showDraft && (
        <Button loading={status.state === 'saving'} onClick={() => void flush()}>
          Lưu nháp
        </Button>
      )}
      {prevAtEnd && prev}
      {backAtEnd && back}
      {marking && overview && (
        <>
          <span className="inline-flex">
            <Button
              variant="primary"
              icon="check"
              aria-disabled={blocked ? 'true' : undefined}
              title={blocked}
              className={cn(menu && 'rounded-r-none', blocked && 'cursor-not-allowed opacity-45')}
              onClick={() => !blocked && setOpen(true)}
            >
              Đánh dấu đã xong
            </Button>
            {menu && (
              <DropdownMenu
                items={menu}
                trigger={
                  <Button
                    variant="primary"
                    aria-label="Thêm thao tác"
                    className="rounded-l-none border-l-on-action/40 px-2"
                  >
                    <Icon name="chevronDown" size={16} />
                  </Button>
                }
              />
            )}
          </span>
          <CompleteDialog
            overview={overview}
            unsaved={unsaved}
            // Nút giáo viên tự bấm đòi đủ mọi bước, kể cả BTVN cả lớp, KHÔNG theo tham số session_done_requires_review
            // (anh Trường 00:17, Chat 02:00 16/12). Buổi TỰ Hoàn thành (R-GIO-06) vẫn theo tham số ở máy chủ.
            requiresReview={null}
            open={open}
            onOpenChange={setOpen}
          />
        </>
      )}
    </StickyActionBar>
  );
}
