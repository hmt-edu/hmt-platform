/**
 * HMT · Bộ gửi email đặt mật khẩu (Web app của Apps Script). Thẻ A-1512-MAIL-GAS.
 *
 * Làm gì: nhận POST từ Supabase (Edge Function send-account-link), gửi email đặt mật khẩu bằng MailApp.
 * Ai gọi: CHỈ Edge Function của HMT, mang KHOÁ BÍ MẬT. Web app là địa chỉ công khai, nên KHÔNG khoá = công cụ giả danh HMT.
 *
 * Giao thức CHÍNH THỨC (Chat chốt 03:20 15/12): ký HMAC. Thân { items_raw, expires_hours, ts, nonce, sig }; items_raw là CHUỖI JSON của
 *   [{ to, name, link, kind: 'MOI' | 'DAT_LAI' }] (tối đa MAX_ITEMS); sig = hex HMAC-SHA256(SECRET, ts.nonce.items_raw.expires_hours);
 *   ts mili giây, lệch >5 phút bị chặn; nonce dùng một lần (CacheService 10 phút).
 *   Cách đơn giản { secret, items } chỉ nhận khi Script Property ALLOW_SIMPLE_SECRET=1 (mặc định TẮT).
 *   Ra:   { ok, sent, failed, failed_index?, error? }  — error là mã: KEY, BODY, QUOTA, LINK, EMAIL, KIND, MAIL;
 *         failed_index: vị trí (từ 0) các dòng gửi lỗi trong items; KHÔNG trả email, KHÔNG trả liên kết.
 *
 * Luật bảo mật:
 *  - Khoá ở Script Properties SECRET; so sánh hết chuỗi, không thoát sớm (chống dò theo thời gian). Chưa đặt khoá thì từ chối hết.
 *  - Liên kết phải bắt đầu bằng một tiền tố cho phép (Script Properties HMT_LINK_PREFIXES, cách nhau dấu phẩy): chặn dùng bộ gửi
 *    này để chèn liên kết lừa đảo dù khoá bị lộ.
 *  - KHÔNG ghi nội dung lời gọi vào nhật ký (không email, tên, liên kết, khoá). Nhật ký chỉ có: số người, giờ, kết quả.
 */
var MAX_ITEMS = 50;
var MAX_SKEW_MS = 5 * 60 * 1000;
var NONCE_TTL_SECONDS = 600;
var DEFAULT_EXPIRES_HOURS = 24;
var MAX_EXPIRES_HOURS = 168;
var EMAIL_RE = /^[^\s@<>()"',;:\\]+@[^\s@<>()"',;:\\]+\.[^\s@<>()"',;:\\]+$/;

function doPost(e) {
  var props = PropertiesService.getScriptProperties();
  var body;
  try {
    body = JSON.parse((e && e.postData && e.postData.contents) || '');
  } catch (err) {
    return reply_({ ok: false, sent: 0, failed: 0, error: 'BODY' });
  }
  if (!body || typeof body !== 'object') return fail_('KEY');
  var key = props.getProperty('SECRET');
  var items;
  var hours = Number(props.getProperty('LINK_EXPIRES_HOURS') || DEFAULT_EXPIRES_HOURS);
  if (body.sig) {
    // CÁCH CHÍNH THỨC (Chat chốt 03:20): ký HMAC-SHA256 kèm thời gian và nonce.
    // Thân {items_raw, expires_hours, ts, nonce, sig}; sig = hex HMAC(khoá, ts.nonce.items_raw.expires_hours); ts = mili giây.
    if (!signatureOk_(body, key)) return fail_('KEY');
    if (Math.abs(Date.now() - Number(body.ts)) > MAX_SKEW_MS) return fail_('KEY');
    var cache = CacheService.getScriptCache();
    var nonceKey = 'n:' + String(body.nonce);
    if (cache.get(nonceKey)) return fail_('KEY');
    cache.put(nonceKey, '1', NONCE_TTL_SECONDS);
    try {
      items = JSON.parse(String(body.items_raw));
    } catch (err3) {
      return reply_({ ok: false, sent: 0, failed: 0, error: 'BODY' });
    }
    if (Number(body.expires_hours) >= 1) hours = Number(body.expires_hours);
  } else if (props.getProperty('ALLOW_SIMPLE_SECRET') === '1') {
    // CÁCH ĐƠN GIẢN (khoá trong thân, không chống phát lại): TẮT mặc định, chỉ bật khi Chat cho phép bằng Script Property.
    if (!sameSecret_(String(body.secret || ''), key)) return fail_('KEY');
    items = body.items;
  } else {
    return fail_('KEY');
  }
  if (!Array.isArray(items) || items.length === 0 || items.length > MAX_ITEMS) {
    return reply_({ ok: false, sent: 0, failed: 0, error: 'BODY' });
  }
  if (!(hours >= 1 && hours <= MAX_EXPIRES_HOURS)) hours = DEFAULT_EXPIRES_HOURS;
  var prefixes = String(props.getProperty('HMT_LINK_PREFIXES') || '')
    .split(',')
    .map(function (p) {
      return p.trim();
    })
    .filter(function (p) {
      return p !== '';
    });

  // Soát hết trước khi gửi: một dòng sai thì không gửi ai (tránh gửi dở rồi không biết ai đã nhận).
  for (var i = 0; i < items.length; i++) {
    var it = items[i] || {};
    if (!EMAIL_RE.test(String(it.to || it.email || ''))) return fail_('EMAIL');
    if (!linkAllowed_(String(it.link || ''), prefixes)) return fail_('LINK');
    if (it.kind !== 'MOI' && it.kind !== 'DAT_LAI') return fail_('KIND');
  }
  if (MailApp.getRemainingDailyQuota() < items.length) return fail_('QUOTA');

  var sent = 0;
  var failed = 0;
  var failedIndex = [];
  // noReply chỉ dùng được với Google Workspace; Gmail thường mà bật thì MailApp báo lỗi. Mặc định TẮT (Script Property HMT_NO_REPLY=1 để bật).
  var noReply = props.getProperty('HMT_NO_REPLY') === '1';
  for (var j = 0; j < items.length; j++) {
    try {
      var mail = buildMail_(
        String(items[j].name || ''),
        String(items[j].link),
        hours,
        items[j].kind,
      );
      var options = {
        to: String(items[j].to || items[j].email),
        subject: mail.subject,
        body: mail.text,
        htmlBody: mail.html,
        name: 'HMT',
      };
      if (noReply) options.noReply = true;
      MailApp.sendEmail(options);
      sent++;
    } catch (err2) {
      failed++;
      failedIndex.push(j);
    }
  }
  log_(sent, failed === 0 ? 'OK' : 'MAIL');
  return reply_({
    ok: failed === 0,
    sent: sent,
    failed: failed,
    failed_index: failed === 0 ? undefined : failedIndex,
    error: failed === 0 ? undefined : 'MAIL',
  });
}

