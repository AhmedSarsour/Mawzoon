/// A phone shown as `…18`: only the last two digits, never more.
///
/// The one place a phone is masked for display. The server already sends only
/// two digits to the office; the guest's own account sheet passes the full
/// number through here too. Arabic-Indic digits are read as 0-9. Fewer than
/// two digits left shows what there is; none shows nothing.
String maskPhone(String? phone) {
  if (phone == null) return '';
  final StringBuffer digits = StringBuffer();
  for (final int c in phone.runes) {
    if (c >= 0x30 && c <= 0x39) {
      digits.writeCharCode(c);
    } else if (c >= 0x0660 && c <= 0x0669) {
      digits.writeCharCode(0x30 + c - 0x0660);
    } else if (c >= 0x06F0 && c <= 0x06F9) {
      digits.writeCharCode(0x30 + c - 0x06F0);
    }
  }
  final String all = digits.toString();
  if (all.isEmpty) return '';
  return '…${all.length <= 2 ? all : all.substring(all.length - 2)}';
}
