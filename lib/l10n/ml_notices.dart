// Notifications in Malayalam.
//
// The database writes every notification in English (about 30 functions).
// [noticeInMalayalam] turns that into Malayalam for the Notifications page.
// The phone notification is made on the server, by send-push, from a copy of
// the same lists: after changing anything here, in `_words` (ml_strings.dart)
// or in ml_endings.dart, run
//     python3 tools/push_malayalam/build.py
// and deploy send-push again.
//
// What a person typed (a task, a complaint, a caption) is never translated.
//
// Slots: {u} a committee or unit   {n} any name   {t} something typed, kept
//        {x} a text from here      {#} a number   {m} a month   {d} "24 Dec"
// An ending after a hyphen is joined to the name: {u}-ൽ (ml_endings.dart).

import 'ml_endings.dart';
import 'ml_strings.dart' show mlNameWord;

/// Whole texts, and parts between dots ("New task · Amaravathi Branch").
const Map<String, String> noticeExact = {
  // Meetings
  'Meeting called': 'യോഗം വിളിച്ചു',
  'General body called': 'ജനറൽ ബോഡി വിളിച്ചു',
  'Meeting changed': 'യോഗത്തിൽ മാറ്റമുണ്ട്',
  'Meeting cancelled': 'യോഗം റദ്ദാക്കി',
  'General body': 'ജനറൽ ബോഡി',
  'Branch meeting': 'ബ്രാഞ്ച് യോഗം',
  'Local Committee meeting': 'ലോക്കൽ കമ്മിറ്റി യോഗം',
  'Area Committee meeting': 'ഏരിയ കമ്മിറ്റി യോഗം',
  'District Committee meeting': 'ജില്ലാ കമ്മിറ്റി യോഗം',
  'State Committee meeting': 'സംസ്ഥാന കമ്മിറ്റി യോഗം',
  // Tasks
  'New task': 'പുതിയ ചുമതല',
  'Decision for you': 'നിങ്ങൾക്കുള്ള തീരുമാനം',
  'Task done': 'ചുമതല പൂർത്തിയായി',
  'Due tomorrow': 'നാളെ തീർക്കേണ്ട ചുമതല',
  // Circulars
  'New circular': 'പുതിയ സർക്കുലർ',
  'Urgent circular': 'അടിയന്തര സർക്കുലർ',
  // Polls
  'Committee poll': 'അഭിപ്രായ വോട്ട്',
  'Poll result': 'അഭിപ്രായ വോട്ടിന്റെ ഫലം',
  'Your vote is needed': 'നിങ്ങളുടെ അഭിപ്രായ വോട്ട് വേണം',
  'No votes': 'ആരും വോട്ട് ചെയ്തില്ല',
  'Tie': 'തുല്യം',
  'Yes': 'അതെ',
  'No': 'അല്ല',
  // Complaints and members
  'New complaint': 'പുതിയ പരാതി',
  'Reply to your complaint': 'നിങ്ങളുടെ പരാതിക്ക് മറുപടി',
  'Member transferred to your branch': 'നിങ്ങളുടെ ബ്രാഞ്ചിലേക്ക് ഒരംഗം മാറിവന്നു',
  'your branch': 'നിങ്ങളുടെ ബ്രാഞ്ച്',
  // Voters
  'Today in your families': 'നിങ്ങളുടെ കുടുംബങ്ങളിൽ ഇന്ന്',
  'Open the app to see the family.': 'കുടുംബത്തെ കാണാൻ ആപ്പ് തുറക്കുക.',
  'open the Voters tab': 'വോട്ടർമാർ ടാബ് തുറക്കുക',
  'Your booth': 'നിങ്ങളുടെ ബൂത്ത്',
  // Posts to share
  'Morning digest': 'ഇന്ന് ഷെയർ ചെയ്യാൻ',
  'Evening digest': 'വൈകിട്ട് ഷെയർ ചെയ്യാൻ',
  'State Committee: new poster to share': 'സംസ്ഥാന കമ്മിറ്റി: ഷെയർ ചെയ്യാൻ പുതിയ പോസ്റ്റർ',
  'State Committee: new notice to share': 'സംസ്ഥാന കമ്മിറ്റി: ഷെയർ ചെയ്യാൻ പുതിയ അറിയിപ്പ്',
  'State Committee: new video to share': 'സംസ്ഥാന കമ്മിറ്റി: ഷെയർ ചെയ്യാൻ പുതിയ വീഡിയോ',
  'Open and share': 'തുറന്ന് ഷെയർ ചെയ്യുക',
  'New post to share': 'ഷെയർ ചെയ്യാൻ പുതിയ പോസ്റ്റ്',
  'Your post was removed': 'നിങ്ങളുടെ പോസ്റ്റ് നീക്കി',
  'you can post in Media': 'മീഡിയയിൽ പോസ്റ്റ് ചെയ്യാം',
  // Study
  'Study Centre': 'പഠന കേന്ദ്രം',
  'Study': 'പഠനം',
  'waiting for review': 'പരിശോധിക്കാനുണ്ട്',
  'Approved for the Study Centre': 'പഠന കേന്ദ്രത്തിൽ ചേർക്കാൻ അംഗീകരിച്ചു',
  'Approved for the Study library': 'പഠന ലൈബ്രറിയിൽ ചേർക്കാൻ അംഗീകരിച്ചു',
  'Returned with a note': 'കുറിപ്പോടെ തിരിച്ചയച്ചു',
  'Study material requested': 'പഠന സാമഗ്രി ചോദിച്ചു',
  'Your study request was answered': 'നിങ്ങൾ ചോദിച്ച പഠന സാമഗ്രിക്ക് മറുപടി',
  'Your study request was closed': 'പഠന സാമഗ്രിക്കുള്ള നിങ്ങളുടെ അപേക്ഷ അവസാനിപ്പിച്ചു',
  // Jobs given
  'You are a media admin': 'നിങ്ങൾ ഇപ്പോൾ മീഡിയ അഡ്മിൻ ആണ്',
  'You are a study admin': 'നിങ്ങൾ ഇപ്പോൾ പഠന അഡ്മിൻ ആണ്',
  'You are now a media admin': 'നിങ്ങൾ ഇപ്പോൾ മീഡിയ അഡ്മിൻ ആണ്',
  'You are now a Media admin': 'നിങ്ങൾ ഇപ്പോൾ മീഡിയ അഡ്മിൻ ആണ്',
  'You are now a Study admin': 'നിങ്ങൾ ഇപ്പോൾ പഠന അഡ്മിൻ ആണ്',
  'You are now a Study Centre admin': 'നിങ്ങൾ ഇപ്പോൾ പഠന കേന്ദ്രം അഡ്മിൻ ആണ്',
  'You are now a booth secretary': 'നിങ്ങൾ ഇപ്പോൾ ബൂത്ത് സെക്രട്ടറിയാണ്',
  'You are now a voter admin': 'നിങ്ങൾ ഇപ്പോൾ വോട്ടർ അഡ്മിൻ ആണ്',
  'You are now a Voter admin': 'നിങ്ങൾ ഇപ്പോൾ വോട്ടർ അഡ്മിൻ ആണ്',
  'You are now a Voter coordinator': 'നിങ്ങൾ ഇപ്പോൾ വോട്ടർ കോർഡിനേറ്റർ ആണ്',
  'You are now a Voter team lead': 'നിങ്ങൾ ഇപ്പോൾ വോട്ടർ ടീം ലീഡ് ആണ്',
  'You are now an Electoral admin': 'നിങ്ങൾ ഇപ്പോൾ ഇലക്ടറൽ അഡ്മിൻ ആണ്',
  'You are now a DYFI in-charge': 'DYFI ചുമതല നിങ്ങൾക്ക് നൽകി',
  'You are now a SFI in-charge': 'SFI ചുമതല നിങ്ങൾക്ക് നൽകി',
  // DYFI / SFI
  'Going well': 'നന്നായി പോകുന്നു',
  'Needs attention': 'ശ്രദ്ധ വേണം',
  'Serious': 'ഗുരുതരം',
  'Their meeting says things are serious.': 'സാഹചര്യം ഗുരുതരമാണെന്ന് അവരുടെ യോഗം പറയുന്നു.',
  'It was due on the 5th.': '5-നകം അയയ്ക്കേണ്ടതായിരുന്നു.',
  'the figures are filled in from your programmes': 'കണക്കുകൾ നിങ്ങളുടെ പരിപാടികളിൽ നിന്ന് ചേർത്തിട്ടുണ്ട്',
  'seen by the party': 'പാർട്ടി കണ്ടു',
  // Chat (send-push only)
  'New message': 'പുതിയ സന്ദേശം',
  '📷 Photo': '📷 ഫോട്ടോ',
};