/** Chỉ cho liên kết https bắt đầu bằng tiền tố đã khai; chưa khai tiền tố nào thì từ chối hết (an toàn mặc định). */
function linkAllowed_(link, prefixes) {
  if (link.indexOf('https://') !== 0 || /[\s"'<>]/.test(link)) return false;
  for (var i = 0; i < prefixes.length; i++) if (link.indexOf(prefixes[i]) === 0) return true;
  return false;
}

/** Kiểm chữ ký HMAC-SHA256 hex. Khoá chưa đặt hoặc thiếu trường thì luôn sai. */
function signatureOk_(body, key) {
  if (!key || !body.items_raw || !body.ts || !body.nonce || !body.sig) return false;
  var message = [
    String(body.ts),
    String(body.nonce),
    String(body.items_raw),
    String(body.expires_hours),
  ].join('.');
  // Nói rõ UTF-8: tên có dấu phải ký cùng chuỗi byte với phía Edge (WebCrypto luôn UTF-8).
  var bytes = Utilities.computeHmacSha256Signature(message, key, Utilities.Charset.UTF_8);
  var hex = bytes
    .map(function (b) {
      return ((b < 0 ? b + 256 : b) + 256).toString(16).slice(1);
    })
    .join('');
  return sameSecret_(String(body.sig).toLowerCase(), hex);
}

/** So hai chuỗi trong thời gian không phụ thuộc vị trí khác nhau đầu tiên. Khoá chưa đặt thì luôn sai. */
function sameSecret_(given, expected) {
  if (!expected) return false;
  var diff = given.length === expected.length ? 0 : 1;
  var n = Math.max(given.length, expected.length);
  for (var i = 0; i < n; i++) diff |= (given.charCodeAt(i) || 0) ^ (expected.charCodeAt(i) || 0);
  return diff === 0;
}

function escapeHtml_(s) {
  return s
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

/** Email tiếng Việt gọn: chào tên, đây là tài khoản HMT, liên kết đặt mật khẩu, hạn, «không phải bạn thì bỏ qua». */
function buildMail_(name, link, hours, kind) {
  var reset = kind === 'DAT_LAI';
  var intro = reset
    ? 'HMT vừa nhận yêu cầu đặt lại mật khẩu cho tài khoản của bạn.'
    : 'HMT vừa tạo tài khoản cho bạn.';
  var who = name.trim().slice(0, 80) || 'bạn';
  var expiry = 'Liên kết hết hạn sau ' + hours + ' giờ.';
  var text =
    'Chào ' +
    who +
    ',\n\n' +
    intro +
    ' Bấm vào liên kết dưới đây để đặt mật khẩu:\n' +
    link +
    '\n\n' +
    expiry +
    '\nNếu không phải bạn, hãy bỏ qua thư này.\n\nHMT';
  var html =
    '<p>Chào ' +
    escapeHtml_(who) +
    ',</p>' +
    '<p>' +
    escapeHtml_(intro) +
    ' Bấm vào nút dưới đây để đặt mật khẩu:</p>' +
    '<p><a href="' +
    escapeHtml_(link) +
    '" style="background:#EF6925;color:#fff;padding:10px 18px;border-radius:6px;text-decoration:none">Đặt mật khẩu</a></p>' +
    '<p>' +
    expiry +
    '<br>Nếu không phải bạn, hãy bỏ qua thư này.</p><p>HMT</p>';
  return {
    subject: reset ? 'HMT: đặt lại mật khẩu' : 'HMT: đặt mật khẩu cho tài khoản của bạn',
    text: text,
    html: html,
  };
}

function fail_(code) {
  log_(0, code);
  return reply_({ ok: false, sent: 0, failed: 0, error: code });
}

/** Nhật ký chỉ: số người, giờ, kết quả. Không ghi bất cứ thứ gì từ nội dung lời gọi. */
function log_(count, result) {
  console.log(
    'gui-email ' + new Date().toISOString() + ' so_nguoi=' + count + ' ket_qua=' + result,
  );
}

function reply_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(
    ContentService.MimeType.JSON,
  );
}
