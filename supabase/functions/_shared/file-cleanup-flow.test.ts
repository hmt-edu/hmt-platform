import { describe, expect, it, vi } from 'vitest';
import { errorCodeOf, runCleanup, type BeginResult, type CleanupDeps, type CleanupFile } from './file-cleanup-flow';

const file = (id: string, thumb: string | null = null): CleanupFile => ({ id, storage_key: `k-${id}`, thumb_storage_key: thumb, size_bytes: 100 });
const real = (files: CleanupFile[]): BeginResult => ({ run_id: 'run1', dry_run: false, found: files.length, files });

function makeDeps(began: BeginResult, over: Partial<CleanupDeps> = {}) {
  const deps: CleanupDeps = {
    begin: vi.fn(async () => began),
    mark: vi.fn(async () => undefined),
    finish: vi.fn(async () => undefined),
    remove: vi.fn(async () => undefined),
    ...over,
  };
  return deps;
}

describe('Dọn kho tệp hằng đêm', () => {
  it('chạy thử: không xoá gì, không báo từng tệp, vẫn kết thúc lần chạy', async () => {
    const deps = makeDeps({ run_id: 'run1', dry_run: true, found: 3, files: [file('a')] });
    const s = await runCleanup(deps);
    expect(s).toEqual({ skipped: null, dryRun: true, found: 3, deleted: 0, failed: 0 });
    expect(deps.remove).not.toHaveBeenCalled();
    expect(deps.mark).not.toHaveBeenCalled();
    expect(deps.finish).toHaveBeenCalledWith('run1');
  });
  it('lần gọi dồn bị DB bỏ qua: không làm gì, không kết thúc lần nào', async () => {
    const deps = makeDeps({ skipped: 'VUA_CHAY' });
    expect(await runCleanup(deps)).toMatchObject({ skipped: 'VUA_CHAY', deleted: 0 });
    expect(deps.remove).not.toHaveBeenCalled();
    expect(deps.finish).not.toHaveBeenCalled();
  });
  it('dọn thật: xoá tệp chính và ảnh thu nhỏ rồi báo thành công', async () => {
    const deps = makeDeps(real([file('a', 'thumb-a'), file('b')]));
    const s = await runCleanup(deps);
    expect(s).toMatchObject({ dryRun: false, found: 2, deleted: 2, failed: 0 });
    expect(deps.remove).toHaveBeenCalledWith('k-a');
    expect(deps.remove).toHaveBeenCalledWith('thumb-a');
    expect(deps.mark).toHaveBeenCalledWith('run1', 'a', true, null);
    expect(deps.mark).toHaveBeenCalledWith('run1', 'b', true, null);
  });
  it('lỗi một tệp không chặn tệp khác; tệp lỗi báo mã lỗi tóm tắt, tệp kia vẫn xoá', async () => {
    const remove = vi.fn(async (key: string) => {
      if (key === 'k-a') throw Object.assign(new Error('chi tiết nội bộ'), { code: 'HMT_KHO_TEP_LOI' });
    });
    const deps = makeDeps(real([file('a'), file('b')]), { remove });
    const s = await runCleanup(deps);
    expect(s).toMatchObject({ deleted: 1, failed: 1 });
    expect(deps.mark).toHaveBeenCalledWith('run1', 'a', false, 'HMT_KHO_TEP_LOI');
    expect(deps.mark).toHaveBeenCalledWith('run1', 'b', true, null);
    expect(deps.finish).toHaveBeenCalledWith('run1');
  });
  it('lỗi ảnh thu nhỏ tính là lỗi của tệp: không báo thành công', async () => {
    const remove = vi.fn(async (key: string) => {
      if (key === 'thumb-a') throw new Error('mạng');
    });
    const deps = makeDeps(real([file('a', 'thumb-a')]), { remove });
    expect(await runCleanup(deps)).toMatchObject({ deleted: 0, failed: 1 });
    expect(deps.mark).toHaveBeenCalledWith('run1', 'a', false, 'HMT_LOI');
  });
  it('không ghi được lỗi vào sổ cũng không làm hỏng cả lần chạy', async () => {
    const deps = makeDeps(real([file('a'), file('b')]), {
      remove: vi.fn(async (k: string) => {
        if (k === 'k-a') throw new Error('x');
      }),
      mark: vi.fn(async (_r, id: string, ok: boolean) => {
        if (!ok && id === 'a') throw new Error('sổ lỗi');
      }),
    });
    expect(await runCleanup(deps)).toMatchObject({ deleted: 1, failed: 1 });
    expect(deps.finish).toHaveBeenCalled();
  });
  it('báo tệp xong hỏng giữa chừng vẫn kết thúc lần chạy', async () => {
    const deps = makeDeps(real([file('a')]), { mark: vi.fn(async () => { throw new Error('db'); }) });
    const s = await runCleanup(deps);
    expect(s.failed).toBe(1);
    expect(deps.finish).toHaveBeenCalled();
  });
  it('mã lỗi: chỉ nhận dạng HMT_*, chữ tự do đổi thành HMT_LOI', () => {
    expect(errorCodeOf({ code: 'HMT_KHO_TEP_LOI' })).toBe('HMT_KHO_TEP_LOI');
    expect(errorCodeOf({ code: 'tên học sinh Nguyễn Văn A' })).toBe('HMT_LOI');
    expect(errorCodeOf(new Error('x'))).toBe('HMT_LOI');
    expect(errorCodeOf(null)).toBe('HMT_LOI');
  });
});
