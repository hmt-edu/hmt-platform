import { describe, expect, it } from 'vitest';
import {
  noticeLook,
  notificationPath,
  notificationPathFor,
  teacherNotificationPath,
  timeAgo,
  noticeTime,
  searchPattern,
} from './notificationLogic';

describe('CHUNG-12 thông báo', () => {
  it('đường dẫn mở bản ghi', () => {
    expect(notificationPath({ kind: 'K', entity_type: 'OPPORTUNITY', entity_id: 'a' })).toBe(
      '/crm/co-hoi/a',
    );
    expect(notificationPath({ kind: 'K', entity_type: 'SALES_ORDER', entity_id: 'b' })).toBe(
      '/crm/don-hang/b',
    );
    expect(notificationPath({ kind: 'K', entity_type: 'ROOM', entity_id: 'c' })).toBeNull();
    expect(notificationPath({ kind: 'K', entity_type: null, entity_id: null })).toBeNull();
  });
  it('thông báo không có entity_type mở theo ref_kind (mig 1106): ticket, phiếu nghiệp vụ, yêu cầu buổi; lớp theo CLASS', () => {
    const n = (kind: string, ref_kind: string | null, entity_type: string | null = null) => ({
      kind,
      entity_type,
      entity_id: 'x',
      ref_kind,
    });
    expect(notificationPath(n('GIAO_TICKET', 'TICKET'))).toBe('/crm/ticket/x');
    expect(notificationPath(n('TICKET_SAP_QUA_HAN', 'TICKET'))).toBe('/crm/ticket/x');
    expect(notificationPath(n('KET_QUA_DUYET', 'PHIEU_NGHIEP_VU'))).toBe('/crm/phieu-nghiep-vu/x');
    expect(notificationPath(n('CHO_DUYET', 'YEU_CAU_BUOI'))).toBe('/crm/yeu-cau-buoi');
    expect(notificationPath(n('CHO_DUYET', 'LOP', 'CLASS'))).toBe('/crm/lop/x');
    // Phiếu theo ghi danh: chưa có màn mở theo id phiếu, không mở sai chỗ.
    expect(notificationPath(n('KET_QUA_DUYET', 'HOAN_PHI'))).toBeNull();
    // Mig 1114: phiếu theo ghi danh mở hồ sơ ghi danh.
    expect(notificationPath(n('KET_QUA_DUYET', 'HOAN_PHI', 'ENROLLMENT'))).toBe('/crm/ghi-danh/x');
  });
  it('thiếu quyền Ghi danh · Xem thì không mở hồ sơ ghi danh (mig 1114, Chat 17:56); phân hệ khác vẫn mở', () => {
    const enr = {
      kind: 'KET_QUA_DUYET',
      entity_type: 'ENROLLMENT',
      entity_id: 'g',
      ref_kind: 'BAO_LUU',
    };
    const lead = { kind: 'GIAO_LEAD', entity_type: 'LEAD', entity_id: 'l', ref_kind: null };
    const none = () => false;
    const all = () => true;
    expect(notificationPathFor(enr, none)).toBeNull();
    expect(notificationPathFor(enr, all)).toBe('/crm/ghi-danh/g');
    expect(notificationPathFor(lead, none)).toBe('/crm/lead/l');
  });
  it('thông báo phiếu đã duyệt (không có entity_type) mở thẳng phiếu', () => {
    expect(notificationPath({ kind: 'PHIEU_DA_DUYET', entity_type: null, entity_id: 'p' })).toBe(
      '/crm/phieu-nghiep-vu/p',
    );
  });
  it('thời gian tương đối', () => {
    const now = new Date('2026-11-18T10:00:00Z');
    expect(timeAgo('2026-11-18T09:59:40Z', now)).toBe('Vừa xong');
    expect(timeAgo('2026-11-18T09:50:00Z', now)).toBe('10 phút trước');
    expect(timeAgo('2026-11-18T08:00:00Z', now)).toBe('2 giờ trước');
    expect(timeAgo('2026-11-15T10:00:00Z', now)).toBe('3 ngày trước');
  });
});

describe('giờ cụ thể của thông báo (cổng Giáo viên)', () => {
  const now = new Date('2026-12-10T15:00:00+07:00');
  it('hôm nay ghi giờ, hôm qua ghi «Hôm qua», cũ hơn ghi ngày/tháng', () => {
    expect(noticeTime('2026-12-10T11:05:00+07:00', now)).toBe('11:05');
    expect(noticeTime('2026-12-09T23:00:00+07:00', now)).toBe('Hôm qua');
    expect(noticeTime('2026-12-01T09:00:00+07:00', now)).toBe('01/12');
  });
});

describe('Trang Thông báo: mẫu tìm', () => {
  it('bỏ ký tự đặc biệt của mẫu lọc, rỗng thì không lọc', () => {
    expect(searchPattern('  50% (điểm danh), buổi_8 ')).toBe('%50   điểm danh   buổi 8%');
    expect(searchPattern('  ')).toBeNull();
    expect(searchPattern('%_')).toBeNull();
  });
});

describe('GV19: thông báo mở trong cổng Giáo viên', () => {
  it('buổi và lớp mở màn /gv; loại khác không có màn thì null', () => {
    expect(teacherNotificationPath({ entity_type: 'CLASS_SESSION', entity_id: 'b1' })).toBe(
      '/gv/buoi/b1',
    );
    expect(teacherNotificationPath({ entity_type: 'CLASS', entity_id: 'l1' })).toBe('/gv/lop/l1');
    expect(teacherNotificationPath({ entity_type: 'STUDENT', entity_id: 's1' })).toBeNull();
    expect(teacherNotificationPath({ entity_type: null, entity_id: null })).toBeNull();
  });
});

describe('noticeLook (GV19: biểu tượng theo loại thông báo)', () => {
  it('nhắc hoàn tất buổi → đồng hồ; yêu cầu hỗ trợ → tai nghe; đã duyệt → dấu ✓', () => {
    expect(noticeLook('NHAC_HOAN_TAT_BUOI').icon).toBe('clock');
    expect(noticeLook('TICKET_QUA_HAN').icon).toBe('clock');
    expect(noticeLook('TICKET_TASK').icon).toBe('headset');
    expect(noticeLook('PHIEU_DA_DUYET').icon).toBe('check');
  });
  it('lỗi Ra soát 1416: PH_KHONG_DONG_Y («không đồng ý») không hiện dấu ✓ xanh', () => {
    expect(noticeLook('PH_KHONG_DONG_Y').icon).not.toBe('check');
    expect(noticeLook('PH_KHONG_DONG_Y').icon).toBe('bell');
    expect(noticeLook('TICKET_DA_DONG').icon).toBe('headset'); // loại ticket vẫn theo nhóm ticket
  });
  it('loại lạ → chuông trung tính, không lỗi', () => {
    expect(noticeLook('LOAI_MOI_CHUA_BIET').icon).toBe('bell');
  });
});
