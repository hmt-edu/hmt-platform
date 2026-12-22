// B-27-05: mã mỗi màn tải riêng theo tên tệp có mã băm. Sau mỗi lần đưa bản mới lên, tệp cũ không còn và Cloudflare Pages trả
// trang HTML (200) thay cho tệp JS, nên tab mở từ trước sẽ lỗi khi mở màn chưa tải. Tải lại trang là lấy được bản mới.

const KEY = 'hmt-chunk-reload-at';
const MIN_GAP_MS = 60_000; // allow-number: khoảng cách tối thiểu giữa hai lần tự tải lại, chống lặp vô tận (không phải số nghiệp vụ)

// Câu lỗi tải mô-đun của Chrome, Firefox, Safari và của Vite khi tải trước CSS.
const CHUNK_ERROR =
  /dynamically imported module|importing a module script failed|valid JavaScript MIME type|unable to preload/i;

export function isChunkLoadError(error: unknown): boolean {
  return error instanceof Error && CHUNK_ERROR.test(error.message);
}

const ENTRY_SCRIPT = /<script[^>]*type="module"[^>]*\ssrc="([^"]+)"/;

/**
 * Máy chủ đã có bản khác bản đang chạy chưa: so tên tệp gốc trong index.html mới tải với tệp gốc của trang đang mở.
 * Cần kiểm vì Safari báo cùng câu lỗi khi người dùng chuyển trang giữa lúc đang tải; tải lại lúc đó sẽ chặn mất lần chuyển.
 */
export async function hasNewVersion(
  current: string | null | undefined = document
    .querySelector('script[type="module"][src]')
    ?.getAttribute('src'),
  fetcher: typeof fetch = fetch,
): Promise<boolean> {
  if (!current) return false;
  try {
    const response = await fetcher('/', { cache: 'no-store' });
    if (!response.ok) return false;
    const latest = ENTRY_SCRIPT.exec(await response.text())?.[1];
    return latest !== undefined && latest !== current;
  } catch {
    return false; // Mất mạng hoặc trang đang chuyển đi: để nguyên.
  }
}

const ASSET_PATH = /^\/assets\/[^?#]+\.(?:js|css)$/;
const URL_IN_MESSAGE = /https?:\/\/[^\s'"]+|\/assets\/[^\s'"]+/g;

/**
 * Các tệp /assets/ (JS, CSS) cùng nguồn mà trang đã xin, kèm đường dẫn nêu trong câu lỗi (Chrome ghi tên tệp lỗi).
 * Chỉ đọc danh sách tài nguyên của trình duyệt, không gọi mạng.
 */
export function assetUrls(
  error?: unknown,
  entries: readonly { name: string }[] = typeof performance === 'undefined'
    ? []
    : performance.getEntriesByType('resource'),
  origin: string = window.location.origin,
): string[] {
  const names = entries.map((e) => e.name);
  if (error instanceof Error) names.push(...(error.message.match(URL_IN_MESSAGE) ?? []));
  const out = new Set<string>();
  for (const name of names) {
    try {
      const u = new URL(name, origin);
      if (u.origin === origin && ASSET_PATH.test(u.pathname)) out.add(u.origin + u.pathname);
    } catch {
      // Không phải đường dẫn: bỏ qua.
    }
  }
  return [...out];
}

/**
 * Ra soát 15:39 22/12: lúc bản mới đang lan, Cloudflare Pages có thể trả trang HTML (200) cho tệp /assets/ chưa có, kèm
 * «immutable» một năm; trình duyệt giữ bản hỏng đó, tải lại trang hay Cmd+Shift+R không chữa. Tìm tệp đang giữ bản HTML trong bộ nhớ
 * đệm và xin lại từ máy chủ (cache: 'reload' ghi đè bản hỏng). Trả số tệp đã chữa.
 */
export async function repairBrokenAssets(
  urls: string[] = assetUrls(),
  fetcher: typeof fetch = fetch,
): Promise<number> {
  // Hỏng: bản trong bộ nhớ đệm là trang HTML, hoặc là trang 404 lưu lúc bản mới chưa lan tới.
  const isHtml = (r: Response) =>
    !r.ok || (r.headers.get('content-type') ?? '').includes('text/html');
  const broken = (
    await Promise.all(
      urls.map(async (url) => {
        try {
          return isHtml(await fetcher(url, { cache: 'force-cache' })) ? url : null;
        } catch {
          return null;
        }
      }),
    )
  ).filter((u): u is string => u !== null);
  await Promise.all(broken.map((url) => fetcher(url, { cache: 'reload' }).catch(() => undefined)));
  return broken.length;
}

/** Tự tải lại trang một lần khi lỗi do tệp của bản cũ; trả false nếu không phải (để hiện khung lỗi). */
export async function reloadOnStaleChunk(
  error: unknown,
  {
    reload = () => window.location.reload(),
    now = Date.now(),
    isNewVersion = () => hasNewVersion(),
    repair = () => repairBrokenAssets(assetUrls(error)),
  }: {
    reload?: () => void;
    now?: number;
    isNewVersion?: () => Promise<boolean>;
    repair?: () => Promise<number>;
  } = {},
): Promise<boolean> {
  if (!isChunkLoadError(error)) return false;
  // Tệp trong bộ nhớ đệm là trang HTML (cùng bản, Ra soát 15:39) thì chữa rồi tải lại; không thì chỉ tải lại khi máy chủ có bản mới.
  if ((await repair()) === 0 && !(await isNewVersion())) return false;
  try {
    const last = Number(window.sessionStorage.getItem(KEY) ?? 0);
    if (now - last < MIN_GAP_MS) return false;
    window.sessionStorage.setItem(KEY, String(now));
  } catch {
    return false; // Không ghi được dấu thì không tự tải lại, tránh lặp.
  }
  reload();
  return true;
}
