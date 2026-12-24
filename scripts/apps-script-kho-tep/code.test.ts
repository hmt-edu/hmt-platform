// Kiểm mã Apps Script kho tệp (F-23-53) bằng Drive giả: mật khẩu, ràng buộc thư mục gốc, tên, xoá vĩnh viễn.
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { describe, expect, it, vi } from 'vitest';

interface Reply {
  ok?: boolean;
  code?: string;
  dataBase64?: string;
  [k: string]: unknown;
}
type Node = { id: string; parents: Node[]; name: string; trashed?: boolean };
function setup(
  secret = 'S3CRET-OK',
  quota = { used: 5, limit: 10 * 1024 ** 3 },
  opt: {
    noDrive?: boolean;
    driveThrows?: boolean;
    /** Khoá không lấy được (tryLock trả false). */
    lockBusy?: boolean;
    /** Chạy ngay trước khi lời gọi này lấy được khoá: giả lời gọi song song tạo thư mục trong lúc chờ. */
    whileWaiting?: () => void;
  } = {},
) {
  const root: Node = { id: 'ROOT', parents: [], name: 'HMT' };
  const other: Node = { id: 'OTHER', parents: [], name: 'SAOLUU' };
  const inside: Node = { id: 'IN1', parents: [root], name: 'a' };
  const outside: Node = { id: 'OUT1', parents: [other], name: 'b' };
  const all = new Map([root, other, inside, outside].map((n) => [n.id, n]));
  const removed: string[] = [];
  const created: string[] = [];
  const lock = { taken: 0, released: 0 };
  /** Thuộc tính tập lệnh ghi được (id thư mục đã nhớ). */
  const props = new Map<string, string>();
  /** Thư mục Drive chưa trả khi tìm theo tên (giả Drive tìm trễ sau khi tạo). */
  const unsearchable = new Set<string>();
  /** Tạo thư mục con như một lời gọi khác (không qua doPost): dùng trong whileWaiting. */
  const makeFolder = (parentId: string, name: string) => {
    created.push(name);
    const c: Node = { id: `F-${name}-${created.length}`, parents: [all.get(parentId)!], name };
    all.set(c.id, c);
  };
  const wrap = (n: Node): Record<string, unknown> => ({
    getId: () => n.id,
    getParents: () => {
      let i = 0;
      return { hasNext: () => i < n.parents.length, next: () => wrap(n.parents[i++] as Node) };
    },
    getBlob: () => ({ getContentType: () => 'image/webp', getBytes: () => [1, 2] }),
    getSize: () => 2,
    getName: () => n.name,
    isTrashed: () => n.trashed === true,
    getFoldersByName: (name: string) => {
      const hits = [...all.values()].filter(
        (c) => c.name === name && c.parents.includes(n) && !unsearchable.has(c.id),
      );
      let i = 0;
      return { hasNext: () => i < hits.length, next: () => wrap(hits[i++] as Node) };
    },
    createFolder: (name: string) => {
      created.push(name);
      const c: Node = { id: `F-${name}-${created.length}`, parents: [n], name };
      all.set(c.id, c);
      return wrap(c);
    },
    createFile: () => {
      const c: Node = { id: 'NEWFILE', parents: [n], name: 'x' };
      all.set(c.id, c);
      return wrap(c);
    },
  });
  const ctx = {
    PropertiesService: {
      getScriptProperties: () => ({
        getProperty: (k: string) =>
          ({ SECRET: secret, ROOT_FOLDER_ID: 'ROOT' })[k] ?? props.get(k) ?? null,
        setProperty: (k: string, v: string) => {
          props.set(k, v);
        },
      }),
    },
    DriveApp: {
      getFolderById: (id: string) => {
        const n = all.get(id);
        if (!n) throw new Error('khong co');
        return wrap(n);
      },
      getFileById: (id: string) => {
        const n = all.get(id);
        if (!n) throw new Error('khong co');
        return wrap(n);
      },
      getStorageUsed: () => quota.used,
      getStorageLimit: () => quota.limit,
    },
    ...(opt.noDrive
      ? {}
      : {
          Drive: {
            Files: {
              remove: vi.fn((id: string) => {
                if (opt.driveThrows) throw new Error('Access Not Configured');
                removed.push(id);
              }),
            },
          },
        }),
    LockService: {
      getScriptLock: () => ({
        tryLock: () => {
          if (opt.lockBusy) return false;
          opt.whileWaiting?.();
          lock.taken++;
          return true;
        },
        releaseLock: () => {
          lock.released++;
        },
      }),
    },
    Utilities: { newBlob: () => ({}), base64Decode: () => [], base64Encode: () => 'AQI=' },
    ContentService: {
      MimeType: { JSON: 'json' },
      createTextOutput: (t: string) => ({
        t,
        setMimeType() {
          return this;
        },
      }),
    },
    JSON,
  };
  runInNewContext(readFileSync('scripts/apps-script-kho-tep/Code.gs', 'utf8'), ctx);
  const call = (body: object): Reply => {
    const doPost = (ctx as unknown as { doPost: (e: unknown) => { t: string } }).doPost;
    return JSON.parse(doPost({ postData: { contents: JSON.stringify(body) } }).t) as Reply;
  };
  return { call, removed, created, lock, makeFolder, props, unsearchable, all };
}