/// Texts with changing parts. The first one that fits is used.
const Map<String, String> noticePatterns = {
  'Tomorrow: {t}': 'നാളെ: {t}',
  'Today: {t}': 'ഇന്ന്: {t}',
  'Cancelled: {t}': 'റദ്ദാക്കി: {t}',
  'Changed: {t}': 'മാറ്റമുണ്ട്: {t}',
  'New campaign: {t}': 'പുതിയ ക്യാമ്പയിൻ: {t}',
  'New post to share: {t}': 'ഷെയർ ചെയ്യാൻ പുതിയ പോസ്റ്റ്: {t}',
  'Serious: {x}': 'ഗുരുതരം: {x}',
  'Help needed: {x}': 'സഹായം വേണം: {x}',
  'New circular from {u}': 'പുതിയ സർക്കുലർ · {u}',
  'Urgent circular from {u}': 'അടിയന്തര സർക്കുലർ · {u}',
  'Shared to all Kerala · from {u}': 'കേരളം മുഴുവൻ ഷെയർ ചെയ്യാൻ · {u}-ൽ നിന്ന്',
  'Your post was removed by {n}': 'നിങ്ങളുടെ പോസ്റ്റ് നീക്കി · {n}',
  'A death in {u}': '{u}-ൽ ഒരു മരണം',
  '{u}: serious situation': '{u}: സാഹചര്യം ഗുരുതരം',
  '{u} needs help': '{u}-ന് സഹായം വേണം',
  '{n} has joined your branch': '{n} നിങ്ങളുടെ ബ്രാഞ്ചിൽ ചേർന്നു',
  '{n} has joined {u}': '{n} {u}-ൽ ചേർന്നു',
  '{#} house given to your branch': 'നിങ്ങളുടെ ബ്രാഞ്ചിന് {#} വീട് നൽകി',
  '{#} houses given to your branch': 'നിങ്ങളുടെ ബ്രാഞ്ചിന് {#} വീടുകൾ നൽകി',
  '{#} new post to share': 'ഷെയർ ചെയ്യാൻ {#} പുതിയ പോസ്റ്റ്',
  '{#} new posts to share': 'ഷെയർ ചെയ്യാൻ {#} പുതിയ പോസ്റ്റുകൾ',
  '{#} birthday': '{#} ജന്മദിനം',
  '{#} birthdays': '{#} ജന്മദിനങ്ങൾ',
  '{#} wedding': '{#} വിവാഹം',
  '{#} weddings': '{#} വിവാഹങ്ങൾ',
  '{#} turning 18': '18 തികയുന്നവർ {#}',
  '{#} agenda': 'അജണ്ട {#}',
  '{#} votes': '{#} വോട്ട്',
  '{#} of {#2} votes': '{#2} വോട്ടിൽ {#}',
  '{#} programmes': '{#} പരിപാടികൾ',
  '{#} took part': '{#} പേർ പങ്കെടുത്തു',
  'Booth {#}': 'ബൂത്ത് {#}',
  'due {d}': '{d}-നകം',
  '{d} to {d2}': '{d} മുതൽ {d2} വരെ',
  'Area Committee has seen your {m} report': '{m} മാസത്തെ നിങ്ങളുടെ റിപ്പോർട്ട് ഏരിയ കമ്മിറ്റി കണ്ടു',
  '{m} report: due by the 5th': '{m} മാസത്തെ റിപ്പോർട്ട് 5-നകം അയയ്ക്കുക',
  'Last day for the {m} report': '{m} മാസത്തെ റിപ്പോർട്ട് അയയ്ക്കാൻ ഇന്ന് അവസാന ദിവസം',
  '{u}: no {m} report': '{u}: {m} മാസത്തെ റിപ്പോർട്ട് കിട്ടിയില്ല',
  '{u}: {m} report': '{u}: {m} മാസത്തെ റിപ്പോർട്ട്',
  'You can now post for {u}.': '{u}-നുവേണ്ടി ഇനി പോസ്റ്റ് ചെയ്യാം.',
  'You can add and approve material in the Study library for {u}.':
      '{u}-നുവേണ്ടി പഠന ലൈബ്രറിയിൽ സാമഗ്രികൾ ചേർക്കാനും അംഗീകരിക്കാനും കഴിയും.',
};

