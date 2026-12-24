import { describe, expect, it } from 'vitest';
import {
  buildPackageCode,
  gradeRangeError,
  isHourType,
  packageDialogText,
  packageGradeText,
  sanitizeSearchTerm,
} from './packageLogic';

const base = { type: 'LC', subject: 'TOAN', gradeFrom: 'K09', gradeTo: '', suffix: '' };

describe('packageLogic', () => {
  it('mã gói giờ học: Loại-Môn-Khối, một khối hoặc dải khối', () => {
    expect(buildPackageCode(base)).toBe('LC-TOAN-K09');
    expect(buildPackageCode({ ...base, gradeTo: 'K09' })).toBe('LC-TOAN-K09');
    expect(buildPackageCode({ ...base, type: 'VIP', gradeFrom: 'K03', gradeTo: 'K07' })).toBe(
      'VIP-TOAN-K03K07',
    );
  });
  it('chưa đủ ô thì chưa có mã', () => {
    expect(buildPackageCode({ ...base, subject: '' })).toBe('');
    expect(buildPackageCode({ ...base, type: '' })).toBe('');
  });
  it('dịch vụ, tài liệu: Loại-TÊN viết hoa, bỏ ký tự lạ', () => {
    expect(buildPackageCode({ ...base, type: 'DV', suffix: ' csgk ' })).toBe('DV-CSGK');
    expect(buildPackageCode({ ...base, type: 'TL', suffix: 'Ma Toán!' })).toBe('TL-MATON');
    expect(buildPackageCode({ ...base, type: 'TL', suffix: '' })).toBe('');
    expect(isHourType('DV')).toBe(false);
  });
  it('khối đến nhỏ hơn khối từ bị báo', () => {
    const order = ['K06', 'K07', 'K08'];
    expect(gradeRangeError(order, 'K08', 'K06')).not.toBeNull();
    expect(gradeRangeError(order, 'K06', 'K08')).toBeNull();
    expect(gradeRangeError(order, 'K06', '')).toBeNull();
  });
});

describe('chữ hộp thoại Gói bán (So canvas CH-01, dc47)', () => {
  it('Sửa gói: tiêu đề có mã; ba dòng gợi ý đúng khung CH01_sua_ten', () => {
    expect(packageDialogText.editTitle('LC-TOAN-K09')).toBe('Sửa gói LC-TOAN-K09');
    expect(packageDialogText.codeHelp).toBe('Mã không đổi được.');
    expect(packageDialogText.legacyHelp).toBe(
      'Mã cũ trên Sheet, dùng để tìm kiếm. Sửa được; mã gói vẫn khoá.',
    );
    expect(packageDialogText.nameHelp).toBe('Đổi tên không đổi mã.');
  });
  it('Ngừng bán: tiêu đề hỏi kèm mã; câu nói đơn đã tạo giữ gói và cách bán lại (CH01_ngung)', () => {
    expect(packageDialogText.stopTitle('LC-TOAN-K06')).toBe('Ngừng bán gói LC-TOAN-K06?');
    expect(packageDialogText.stopBody('LC-TOAN-K06')).toBe(
      'Gói LC-TOAN-K06 sẽ không hiện ở ô chọn khi tạo báo giá, đơn mới. Đơn đã tạo vẫn giữ gói này. Muốn bán lại, bấm Dùng lại.',
    );
  });
});

describe('chữ ô Mã cũ ở hộp Tạo gói (So canvas CH01_tao_ma_cu, đợt 2)', () => {
  it('ô tuỳ chọn có dòng «Không bắt buộc…», đứng trước ô Tên gói', () => {
    expect(packageDialogText.legacyCreateHelp).toBe(
      'Không bắt buộc. Mã cũ trên Sheet, dùng để tìm kiếm.',
    );
  });

  it('chữ tìm: bỏ dấu phẩy, ngoặc, nháy, sao, %; gộp khoảng trắng', () => {
    expect(sanitizeSearchTerm('  LC-TOAN,(K09)  ')).toBe('LC-TOAN K09');
    expect(sanitizeSearchTerm('a%b_c"d\\e*f')).toBe('a b_c d e f');
    expect(sanitizeSearchTerm('x),name.ilike.%')).toBe('x name.ilike.');
  });
});

describe('packageDialogText.legacyTaken (QT-L4: báo trùng mã cũ)', () => {
  it('nêu gói đang dùng mã cũ và nói vẫn lưu được', () => {
    expect(packageDialogText.legacyTaken('LC-ANH-K05')).toBe(
      'Mã cũ này đang dùng ở gói LC-ANH-K05. Vẫn lưu được, nhưng tìm theo mã cũ sẽ ra cả hai gói.',
    );
  });
});

describe('packageGradeText: chữ khối theo danh sách khối của gói (Chat 15:48)', () => {
  const name = (c: string) =>
    ({ K06: '6', K07: '7', K08: '8', K09NC: '9NC', CHUYEN_SAU: 'Chuyên sâu' })[c];
  it('liền số thì «từ … đến …»', () => {
    expect(packageGradeText(['K06', 'K07', 'K08'], name)).toBe('Khối 6 đến Khối 8');
  });
  it('rời nhau thì liệt kê, không viết «đến» (gói {6, 8} không phủ khối 7)', () => {
    expect(packageGradeText(['K06', 'K08'], name)).toBe('Khối 6, Khối 8');
  });
  it('có khối đặc biệt thì liệt kê', () => {
    expect(packageGradeText(['K08', 'K09NC', 'CHUYEN_SAU'], name)).toBe(
      'Khối 8, Khối 9NC, Chuyên sâu',
    );
  });
  it('một khối, không khối', () => {
    expect(packageGradeText(['K07'], name)).toBe('Khối 7');
    expect(packageGradeText([], name)).toBe('—');
    expect(packageGradeText(null, name)).toBe('—');
  });
});
