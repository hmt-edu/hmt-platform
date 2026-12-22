import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  assetUrls,
  hasNewVersion,
  isChunkLoadError,
  reloadOnStaleChunk,
  repairBrokenAssets,
} from './chunkReload';

const stale = new TypeError('Failed to fetch dynamically imported module: /assets/MfaPages-abc.js');

describe('B-27-05 tệp màn cũ sau khi cập nhật bản mới', () => {
  afterEach(() => window.sessionStorage.clear());

  it('nhận ra câu lỗi của các trình duyệt', () => {
    expect(isChunkLoadError(stale)).toBe(true);
    expect(isChunkLoadError(new TypeError('Importing a module script failed.'))).toBe(true);
    expect(
      isChunkLoadError(new TypeError("'text/html' is not a valid JavaScript MIME type.")),
    ).toBe(true);
    expect(isChunkLoadError(new TypeError('x is undefined'))).toBe(false);
  });

  const yes = () => Promise.resolve(true);

  it('tự tải lại một lần, lỗi tiếp ngay sau đó thì không lặp', async () => {
    const reload = vi.fn();
    const deps = { reload, isNewVersion: yes };
    expect(await reloadOnStaleChunk(stale, { ...deps, now: 1_000_000 })).toBe(true);
    expect(await reloadOnStaleChunk(stale, { ...deps, now: 1_001_000 })).toBe(false);
    expect(reload).toHaveBeenCalledTimes(1);
  });

  it('lỗi khác, hoặc máy chủ chưa có bản mới (đang chuyển trang), thì không tải lại', async () => {
    const reload = vi.fn();
    expect(await reloadOnStaleChunk(new Error('khác'), { reload, isNewVersion: yes })).toBe(false);
    expect(
      await reloadOnStaleChunk(stale, { reload, isNewVersion: () => Promise.resolve(false) }),
    ).toBe(false);
    expect(reload).not.toHaveBeenCalled();
  });

  it('so tệp gốc của index.html để biết có bản mới', async () => {
    const page = (src: string) => () =>
      Promise.resolve(new Response(`<script type="module" crossorigin src="${src}"></script>`));
    expect(await hasNewVersion('/assets/index-a.js', page('/assets/index-b.js'))).toBe(true);
    expect(await hasNewVersion('/assets/index-a.js', page('/assets/index-a.js'))).toBe(false);
    expect(
      await hasNewVersion('/assets/index-a.js', () => Promise.reject(new Error('mất mạng'))),
    ).toBe(false);
  });
});

describe('Ra soát 15:39 22/12: tệp /assets/ trong bộ nhớ đệm là trang HTML', () => {
  afterEach(() => window.sessionStorage.clear());
  const origin = 'https://hmt.example';
  const res = (type: string) => new Response('x', { headers: { 'content-type': type } });

  it('lấy tệp /assets/ JS, CSS cùng nguồn, kèm tệp nêu trong câu lỗi', () => {
    const urls = assetUrls(
      new TypeError(`Failed to fetch dynamically imported module: ${origin}/assets/CrmShell-a.js`),
      [
        { name: `${origin}/assets/dist-b.js` },
        { name: `${origin}/assets/index-c.css` },
        { name: `${origin}/assets/logo.png` },
        { name: 'https://khac.example/assets/x.js' },
        { name: `${origin}/rest/v1/x` },
      ],
      origin,
    );
    expect(urls.sort()).toEqual(
      [
        `${origin}/assets/CrmShell-a.js`,
        `${origin}/assets/dist-b.js`,
        `${origin}/assets/index-c.css`,
      ].sort(),
    );
  });

  it('chỉ xin lại tệp đang giữ bản HTML, bằng cache reload', async () => {
    const fetcher = vi.fn((url: string, init?: RequestInit) =>
      Promise.resolve(
        init?.cache === 'force-cache' && url.endsWith('dist-b.js')
          ? res('text/html')
          : res('text/javascript'),
      ),
    );
    const n = await repairBrokenAssets(
      [`${origin}/assets/dist-b.js`, `${origin}/assets/ok.js`],
      fetcher as unknown as typeof fetch,
    );
    expect(n).toBe(1);
    expect(fetcher).toHaveBeenCalledWith(`${origin}/assets/dist-b.js`, { cache: 'reload' });
    expect(fetcher).not.toHaveBeenCalledWith(`${origin}/assets/ok.js`, { cache: 'reload' });
  });

  it('cùng bản nhưng có tệp hỏng: chữa rồi tải lại đúng một lần; lần hai thì hiện khung lỗi', async () => {
    const reload = vi.fn();
    const deps = {
      reload,
      isNewVersion: () => Promise.resolve(false),
      repair: () => Promise.resolve(1),
    };
    expect(await reloadOnStaleChunk(stale, { ...deps, now: 2_000_000 })).toBe(true);
    expect(await reloadOnStaleChunk(stale, { ...deps, now: 2_001_000 })).toBe(false);
    expect(reload).toHaveBeenCalledTimes(1);
  });

  it('cùng bản, không tệp hỏng (người dùng chuyển trang giữa chừng): không tải lại', async () => {
    const reload = vi.fn();
    expect(
      await reloadOnStaleChunk(stale, {
        reload,
        isNewVersion: () => Promise.resolve(false),
        repair: () => Promise.resolve(0),
      }),
    ).toBe(false);
    expect(reload).not.toHaveBeenCalled();
  });
});
