// Joins a Malayalam ending to a name, the way it is written by hand:
//   അമരാവതി + ലേക്ക് = അമരാവതിയിലേക്ക്     കൊല്ലം + ലേക്ക് = കൊല്ലത്തേക്ക്
//   തവനൂർ + ൽ = തവനൂരിൽ                    രമ്യ + ന് = രമ്യയ്ക്ക്
//
// In the translation lists an ending is written after a hyphen, always in
// this one form, and [joinEnding] finds the right shape for each name:
//   {0}-ന്റെ  of          {0}-ൽ      in (and {0}-ൽ നിന്ന്, from)
//   {0}-ന്    to, on      {0}-ലെ     of a place
//   {0}-നെ    him, her    {0}-ലേക്ക്  to a place
//   {0}-ഉം    and         {0}-നകം    before, by
//   {0}-മായി  with
// After a number, an English word or a bracket the hyphen stays: 2026-ൽ.

String joinEnding(String word, String ending) {
  final w = _newLetters(word.trimRight());
  final fixed = _fixed['$w|$ending'];
  if (fixed != null) return fixed;

  // "24 ഡിസം" + ന് = "ഡിസംബർ 24-ന്"
  final date = _shortDate.firstMatch(w);
  if (date != null) {
    final month = _fullMonth[date.group(3)] ?? date.group(3)!;
    final year = date.group(4) == null ? '' : '${date.group(4)} ';
    return '${date.group(1) ?? ''}$year$month ${date.group(2)}-$ending';
  }

  if (w.isEmpty || !_malayalamEnd.hasMatch(w)) return '$w-$ending';
  final lastWord = w.split(_gap).last;
  if (_letterNames.contains(lastWord)) return '$w-$ending';

  final joined = _join(w, lastWord, ending);
  return joined ?? '$w-$ending';
}

enum _End { m, virama, n, r, l, u, front, open }

String? _join(String w, String last, String ending) {
  final cut = w.substring(0, w.length - 1);
  final c = w[w.length - 1];

  // Sound the word ends in, and the letter it opens into before an ending.
  _End end;
  var stem = w; // ready for a vowel sign
  if (c == 'ം') {
    // സലിം, ടീം, എബ്രഹാം keep the m; കൊല്ലം, യോഗം turn it into ത്ത.
    if (cut.endsWith('ി') || cut.endsWith('ീ') || cut.endsWith('ാ')) {
      end = _End.virama;
      stem = '$cutമ';
    } else {
      end = _End.m;
      stem = cut;
    }
  } else if (c == '്') {
    end = _End.virama;
    // അജിത്, സുജിത്: അജിത്തിന്റെ.
    stem = cut.endsWith('ിത') ? '$cut്ത' : cut;
  } else if (_chillu.containsKey(c)) {
    end = c == 'ൻ' ? _End.n : (c == 'ർ' ? _End.r : _End.l);
    stem = cut + (c == 'ർ' && _softR(last) ? 'ര' : _chillu[c]!);
  } else if ('ുൂൗഉഊ'.contains(c)) {
    end = _End.u;
    stem = '$wവ';
  } else if ('ിീൈഇഈഐ'.contains(c)) {
    end = _End.front;
    stem = '$wയ';
  } else {
    end = _End.open;
    stem = '$wയ';
  }
  final many = (end == _End.r && _manyR(last)) || (end == _End.l && _manyL.hasMatch(last));
  // ബിജോയ്, റോയ്: ബിജോയിയുടെ, ബിജോയിക്ക്.
  final ayi = end == _End.virama && stem.endsWith('യ');

  // of
  if (ending.startsWith('ന്റെ')) {
    final rest = ending.substring('ന്റെ'.length);
    if (many) return '$stemുടെ$rest';
    if (ayi) return '$stemിയുടെ$rest';
    return switch (end) {
      _End.m => '$stemത്തിന്റെ$rest',
      _End.n => '$cutന്റെ$rest',
      _End.front || _End.open => '$stemുടെ$rest',
      _ => '$stemിന്റെ$rest',
    };
  }

  // him, her, it
  if (ending.startsWith('നെ')) {
    final rest = ending.substring('നെ'.length);
    if (many) return '$stemെ$rest';
    if (ayi) return '$stemിയെ$rest';
    return switch (end) {
      _End.m => '$stemത്തെ$rest',
      _End.n || _End.front || _End.open => '$stemെ$rest',
      _ => '$stemിനെ$rest',
    };
  }

  // to, on, for, before: ന്, നും, നോ, നകം, നുവേണ്ടി, നുള്ളിൽ
  if (ending.startsWith('ന')) {
    final rest = ending.substring(1);
    if (many) return '$wക്ക$rest';
    if (ayi) return '$stemിക്ക$rest';
    return switch (end) {
      _End.m => '$stemത്തിന$rest',
      _End.n => '$cutന$rest',
      _End.front => '$wക്ക$rest',
      _End.open => '$wയ്ക്ക$rest',
      _ => '$stemിന$rest',
    };
  }

  // in, from, to a place: ൽ, ലെ, ലും, ലേക്ക്, ലേതാണ്
  if (ending.startsWith('ൽ') || ending.startsWith('ല')) {
    final bare = ending.startsWith('ൽ');
    final rest = ending.substring(1);
    // കൊല്ലത്ത്, കൊല്ലത്തെ, കൊല്ലത്തേക്ക്; പാലക്കാട്ട്, പാലക്കാട്ടേക്ക്.
    final short = end == _End.m && _placeM.hasMatch(last)
        ? '$stemത്ത'
        : _placeT.hasMatch(last) && !_placeTi.hasMatch(last)
            ? '$stem്ട'
            : null;
    if (short != null) {
      if (!bare) return '$short$rest';
      return rest.startsWith(' നിന്ന') ? '$shortു${rest.trimLeft()}' : '$short്$rest';
    }
    if (end == _End.m) return '$stemത്തി$ending';
    if (_placeTi.hasMatch(last)) return '$stem്ടി$ending';
    return '$stemി$ending';
  }

  // and
  if (ending.startsWith('ഉം')) {
    final rest = ending.substring('ഉം'.length);
    return end == _End.m ? '$stemവും$rest' : '$stemും$rest';
  }

  // with
  if (ending == 'മായി') return end == _End.m ? '$stemവുമായി' : '$stemുമായി';

  return null;
}