/// The last word of a committee's or unit's name.
const Map<String, String> noticeUnits = {
  'State Committee': 'സംസ്ഥാന കമ്മിറ്റി',
  'District Committee': 'ജില്ലാ കമ്മിറ്റി',
  'Area Committee': 'ഏരിയ കമ്മിറ്റി',
  'Local Committee': 'ലോക്കൽ കമ്മിറ്റി',
  'Mekhala Committee': 'മേഖലാ കമ്മിറ്റി',
  'Block Committee': 'ബ്ലോക്ക് കമ്മിറ്റി',
  'Branch': 'ബ്രാഞ്ച്',
  'Unit': 'യൂണിറ്റ്',
};

const Map<String, String> noticeMonths = {
  'January': 'ജനുവരി', 'February': 'ഫെബ്രുവരി', 'March': 'മാർച്ച്', 'April': 'ഏപ്രിൽ',
  'May': 'മേയ്', 'June': 'ജൂൺ', 'July': 'ജൂലൈ', 'August': 'ഓഗസ്റ്റ്',
  'September': 'സെപ്റ്റംബർ', 'October': 'ഒക്ടോബർ', 'November': 'നവംബർ', 'December': 'ഡിസംബർ',
};

const Map<String, String> noticeShortMonths = {
  'Jan': 'ജനു', 'Feb': 'ഫെബ്രു', 'Mar': 'മാർച്ച്', 'Apr': 'ഏപ്രിൽ',
  'May': 'മേയ്', 'Jun': 'ജൂൺ', 'Jul': 'ജൂലൈ', 'Aug': 'ഓഗ',
  'Sep': 'സെപ്റ്റ', 'Oct': 'ഒക്ടോ', 'Nov': 'നവം', 'Dec': 'ഡിസം',
};

