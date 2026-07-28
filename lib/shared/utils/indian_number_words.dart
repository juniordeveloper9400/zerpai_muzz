/// Converts amounts to words using the Indian numbering system
/// (thousand / lakh / crore), matching the style used on ERP documents:
/// `2252.0 → "Two Thousand Two Hundred Fifty-Two Only"`.
///
/// Shared so PDF/print views across modules render "amount in words"
/// consistently instead of each re-implementing the converter.
String indianAmountInWords(double number) {
  if (number == 0) return 'Zero';
  if (number < 0) return 'Minus ${indianAmountInWords(-number)}';

  final intPart = number.toInt();
  final decimalPart = ((number - intPart) * 100).round();

  var result = _convertIntToWords(intPart);
  if (decimalPart > 0) {
    result += ' and ${_convertIntToWords(decimalPart)} Paise';
  }
  return '${result.trim()} Only';
}

const _units = [
  '', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine',
  'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen',
  'Seventeen', 'Eighteen', 'Nineteen',
];
const _tens = [
  '', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty',
  'Ninety',
];

String _convertLessThanThousand(int n) {
  var res = '';
  if (n >= 100) {
    res += '${_units[n ~/ 100]} Hundred ';
    n %= 100;
  }
  if (n >= 20) {
    final t = n ~/ 10;
    final u = n % 10;
    res += u > 0 ? '${_tens[t]}-${_units[u]} ' : '${_tens[t]} ';
  } else if (n > 0) {
    res += '${_units[n]} ';
  }
  return res;
}

String _convertIntToWords(int number) {
  if (number == 0) return '';

  var temp = number;
  var res = '';

  if (temp >= 10000000) {
    res += '${_convertIntToWords(temp ~/ 10000000)} Crore ';
    temp %= 10000000;
  }
  if (temp >= 100000) {
    res += '${_convertLessThanThousand(temp ~/ 100000)} Lakh ';
    temp %= 100000;
  }
  if (temp >= 1000) {
    res += '${_convertLessThanThousand(temp ~/ 1000)} Thousand ';
    temp %= 1000;
  }
  if (temp > 0) {
    res += _convertLessThanThousand(temp);
  }
  return res.replaceAll(RegExp(r'\s+'), ' ').trim();
}
