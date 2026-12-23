// Đối soát ba lớp cho một lần nạp (Agent Migrate gọi sau khi nạp lên staging). Chỉ ĐỌC file đã xuất, không gọi mạng, không in SĐT, tên.
//   Lớp 1: đếm bản ghi theo bảng (don_vi = ban_ghi) — kết quả hàm app.import_reconcile (mig 816) cho từng dòng tab DOI_SOAT.
//   Lớp 2: tổng tiền (don_vi = dong) và tổng giờ (don_vi = gio) — cùng hàm trên.
//   Lớp 3: chọn MẪU (mặc định 20) bản ghi gốc theo thứ tự băm cố định rồi so từng trường với staging (cùng luật so của doi-soat.ts).
// CS4 Phase 1 chỉ có cơ hội và phiếu test: lớp 2 «không áp dụng» (không có tiền, giờ) và lớp 3 lấy mẫu cơ hội; từ Phase sau có học sinh, lớp 3 mở rộng.
import {
  TRUONG_CO_HOI,
  bamRef,
  bon,
  chu,
  doiSoat,
  khopGiaTri,
  type DauVao,
  type Lech,
} from './doi-soat.ts';

export type DongDoiSoat = {
  co_so: string;
  chi_so: string;
  don_vi: string;
  file: number | null;
  system: number | null;
  diff: number | null;
  result: string;
};

/** Một dòng của bảng lớp 3: một trường của một bản ghi trong mẫu. */
export type DongMau = {
  ref: string;
  sdt_4: string;
  truong: string;
  gia_tri_goc: string;
  gia_tri_staging: string;
  ket_qua: 'KHOP' | 'LECH' | 'THIEU_O_STAGING';
};

export type KetQuaBaLop = {
  lop1: DongDoiSoat[];
  lop2: DongDoiSoat[];
  lop3: { so_mau: number; so_truong: number; so_lech: number; dong: DongMau[] };
  lech_toan_bo: Lech[];
};

const SO_MAU_MAC_DINH = 20;

function num(v: unknown): number | null {
  const n = typeof v === 'number' ? v : typeof v === 'string' ? Number(v) : NaN;
  return Number.isFinite(n) ? n : null;
}

/** Kết quả app.import_reconcile (hoặc mảng `rows` của nó) → danh sách dòng. */
export function docKetQuaReconcile(j: unknown): DongDoiSoat[] {
  const rows: unknown = Array.isArray(j)
    ? j
    : j && typeof j === 'object' && 'rows' in j
      ? j.rows
      : [];
  if (!Array.isArray(rows)) return [];
  return rows.map((x: unknown) => {
    const o = (x ?? {}) as Record<string, unknown>;
    return {
      co_so: chu(o.co_so),
      chi_so: chu(o.chi_so),
      don_vi: chu(o.don_vi),
      file: num(o.file),
      system: num(o.system),
      diff: num(o.diff),
      result: chu(o.result),
    };
  });
}

/** Chọn mẫu cố định: sắp theo băm (muối + khoá) rồi lấy n đầu. Cùng dữ liệu, cùng muối thì cùng mẫu. */
export function chonMau<T>(ds: T[], khoa: (x: T) => string, salt: string, n: number): T[] {
  return [...ds]
    .map((x) => ({ x, h: bamRef(salt, 'mau|' + khoa(x)) }))
    .sort((a, b) => (a.h < b.h ? -1 : a.h > b.h ? 1 : 0))
    .slice(0, n)
    .map((p) => p.x);
}

