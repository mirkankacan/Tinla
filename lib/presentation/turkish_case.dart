/// Upper-cases [text] with the Turkish dotted and dotless i rules.
///
/// Dart's `toUpperCase` maps `i` to `I`, which turns "Gitar" into "GITAR";
/// Turkish needs "GİTAR" and "ISIK" for "ışık".
String turkishUpper(String text) =>
    text.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();
