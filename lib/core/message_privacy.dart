/// Both paste paths must recognise the same labels before reading numbers.
final secretLabel = RegExp(
  r'\b(?:pin|otp|passcode|password|cvv|one[ \-]?time|'
  r'(?:verification|login|security|authentication|access|sign[ \-]?in)\s+code)\b',
  caseSensitive: false,
);
