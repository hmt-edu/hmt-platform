import { useEffect } from 'react';
import { isRouteErrorResponse, useRouteError } from 'react-router';
import { useAuth } from '../../lib/auth/authContext';
import { homePortal } from '../../lib/auth/claims';
import { HmtError } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { StateView } from '../../ui/Feedback';
import {
  assetUrls,
  isChunkLoadError,
  reloadOnStaleChunk,
  repairBrokenAssets,
} from '../../app/chunkReload';

function homePath(claims: ReturnType<typeof useAuth>['claims']): string {
  const home = claims ? homePortal(claims) : null;
  return home ? `/${home}` : '/dang-nhap';
}

/** CHUNG-16 · Không có quyền truy cập: báo rõ, không lộ dữ liệu. */
export function ForbiddenView({ what }: { what?: string }) {
  const { claims } = useAuth();
  return (
    <StateView
      kind="forbidden"
      title="Bạn không có quyền xem trang này"
      actions={
        <ButtonLink to={homePath(claims)} variant="primary">
          Về trang chủ
        </ButtonLink>
      }
    >
      {what ? `${what} nằm ngoài quyền của tài khoản này. ` : ''}
      Cần dùng thì liên hệ quản trị viên để được cấp quyền.
    </StateView>
  );
}

/** CHUNG-24 · Phân hệ chưa bật ở cơ sở này (công tắc tính năng). */
export function FeatureOffView() {
  const { claims } = useAuth();
  return (
    <StateView
      kind="feature-off"
      title="Phân hệ chưa bật ở cơ sở này"
      actions={
        <ButtonLink to={homePath(claims)} variant="primary">
          Về trang chủ
        </ButtonLink>
      }
    >
      Phân hệ này đang tắt cho cơ sở bạn đang xem. Quản trị viên bật trong Công tắc tính năng khi cơ
      sở sẵn sàng dùng.
    </StateView>
  );
}

/** CHUNG-17 · Không tìm thấy trang. */
export function NotFoundView() {
  const { claims } = useAuth();
  return (
    <StateView
      kind="not-found"
      title="Không tìm thấy trang"
      actions={
        <ButtonLink to={homePath(claims)} variant="primary">
          Về trang chủ
        </ButtonLink>
      }
    >
      Đường dẫn sai hoặc bản ghi không còn. Kiểm tra lại đường dẫn.
    </StateView>
  );
}

const HTTP_NOT_FOUND = 404; // allow-number: mã HTTP "không tìm thấy", không phải số nghiệp vụ

const DETAIL_MAX_LENGTH = 200; // allow-number: cắt câu lỗi kỹ thuật cho gọn khung, không phải số nghiệp vụ

/** Mã lỗi hiện trên khung: câu của HMT, mã HTTP, hoặc tên và câu của lỗi thật để báo lại được. */
function errorDetail(error: unknown): string {
  if (isRouteErrorResponse(error)) return `HTTP ${error.status}`;
  if (error instanceof HmtError) return error.message;
  const text = error instanceof Error ? `${error.name}: ${error.message}` : String(error);
  return text.slice(0, DETAIL_MAX_LENGTH);
}

// Chờ vài giây rồi mới tự tải lại khi lỗi tải tệp màn: lúc bản mới đang lan trên Cloudflare, tải lại ngay thường gặp lại đúng lỗi đó
// (Soi UX 23/12: mở Đơn hàng lúc staging đang lên bản, tự tải lại vẫn lỗi, bấm Thử lại vài giây sau mới vào được).
const CHUNK_RELOAD_DELAY_MS = 3_000; // allow-number: thời gian chờ kỹ thuật trước khi tải lại, không phải số nghiệp vụ

function reloadPage(error: unknown) {
  // Lỗi tải tệp màn: chữa tệp hỏng trong bộ nhớ đệm trước, không thì tải lại vẫn lấy bản hỏng (Ra soát 15:39 22/12).
  const repair = isChunkLoadError(error)
    ? repairBrokenAssets(assetUrls(error))
    : Promise.resolve(0);
  void repair.finally(() => window.location.reload());
}

/**
 * Lỗi tải tệp màn ngay sau khi đưa bản mới lên (bản chính sẽ gặp sau mỗi lần deploy): câu dễ hiểu và nút Tải lại, không hiện
 * câu lỗi kỹ thuật «Failed to fetch dynamically imported module…» (vết lỗi vẫn ghi ở Console).
 */
function UpdatedVersionView({ error }: { error: unknown }) {
  return (
    <StateView
      kind="error"
      title="Hệ thống vừa cập nhật"
      actions={
        <>
          <Button variant="primary" onClick={() => reloadPage(error)}>
            Tải lại
          </Button>
          <ButtonLink to="/">Về trang chủ</ButtonLink>
        </>
      }
    >
      Trang đang mở là bản cũ hoặc bản mới chưa tải xong. Bấm Tải lại sau vài giây; nếu vẫn thấy
      trang này, báo quản trị viên.
    </StateView>
  );
}

/** CHUNG-17 · Lỗi hệ thống: thông báo dễ hiểu, kèm mã lỗi để báo IT. */
export function RouteErrorPage({
  reload,
  reloadDelayMs = CHUNK_RELOAD_DELAY_MS,
}: { reload?: () => void; reloadDelayMs?: number } = {}) {
  const error = useRouteError();
  // Ghi ra Console để người hỗ trợ xem được cả vết lỗi (B-27-05).
  useEffect(() => {
    console.error('[HMT] Trang lỗi:', error);
  }, [error]);
  // Lỗi tải tệp màn khi đang đưa bản mới lên (tệp cũ bị thay giữa chừng): tự tải lại MỘT lần (dấu ở sessionStorage, cách tối thiểu
  // 60 giây), không cần kiểm index.html vì khung lỗi đã hiện nên không còn lần chuyển trang nào để chặn. Lần sau vẫn lỗi thì giữ
  // khung này với nút «Thử lại».
  useEffect(() => {
    const doReload = reload ?? (() => window.location.reload());
    // Không huỷ hẹn giờ khi hiệu ứng chạy lại: lần chạy sau bị dấu sessionStorage chặn, huỷ thì mất luôn lần tải lại duy nhất.
    void reloadOnStaleChunk(error, {
      isNewVersion: () => Promise.resolve(true),
      reload: () => {
        setTimeout(doReload, reloadDelayMs);
      },
    });
  }, [error, reload, reloadDelayMs]);
  if (isRouteErrorResponse(error) && error.status === HTTP_NOT_FOUND) return <NotFoundView />;
  if (isChunkLoadError(error)) return <UpdatedVersionView error={error} />;
  const detail = errorDetail(error);
  return (
    <StateView
      kind="error"
      title="Có lỗi xảy ra"
      actions={
        <>
          <Button variant="primary" onClick={() => reloadPage(error)}>
            Thử lại
          </Button>
          <ButtonLink to="/">Về trang chủ</ButtonLink>
        </>
      }
    >
      <p>Trang chưa hiển thị được. Bấm Thử lại; nếu vẫn lỗi, gửi mã dưới đây cho quản trị viên.</p>
      <p className="mt-2 font-mono text-caption break-words">Mã lỗi: {detail}</p>
    </StateView>
  );
}

/** Màn chưa dựng: có trong menu để thấy đúng quyền, nội dung làm ở giai đoạn sau. */
export function ComingSoonView({ title, stage }: { title: string; stage?: string }) {
  return (
    <StateView kind="coming-soon" title={title}>
      Sắp có{stage ? `: màn này làm ở ${stage}` : ''}.
    </StateView>
  );
}
