// Ghép cột của file nhập lead (TS-04 bước 2): đoán cột theo tên, mỗi trường hệ thống chỉ ghép một cột, đổi các dòng file thành hàng
// gửi hàm `import_leads` (khoá như `app.import_one_lead`). Nguồn và kênh trong file là TÊN hoặc mã; đổi sang mã theo danh mục,
// không khớp thì gửi nguyên chữ để hàm trong cơ sở dữ liệu báo lỗi (dòng đó hiện ở bước Xem trước).
import { foldText } from '../../lib/format';
import type { CsvTable } from './importCsv';

export type ImportField =
  | 'parent_name'
  | 'parent_phone'
  | 'student_name'
  | 'student_birth_year'
  | 'source'
  | 'channel'
  | 'need'
  | 'owner_email';

export const IMPORT_FIELDS: {
  key: ImportField;
  label: string;
  required: boolean;
  aliases: string[];
}[] = [
  {
    key: 'parent_name',
    label: 'Tên phụ huynh',
    required: true,
    aliases: [
      'ho ten phu huynh',
      'ten phu huynh',
      'phu huynh',
      'ho ten',
      'ten',
      'parent name',
      'parent',
    ],
  },
  {
    key: 'parent_phone',
    label: 'SĐT',
    required: true,
    aliases: ['so dien thoai', 'sdt', 'dien thoai', 'phone', 'so dt', 'sdt phu huynh'],
  },
  {
    key: 'student_name',
    label: 'Tên học sinh',
    required: false,
    aliases: ['ten hoc sinh', 'hoc sinh', 'ho ten hoc sinh', 'student name', 'student'],
  },
  {
    key: 'student_birth_year',
    label: 'Năm sinh học sinh',
    required: false,
    aliases: ['nam sinh', 'nam sinh hoc sinh', 'birth year'],
  },
  {
    key: 'source',
    label: 'Channel',
    required: false,
    // «source» giữ làm tên cũ để file mẫu đã tải trước 30/11 vẫn ghép được.
    aliases: ['channel', 'nguon', 'source', 'nguon lead'],
  },
  {
    key: 'channel',
    label: 'Medium',
    required: false,
    aliases: ['medium', 'kenh', 'sub source', 'subsource', 'sub-source', 'kenh nguon'],
  },
  {
    key: 'need',
    label: 'Nhu cầu',
    required: false,
    aliases: ['ghi chu', 'ghi chu kh', 'nhu cau', 'note', 'notes'],
  },
  {
    key: 'owner_email',
    label: 'Email sale phụ trách',
    required: false,
    aliases: ['email sale', 'email sale phu trach', 'sale', 'nguoi phu trach', 'owner'],
  },
];

/** Cột (theo số thứ tự) ghép với trường nào; null là chưa ghép. */
export type Mapping = (ImportField | null)[];

const fold = (text: string): string =>
  foldText(text)
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();

/** Đoán ghép cột theo tên cột; một trường chỉ nhận cột đầu tiên khớp. */
export function autoMap(header: string[]): Mapping {
  const used = new Set<ImportField>();
  return header.map((name) => {
    const f = fold(name);
    const field = IMPORT_FIELDS.find((x) => !used.has(x.key) && x.aliases.some((a) => a === f));
    if (!field) return null;
    used.add(field.key);
    return field.key;
  });
}

/** Chọn trường cho một cột: trường đang ghép ở cột khác thì cột đó thành chưa ghép (mỗi trường một cột). */
export function setColumnField(
  mapping: Mapping,
  column: number,
  field: ImportField | null,
): Mapping {
  return mapping.map((current, i) => {
    if (i === column) return field;
    return field !== null && current === field ? null : current;
  });
}

/** Các trường bắt buộc còn thiếu (theo nhãn), để báo ở bước ghép cột. */
export function missingRequired(mapping: Mapping): string[] {
  return IMPORT_FIELDS.filter((f) => f.required && !mapping.includes(f.key)).map((f) => f.label);
}

/** Tên các cột trong file chưa ghép (dữ liệu cột đó không được nhập). */
export function unmappedColumns(header: string[], mapping: Mapping): string[] {
  return header.filter((_, i) => mapping[i] === null || mapping[i] === undefined);
}

export type CatalogLookup = {
  /** Mục nguồn theo tên hoặc mã (không phân biệt hoa thường, dấu). */
  findSource: (text: string) => { code: string; typeCode: string | undefined } | undefined;
  /** Kênh của một nguồn theo tên hoặc mã. */
  findChannel: (sourceCode: string, text: string) => string | undefined;
};

export type ImportRow = Record<string, string | number>;

/** Dựng các hàng gửi `import_leads`: có `row` là số dòng trong file, bỏ khoá trống. */
export function buildImportRows(
  table: CsvTable,
  mapping: Mapping,
  lookup: CatalogLookup,
): ImportRow[] {
  const col = (field: ImportField): number => mapping.indexOf(field);
  return table.rows.map((cells, i) => {
    const get = (field: ImportField): string => {
      const c = col(field);
      return c >= 0 ? (cells[c] ?? '').trim() : '';
    };
    const row: ImportRow = { row: table.lineNumbers[i] ?? i + 2 };
    const put = (key: string, value: string) => {
      if (value !== '') row[key] = value;
    };
    put('parent_name', get('parent_name'));
    put('parent_phone', get('parent_phone'));
    put('student_name', get('student_name'));
    put('student_birth_year', get('student_birth_year'));
    put('need', get('need'));
    put('owner_email', get('owner_email'));
    const source = get('source');
    if (source !== '') {
      const hit = lookup.findSource(source);
      if (hit) {
        row.source_code = hit.code;
        if (hit.typeCode) row.source_type_code = hit.typeCode;
      } else row.source_code = source;
      const channel = get('channel');
      if (channel !== '')
        row.channel_code = hit ? (lookup.findChannel(hit.code, channel) ?? channel) : channel;
    } else {
      // Có kênh mà không có nguồn: kênh thuộc nguồn mặc định, tra ở bước nhập (hàm kiểm).
      put('channel_code', get('channel'));
    }
    return row;
  });
}