describe('Apps Script kho tệp', () => {
  it('luật mật khẩu: sai hoặc thiếu mật khẩu thì từ chối mọi việc', () => {
    const { call } = setup();
    expect(call({ action: 'ping', secret: 'sai' }).code).toBe('SAI_MAT_KHAU');
    expect(call({ action: 'ping' }).code).toBe('SAI_MAT_KHAU');
    expect(call({ action: 'ping', secret: 'S3CRET-OK' }).ok).toBe(true);
  });
  it('luật thư mục gốc: đọc và xoá tệp ngoài thư mục gốc đều không chạm gì', () => {
    const { call, removed } = setup();
    const s = 'S3CRET-OK';
    expect(call({ action: 'read', secret: s, id: 'OUT1' }).code).toBe('KHONG_THAY');
    expect(call({ action: 'remove', secret: s, id: 'OUT1' })).toEqual({ ok: true, removed: false });
    expect(removed).toEqual([]);
    expect(call({ action: 'read', secret: s, id: 'IN1' }).dataBase64).toBe('AQI=');
  });
  it('luật xoá vĩnh viễn: tệp trong kho bị xoá bằng Drive.Files.remove', () => {
    const { call, removed } = setup();
    expect(call({ action: 'remove', secret: 'S3CRET-OK', id: 'IN1' })).toEqual({
      ok: true,
      removed: true,
    });
    expect(removed).toEqual(['IN1']);
  });
  it('luật báo lỗi xoá: dịch vụ Drive chưa bật hoặc Drive báo lỗi thì trả mã rõ, không nuốt', () => {
    const a = setup('S3CRET-OK', undefined, { noDrive: true });
    expect(a.call({ action: 'remove', secret: 'S3CRET-OK', id: 'IN1' }).code).toBe(
      'DICH_VU_DRIVE_CHUA_BAT',
    );
    const b = setup('S3CRET-OK', undefined, { driveThrows: true });
    expect(b.call({ action: 'remove', secret: 'S3CRET-OK', id: 'IN1' }).code).toBe('XOA_LOI');
  });
  it('luật tên: tên tệp hoặc thư mục con lạ (dấu cách, ../, tên có dấu) bị chặn; tên hợp lệ lưu được', () => {
    const { call } = setup();
    const base = {
      action: 'save',
      secret: 'S3CRET-OK',
      mimeType: 'image/webp',
      dataBase64: 'AQI=',
    };
    expect(call({ ...base, name: '../x', path: [] }).code).toBe('TEN_SAI');
    expect(call({ ...base, name: 'a.webp', path: ['Nguyễn Văn A'] }).code).toBe('TEN_SAI');
    expect(call({ ...base, name: 'a.webp', path: ['..'] }).ok).toBe(false);
    expect(call({ ...base, name: 'u1.webp', path: ['LOP-01', '2026-11'] })).toMatchObject({
      ok: true,
      id: 'NEWFILE',
    });
  });
  it('dung lượng: trả đã dùng và hạn mức của tài khoản', () => {
    expect(setup().call({ action: 'quota', secret: 'S3CRET-OK' })).toEqual({
      ok: true,
      usage: 5,
      limit: 10 * 1024 ** 3,
    });
  });
  it('luật trần cỡ: tệp lớn hơn trần bị từ chối trước khi giải mã', () => {
    const { call } = setup();
    const r = call({
      action: 'save',
      secret: 'S3CRET-OK',
      name: 'a.pdf',
      path: [],
      mimeType: 'application/pdf',
      dataBase64: 'A'.repeat(30 * 1024 * 1024),
    });
    expect(r.code).toBe('QUA_LON');
  });
  it('luật chừa dung lượng: còn dưới 1 GB trống thì từ chối lưu, đủ thì lưu', () => {
    const base = {
      action: 'save',
      secret: 'S3CRET-OK',
      name: 'a.webp',
      path: [],
      mimeType: 'image/webp',
      dataBase64: 'AQI=',
    };
    const gb = 1024 ** 3;
    expect(setup('S3CRET-OK', { used: 15 * gb - gb / 2, limit: 15 * gb }).call(base).code).toBe(
      'HET_CHO',
    );
    expect(setup('S3CRET-OK', { used: 5 * gb, limit: 15 * gb }).call(base).ok).toBe(true);
  });

  describe('luật không tạo trùng thư mục (ảnh đầy và ảnh thu nhỏ lưu song song, Chat 15:47 24/12)', () => {
    const save = {
      action: 'save',
      secret: 'S3CRET-OK',
      name: 'u1.webp',
      mimeType: 'image/webp',
      dataBase64: 'AQI=',
    };
    it('hai lời gọi chồng nhau: lời gọi kia tạo thư mục trong lúc chờ khoá thì lời gọi này dùng lại, không tạo thêm', () => {
      let other = true;
      const env = setup('S3CRET-OK', undefined, {
        whileWaiting: () => {
          // Lời gọi song song (ảnh thu nhỏ) cũng thấy «chưa có», vào khoá trước và tạo PT-01.
          if (other) env.makeFolder('ROOT', 'PT-01');
          other = false;
        },
      });
      expect(env.call({ ...save, path: ['PT-01'] }).ok).toBe(true);
      expect(env.created.filter((n) => n === 'PT-01')).toHaveLength(1);
      expect(env.lock).toEqual({ taken: 1, released: 1 });
    });
    it('thư mục đã có thì không vào khoá, không tạo', () => {
      const env = setup();
      env.makeFolder('ROOT', 'PT-01');
      expect(env.call({ ...save, path: ['PT-01'] }).ok).toBe(true);
      expect(env.created).toEqual(['PT-01']);
      expect(env.lock.taken).toBe(0);
    });
    it('chưa có thì tạo trong khoá, mỗi cấp một lần, lưu lần hai không tạo nữa', () => {
      const env = setup();
      expect(env.call({ ...save, path: ['PT-01', '2026-12'] }).ok).toBe(true);
      expect(env.call({ ...save, path: ['PT-01', '2026-12'] }).ok).toBe(true);
      expect(env.created).toEqual(['PT-01', '2026-12']);
      expect(env.lock).toEqual({ taken: 2, released: 2 });
    });
    it('không lấy được khoá thì báo BAN, không tạo liều', () => {
      const env = setup('S3CRET-OK', undefined, { lockBusy: true });
      expect(env.call({ ...save, path: ['PT-01'] }).code).toBe('BAN');
      expect(env.created).toEqual([]);
    });
    it('Drive tìm theo tên còn trễ sau khi tạo: lời gọi kế đọc id đã nhớ trong khoá, không tạo trùng', () => {
      const env = setup();
      expect(env.call({ ...save, path: ['PT-01'] }).ok).toBe(true);
      const id = env.props.get('DIR_ROOT_PT-01');
      expect(id).toBeTruthy();
      env.unsearchable.add(id!);
      expect(env.call({ ...save, path: ['PT-01'] }).ok).toBe(true);
      expect(env.created).toEqual(['PT-01']);
      expect(env.lock).toEqual({ taken: 2, released: 2 });
    });
    it('thư mục đã nhớ bị đưa vào thùng rác hoặc không còn: tạo mới và nhớ id mới', () => {
      const env = setup();
      expect(env.call({ ...save, path: ['PT-01'] }).ok).toBe(true);
      const first = env.props.get('DIR_ROOT_PT-01')!;
      env.all.get(first)!.trashed = true;
      env.unsearchable.add(first);
      expect(env.call({ ...save, path: ['PT-01'] }).ok).toBe(true);
      expect(env.created).toEqual(['PT-01', 'PT-01']);
      expect(env.props.get('DIR_ROOT_PT-01')).not.toBe(first);
      env.props.set('DIR_ROOT_PT-02', 'KHONG-CO');
      expect(env.call({ ...save, path: ['PT-02'] }).ok).toBe(true);
      expect(env.props.get('DIR_ROOT_PT-02')).not.toBe('KHONG-CO');
    });
  });
});