const Map<String, String> noticeDays = {
  'Mon': 'തിങ്കൾ', 'Tue': 'ചൊവ്വ', 'Wed': 'ബുധൻ', 'Thu': 'വ്യാഴം',
  'Fri': 'വെള്ളി', 'Sat': 'ശനി', 'Sun': 'ഞായർ',
};

/// One line of a notification (its title or its text) in Malayalam.
String noticeInMalayalam(String s) {
  final exact = noticeExact[s];
  if (exact != null) return exact;
  for (final p in _patterns) {
    final m = p.regex.firstMatch(s);
    if (m == null) continue;
    final values = {for (var i = 0; i < p.slots.length; i++) p.slots[i]: _value(p.slots[i], m.group(i + 1)!)};
    return p.target.replaceAllMapped(_slotWithEnding, (x) {
      final v = values[x.group(1)]!;
      return x.group(2) == null ? v : joinEnding(v, x.group(2)!);
    });
  }
  for (final dot in const [' · ', ' — ']) {
    if (s.contains(dot)) return s.split(dot).map(noticeInMalayalam).join(dot);
  }
  return _when(s) ?? _names(s) ?? s;
}

String _value(String slot, String v) => switch (slot[0]) {
      't' => noticeExact[v] ?? v,
      'x' => noticeInMalayalam(v),
      'm' => noticeMonths[v]!,
      'd' => _day(v),
      'u' || 'n' => _names(v) ?? v,
      _ => v,
    };