export function baLop(v: DauVao, ketQua: DongDoiSoat[], soMau = SO_MAU_MAC_DINH): KetQuaBaLop {
  const lop1 = ketQua.filter((r) => r.don_vi === 'ban_ghi');
  const lop2 = ketQua.filter((r) => r.don_vi === 'gio' || r.don_vi === 'dong');
  const { lech } = doiSoat(v);

  // Bản ghi cơ hội kỳ vọng (cùng cách lấy với doiSoat): XUAT_CO_HOI, hoặc dòng phiếu/gộp có giai_doan (đại diện cơ hội).
  const kv = new Map<string, Record<string, string>>();
  for (const d of v.truyVet) {
    const k = (d.ket_qua ?? '').trim().toUpperCase();
    const laCoHoi =
      k === 'XUAT_CO_HOI' ||
      ((k === 'XUAT_PHIEU_TEST' || k.startsWith('GOP_VAO')) && (d.giai_doan ?? '').trim() !== '');
    if (!laCoHoi) continue;
    const khoa = (k === 'XUAT_CO_HOI' ? d.legacy_ref_dich || d.khoa : d.khoa) ?? '';
    if (khoa !== '' && !kv.has(khoa)) kv.set(khoa, d);
  }
  const mau = chonMau([...kv.keys()], (x) => x, v.salt, soMau);
  const thucTe = new Map(v.coHoi.map((r) => [chu(r.ref_hash), r]));
  const dong: DongMau[] = [];
  for (const khoa of mau) {
    const d = kv.get(khoa) as Record<string, string>;
    const h = bamRef(v.salt, khoa);
    const ref = h.slice(0, 10);
    const tt = thucTe.get(h);
    if (!tt) {
      dong.push({
        ref,
        sdt_4: bon(khoa),
        truong: '(cả bản ghi)',
        gia_tri_goc: '',
        gia_tri_staging: '',
        ket_qua: 'THIEU_O_STAGING',
      });
      continue;
    }
    for (const t of TRUONG_CO_HOI) {
      const goc = (d[t.cot] ?? '').trim();
      if (goc === '') continue;
      const cu = t.ung.map((c) => chu(tt[c])).filter((x) => x !== '');
      dong.push({
        ref,
        sdt_4: bon(khoa),
        truong: t.ten,
        gia_tri_goc: goc,
        gia_tri_staging: cu[0] ?? '',
        ket_qua: cu.some((x) => khopGiaTri(t.kieu, goc, x)) ? 'KHOP' : 'LECH',
      });
    }
  }
  return {
    lop1,
    lop2,
    lop3: {
      so_mau: mau.length,
      so_truong: dong.length,
      so_lech: dong.filter((x) => x.ket_qua !== 'KHOP').length,
      dong,
    },
    lech_toan_bo: lech,
  };
}

function can(s: string, n: number): string {
  return s.length >= n ? s : s + ' '.repeat(n - s.length);
}

function bangLop12(ten: string, rows: DongDoiSoat[], khongApDung: string): string[] {
  const out = [`## ${ten}`];
  if (!rows.length) return [...out, khongApDung, ''];
  out.push(
    `${can('co_so', 6)} ${can('chi_so', 28)} ${can('file', 14)} ${can('he_thong', 14)} ket_qua`,
  );
  for (const r of rows)
    out.push(
      `${can(r.co_so, 6)} ${can(r.chi_so, 28)} ${can(String(r.file ?? ''), 14)} ${can(String(r.system ?? ''), 14)} ${r.result}`,
    );
  const dem = (k: string): number => rows.filter((r) => r.result === k).length;
  out.push(`Tổng: KHỚP ${dem('KHOP')}, LỆCH ${dem('LECH')}, SAI ${dem('SAI')}`, '');
  return out;
}

/** Bảng chữ cho biên bản: chỉ số đếm, ref cắt ngắn, 4 số cuối SĐT, tên trường và mã danh mục. */
export function inBaLop(kq: KetQuaBaLop): string {
  const out: string[] = [];
  out.push(
    ...bangLop12(
      'Lớp 1 — đếm bản ghi theo bảng',
      kq.lop1,
      'Không có dòng nào (tab DOI_SOAT trống hoặc chưa chạy import_reconcile).',
    ),
  );
  out.push(
    ...bangLop12(
      'Lớp 2 — tổng tiền và tổng giờ',
      kq.lop2,
      'Không áp dụng cho Phase 1 (cơ hội, phiếu test không có tiền, giờ).',
    ),
  );
  out.push(`## Lớp 3 — mẫu ${kq.lop3.so_mau} bản ghi, so từng trường`);
  out.push(
    `${can('ref', 11)} ${can('sdt_4', 6)} ${can('truong', 18)} ${can('gốc', 24)} ${can('staging', 24)} ket_qua`,
  );
  for (const d of kq.lop3.dong)
    out.push(
      `${can(d.ref, 11)} ${can(d.sdt_4, 6)} ${can(d.truong, 18)} ${can(d.gia_tri_goc, 24)} ${can(d.gia_tri_staging, 24)} ${d.ket_qua}`,
    );
  out.push(`Tổng: ${kq.lop3.so_truong} trường, lệch ${kq.lop3.so_lech}`, '');
  out.push(`## Toàn bộ (đối soát từng dòng, cùng luật lớp 3): ${kq.lech_toan_bo.length} chỗ lệch`);
  return out.join('\n') + '\n';
}

/** Đạt khi lớp 1, 2 không có LỆCH/SAI, mẫu lớp 3 không lệch và toàn bộ không lệch. */
export function datBaLop(kq: KetQuaBaLop): boolean {
  const xau = (r: DongDoiSoat): boolean => r.result !== 'KHOP';
  return (
    !kq.lop1.some(xau) &&
    !kq.lop2.some(xau) &&
    kq.lop3.so_lech === 0 &&
    kq.lech_toan_bo.length === 0
  );
}