/** Câu báo sau khi nhập: số lead đã nhập, kèm số dòng bị bỏ qua (trùng SĐT, lỗi) nếu có. */
export function importSummary(result: {
  imported: number;
  duplicates: number;
  errors: number;
}): string {
  const head = `Đã nhập ${result.imported} lead.`;
  return result.duplicates + result.errors > 0
    ? `${head} Bỏ qua ${result.duplicates} dòng trùng SĐT, ${result.errors} dòng lỗi.`
    : head;
}

/** Tên Channel, Medium đang dùng, để kê giá trị hợp lệ trong câu lỗi. */
export type CatalogNames = {
  sources: string[];
  channelsOf: (sourceCode: string) => string[];
};

/** Số giá trị hợp lệ kê tối đa trong một câu lỗi (dài hơn thì thêm «…»). */
const MAX_LISTED = 6; // allow-number: độ dài câu gợi ý, không phải số nghiệp vụ

function listed(names: string[]): string {
  const head = names.slice(0, MAX_LISTED).join(', ');
  return names.length > MAX_LISTED ? `${head}…` : head;
}

/**
 * Kiểm staging 22/12: file ghi Channel sai cấp (vd «Marketing» là Source) thì hàm kiểm chỉ báo «Chọn loại nguồn và nguồn của lead»,
 * không nói cột nào sai. Trả câu gợi ý theo đúng tên cột trên màn, kèm giá trị hợp lệ, theo số dòng trong file.
 */
export function sourceHints(
  table: CsvTable,
  mapping: Mapping,
  lookup: CatalogLookup,
  names: CatalogNames,
  defaultSource?: { code: string; label: string },
): Map<number, string> {
  const out = new Map<number, string>();
  const sourceCol = mapping.indexOf('source');
  const channelCol = mapping.indexOf('channel');
  const mediumHint = (channel: string, code: string, label: string): string | undefined => {
    if (lookup.findChannel(code, channel) !== undefined) return undefined;
    const valid = names.channelsOf(code);
    return valid.length > 0
      ? `Medium «${channel}» không thuộc Channel «${label}». Medium hợp lệ: ${listed(valid)}.`
      : `Channel «${label}» không có Medium; để trống ô Medium.`;
  };
  table.rows.forEach((cells, i) => {
    const line = table.lineNumbers[i] ?? i + 2;
    const source = sourceCol >= 0 ? (cells[sourceCol] ?? '').trim() : '';
    const channel = channelCol >= 0 ? (cells[channelCol] ?? '').trim() : '';
    if (source === '') {
      // Soi UX TS dòng 56 (Code E kiểm 25/12): file không có cột Channel (hoặc ô Channel trống) mà ghi Medium thì Medium
      // thuộc Channel mặc định chọn trên màn; chưa chọn thì nói cần Channel, không để Medium sai lọt im lặng.
      if (channel === '') return;
      const hint = defaultSource
        ? mediumHint(channel, defaultSource.code, defaultSource.label)
        : `Medium «${channel}» cần Channel: thêm cột Channel trong file hoặc chọn Channel mặc định.`;
      if (hint) out.set(line, hint);
      return;
    }
    const hit = lookup.findSource(source);
    if (!hit) {
      out.set(line, `Channel «${source}» không có. Channel hợp lệ: ${listed(names.sources)}.`);
      return;
    }
    if (channel === '') return;
    const hint = mediumHint(channel, hit.code, source);
    if (hint) out.set(line, hint);
  });
  return out;
}

/** Soi UX TS dòng 56 (mig 1002): đường mở hồ sơ trùng; không có id (ngoài phạm vi) thì null. */
export function dupHref(
  kind: 'LEAD' | 'PARENT' | null | undefined,
  id: string | null | undefined,
): string | null {
  if (!id) return null;
  if (kind === 'LEAD') return `/crm/lead/${id}`;
  if (kind === 'PARENT') return `/crm/phu-huynh/${id}`;
  return null;
}

/**
 * Mig 1117 (Soi UX TS dòng 56): dòng vừa lỗi vừa trùng SĐT có câu «… Cũng trùng SĐT với LD000617.»; tách câu quanh mã hồ sơ
 * trùng (lần cuối mã xuất hiện) để mã thành liên kết. Câu không chứa mã thì null (giao diện hiện câu như cũ).
 */
export function splitAtDupCode(
  message: string | null | undefined,
  code: string | null | undefined,
): [string, string] | null {
  if (!message || !code) return null;
  const at = message.lastIndexOf(code);
  if (at < 0) return null;
  return [message.slice(0, at), message.slice(at + code.length)];
}

/**
 * Câu nhắc dưới bước ghép cột khi file có cột Channel (Tester 03:46: JSX nối dòng làm dính chữ «Source(…)», «Sourcetự suy ra»).
 * Ví dụ: «Cột Channel trong file ghi tên như Facebook, Zalo; Source (Marketing, …) tự suy ra từ Channel.»
 */
export function channelColumnNote(sourceNames: string[], typeNames: string[]): string {
  const types = typeNames.length > 0 ? ` (${typeNames.join(', ')}…)` : '';
  return `Cột Channel trong file ghi tên như ${sourceNames.slice(0, 3).join(', ')}; Source${types} tự suy ra từ Channel.`; // allow-number: tối đa 3 tên ví dụ
}