/// "24 Dec"
String _day(String v) {
  final p = v.split(' ');
  return '${int.parse(p[0])} ${noticeShortMonths[p[1]]}';
}

final RegExp _whenRe = RegExp(
    '^(now )?(?:(${noticeDays.keys.join('|')}) (\\d{1,2} (?:${noticeShortMonths.keys.join('|')})), )?(\\d{2}):(\\d{2}) (AM|PM)\$');

/// "Wed 24 Dec, 05:00 PM", "now Wed 24 Dec, 05:00 PM" or "05:00 PM".
String? _when(String s) {
  final m = _whenRe.firstMatch(s);
  if (m == null) return null;
  final hour = int.parse(m.group(4)!);
  final h = hour % 12 + (m.group(6) == 'PM' ? 12 : 0);
  final part = h < 4 ? 'രാത്രി' : h < 12 ? 'രാവിലെ' : h < 16 ? 'ഉച്ചയ്ക്ക്' : h < 19 ? 'വൈകിട്ട്' : 'രാത്രി';
  final day = m.group(2) == null ? '' : '${noticeDays[m.group(2)]}, ${_day(m.group(3)!)}, ';
  return '${m.group(1) == null ? '' : 'പുതിയ സമയം: '}$day$part $hour:${m.group(5)}';
}

final String _unitWords = noticeUnits.keys.join('|');
final RegExp _unitRe = RegExp('^(?:(DYFI|SFI) )?(?:((?:[A-Z][^ ,:]*)(?: [A-Z][^ ,:]*){0,4}) )?($_unitWords)\$');

/// "Amaravathi Branch", "Fort Kochi, Veli Branch", "K. P. Anil". Null when
/// it is not a name the app knows: then it may be something typed.
String? _names(String s) {
  if (s.contains(', ')) {
    final parts = s.split(', ').map(_names).toList();
    return parts.contains(null) ? null : parts.join(', ');
  }
  if (s == 'Kerala State Committee') return 'കേരള സംസ്ഥാന കമ്മിറ്റി';
  final u = _unitRe.firstMatch(s);
  if (u != null) {
    final place = u.group(2);
    return [
      if (u.group(1) != null) u.group(1),
      if (place != null) place == 'Kerala' ? 'കേരള' : _words(place) ?? place,
      noticeUnits[u.group(3)],
    ].join(' ');
  }
  return _words(s);
}

/// Every word known, or null.
String? _words(String s) {
  final words = s.split(' ');
  final out = <String>[];
  for (final w in words) {
    var t = mlNameWord(w);
    // The M in "Anoop M" is an initial.
    if (t == null && words.length > 1 && w.length == 1) {
      final initial = mlNameWord('$w.');
      if (initial != null) t = initial.substring(0, initial.length - 1);
    }
    if (t == null) return null;
    out.add(t);
  }
  return out.join(' ');
}

class _Notice {
  _Notice(this.regex, this.slots, this.target);
  final RegExp regex;
  final List<String> slots;
  final String target;
}

final RegExp _slot = RegExp(r'\{([a-z#]\d?)\}');
final RegExp _slotWithEnding = RegExp('\\{([a-z#]\\d?)\\}(?:-((?:ൽ നിന്ന)?[\u0D00-\u0D7F]+))?');

final List<_Notice> _patterns = [
  for (final e in noticePatterns.entries)
    _Notice(
      RegExp('^${e.key.splitMapJoin(_slot, onMatch: (m) => _shape(m.group(1)!), onNonMatch: RegExp.escape)}\$'),
      [for (final m in _slot.allMatches(e.key)) m.group(1)!],
      e.value,
    ),
];

String _shape(String slot) => switch (slot[0]) {
      '#' => r'(\d[\d,]*)',
      'm' => '(${noticeMonths.keys.join('|')})',
      'd' => '(\\d{1,2} (?:${noticeShortMonths.keys.join('|')}))',
      'u' => '((?:[A-Z][^ ,:]* ){0,6}(?:$_unitWords))',
      'n' => r'([^:]+?)',
      _ => r'([\s\S]+)',
    };
