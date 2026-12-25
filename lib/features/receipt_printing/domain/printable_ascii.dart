/// [text] with only the characters that every thermal printer has.
///
/// ESC/POS printers start in code page 437 and each model numbers the others in
/// its own way, so there is no page that can be chosen for all of them: an "ñ"
/// sent as Latin-1 comes out as "±". The plain letter is always readable.
String printableAscii(String text) =>
    text.runes.map((rune) => _plain[rune] ?? _keep(rune)).join();

String _keep(int rune) =>
    rune >= 0x20 && rune < 0x7F ? String.fromCharCode(rune) : '?';

final Map<int, String> _plain = {
  for (final MapEntry(key: plain, value: marked) in _marked.entries)
    for (final rune in marked.runes) rune: plain,
};

const _marked = {
  'a': 'áàâãäå', 'A': 'ÁÀÂÃÄÅ', 'c': 'ç', 'C': 'Ç', //
  'e': 'éèêë', 'E': 'ÉÈÊË', 'i': 'íìîï', 'I': 'ÍÌÎÏ',
  'n': 'ñ', 'N': 'Ñ', 'o': 'óòôõöº', 'O': 'ÓÒÔÕÖ',
  'u': 'úùûü', 'U': 'ÚÙÛÜ', 'y': 'ýÿ', 'Y': 'Ý',
  ' ': '\u00a0\u202f\u2009\t\n', '-': '–—−·•', '"': '“”«»', "'": '‘’´`',
  '': '¿¡\u200b\ufe0f', '...': '…', 'EUR': '€', 'No': '№',
};
