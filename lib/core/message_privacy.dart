/// Both paste paths must recognise the same labels before reading numbers.
final secretLabel = RegExp(
  r'\b(?:pin|otp|pass\s*code|password|cvv|one[ \-]?time|'
  r'verify|do\s+not\s+share|never\s+share|'
  r'(?:verification|login|security|authentication|access|sign[ \-]?in)\s+code)\b',
  caseSensitive: false,
);