final RegExp _gap = RegExp(r'[ .,/\-]+');
final RegExp _malayalamEnd = RegExp('[\u0D02\u0D05-\u0D39\u0D3E-\u0D4D\u0D7A-\u0D7F]\$');

/// Letters used as initials, "അനൂപ് എം": joined they would read as other words.
const Set<String> _letterNames = {'എം', 'എൻ', 'എൽ', 'ആർ'};

const Map<String, String> _chillu = {
  'ൻ': 'ന', 'ർ': 'റ', 'ൽ': 'ല', 'ൾ': 'ള', 'ൺ': 'ണ', 'ൿ': 'ക',
};

/// The same letters as older keyboards type them (letter, virama, joiner).
String _newLetters(String s) {
  if (!s.contains('\u200D') && !s.endsWith('\u200C')) return s;
  return s
      .replaceAll('ന്\u200D', 'ൻ')
      .replaceAll('ര്\u200D', 'ർ')
      .replaceAll('റ്\u200D', 'ർ')
      .replaceAll('ല്\u200D', 'ൽ')
      .replaceAll('ള്\u200D', 'ൾ')
      .replaceAll('ണ്\u200D', 'ൺ')
      .replaceAll(RegExp('[\u200C\u200D]+\$'), '');
}

/// തവനൂർ is തവനൂരിൽ, but ഡിസംബർ is ഡിസംബറിൽ and അനിൽകുമാർ അനിൽകുമാറിന്റെ.
bool _softR(String w) =>
    _manyR(w) || w.endsWith('സർക്കാർ') || (w.endsWith('ൂർ') && !_personUr.hasMatch(w));
final RegExp _personUr = RegExp(r'^(മൻസൂർ|ഷുക്കൂർ|ഗഫൂർ|സബൂർ|മസൂർ|നൂർ)$');

/// Words for several people: സെക്രട്ടറിമാർ, പ്രവർത്തകർ, അവർ. Also നായർ.
bool _manyR(String w) => _manyRe.hasMatch(w) && !w.endsWith('കുമാർ') && !w.endsWith('സർക്കാർ');
final RegExp _manyRe = RegExp(r'(മാർ|ക്കാർ|വർ|പേർ|പ്രവർത്തകർ|നായർ|വാര്യർ)$');
final RegExp _manyL = RegExp(r'(കൾ|ങ്ങൾ)$');

final RegExp _placeM =
    RegExp(r'(പുരം|കുളം|പുറം|കൊല്ലം|പാലം|കോട്ടയം|ശ്വരം|മാടം|മംഗലം|കുന്നം|സ്ഥലം|സ്ഥാനം|ചെല്ലാനം|കോവളം|വിഴിഞ്ഞം)$');
final RegExp _placeT = RegExp(r'(ാട്|ോട്|വീട്)$');
final RegExp _placeTi = RegExp(r'(നാട്|വീട്)$');

final RegExp _shortDate = RegExp('^([\u0D00-\u0D7F]+, )?(\\d{1,2}) (${_fullMonth.keys.join('|')})(?: (\\d{4}))?\$');
const Map<String, String> _fullMonth = {
  'ജനു': 'ജനുവരി', 'ഫെബ്രു': 'ഫെബ്രുവരി', 'മാർച്ച്': 'മാർച്ച്', 'ഏപ്രിൽ': 'ഏപ്രിൽ',
  'മേയ്': 'മേയ്', 'ജൂൺ': 'ജൂൺ', 'ജൂലൈ': 'ജൂലൈ', 'ഓഗ': 'ഓഗസ്റ്റ്',
  'സെപ്റ്റ': 'സെപ്റ്റംബർ', 'ഒക്ടോ': 'ഒക്ടോബർ', 'നവം': 'നവംബർ', 'ഡിസം': 'ഡിസംബർ',
};

const Map<String, String> _fixed = {
  'ഇന്ന്|ന്': 'ഇന്ന്', 'നാളെ|ന്': 'നാളെ', 'ഇന്നലെ|ന്': 'ഇന്നലെ',
  'ഇന്ന്|നകം': 'ഇന്നുതന്നെ', 'നാളെ|നകം': 'നാളെത്തന്നെ',
  'ഇന്ന്|ലെ': 'ഇന്നത്തെ', 'നാളെ|ലെ': 'നാളത്തെ', 'ഇന്നലെ|ലെ': 'ഇന്നലത്തെ',
};
