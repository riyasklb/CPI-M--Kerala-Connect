// Malayalam translations, keyed by the English text shown in the app.
//
// How a string is translated (first match wins):
//   1. [_exact]: the whole string.
//   2. An English date such as "Jul 28, 2025".
//   3. [_patterns]: strings with changing parts. `{0}`, `{1}` stand for any
//      text and `{#0}`, `{#1}` for a number; the captured parts are
//      translated too, so names and places inside a sentence change as well.
//      An ending after a hyphen, `{0}-ലേക്ക്`, is joined to the name by
//      [joinEnding] (ml_endings.dart). Never write it with a space.
//   4. Several lines, or parts joined by " · ", are translated one by one.
//   5. [_words]: names and places made of known words ("K. P. Anil",
//      "Fort Kochi").
// Anything else is shown in English.
//
// A word with more than one meaning ("Open", "Done", "Report") has its most
// common meaning in [_exact] and the others in [mlByMeaning], used by [trAs].
//
// To add a translation, add the English text exactly as it appears on
// screen. Keep Malayalam short where space is tight (tabs, buttons, cards).

import 'ml_endings.dart';
import 'ml_strings_geo.dart';
import 'ml_strings_voters.dart';

String translateToMalayalam(String text) {
  if (text.isEmpty) return text;
  final cached = _cache[text];
  if (cached != null) return cached;
  final result = _translate(text, 0);
  if (_cache.length > 5000) _cache.clear();
  _cache[text] = result;
  return result;
}

final Map<String, String> _cache = {};

String _translate(String s, int depth) {
  final exact = _exact[s] ?? _lowerExact[s];
  if (exact != null) return exact;
  if (s.trim().isEmpty) return s;

  final date = _englishDate(s);
  if (date != null) return date;

  // "6 first visits · 4 to talk again" is two things: only a pattern that has
  // the dot itself may take the whole of it.
  final parts = s.contains(' · ');
  if (depth < 4) {
    for (final p in _compiled) {
      if (parts && !p.hasDot) continue;
      if (p.hint.isNotEmpty && !s.contains(p.hint)) continue;
      final m = p.regex.firstMatch(s);
      if (m == null) continue;
      final out = p.fill(m, depth);
      if (out != s) return out;
    }
  }

  if (s.contains('\n')) {
    return s.split('\n').map((l) => _translate(l, depth + 1)).join('\n');
  }
  if (s.contains(' · ')) {
    return s.split(' · ').map((l) => _translate(l, depth + 1)).join(' · ');
  }
  if (s.contains(' • ')) {
    return s.split(' • ').map((l) => _translate(l, depth + 1)).join(' • ');
  }
  if (s.contains(', ')) {
    final parts = s.split(', ');
    final done = parts.map((l) => _translate(l, depth + 1)).toList();
    var changed = true;
    for (var i = 0; i < parts.length; i++) {
      if (done[i] == parts[i] && !_isNumber(parts[i])) changed = false;
    }
    if (changed) return done.join(', ');
  }
  return _byWords(s) ?? s;
}

final RegExp _numberRe = RegExp(r'^[0-9][0-9,.]*%?$');
final RegExp _smallLetter = RegExp(r'^[a-z]');
bool _isNumber(String s) => _numberRe.hasMatch(s);

/// Small words that may follow a name: "Fort Kochi branch".
const Set<String> _afterName = {'branch', 'committee', 'secretary', 'members', 'taluk'};

/// "K. P. Anil", "Fort Kochi", "Amaravathi, Ward 2", "12 members": every
/// word known. For names and counts only. A sentence put together word by
/// word makes no sense ("Keep close" is not "keep" + "close"), so it stays
/// English until it has its own entry.
String? _byWords(String s) {
  final words = s.split(' ');
  final isCount = _isNumber(words.first);
  var translatedAny = false;
  final out = <String>[];
  for (final w in words) {
    if (w.isEmpty || _isNumber(w)) {
      out.add(w);
      continue;
    }
    var core = w;
    var tail = '';
    if (core.endsWith(',') || core.endsWith(';')) {
      tail = core.substring(core.length - 1);
      core = core.substring(0, core.length - 1);
    }
    if (!isCount && _smallLetter.hasMatch(core) && !_afterName.contains(core)) return null;
    // The M in "Anoop M" is an initial, not "male".
    final initial = words.length > 1 && core.length == 1 ? _words['$core.'] : null;
    final t = initial != null ? initial.substring(0, initial.length - 1) : _words[core] ?? _exact[core];
    if (t == null) return null;
    translatedAny = true;
    out.add('$t$tail');
  }
  return translatedAny ? out.join(' ') : null;
}

const Map<String, String> _monthIndex = {
  'Jan': 'ജനു', 'Feb': 'ഫെബ്രു', 'Mar': 'മാർച്ച്', 'Apr': 'ഏപ്രിൽ',
  'May': 'മേയ്', 'Jun': 'ജൂൺ', 'Jul': 'ജൂലൈ', 'Aug': 'ഓഗ',
  'Sep': 'സെപ്റ്റ', 'Oct': 'ഒക്ടോ', 'Nov': 'നവം', 'Dec': 'ഡിസം',
};

final RegExp _dateRe = RegExp(
    r'^(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) (\d{1,2}), (\d{4})$');

String? _englishDate(String s) {
  final m = _dateRe.firstMatch(s);
  if (m == null) return null;
  return '${m.group(2)} ${_monthIndex[m.group(1)]} ${m.group(3)}';
}

final Map<String, String> _lowerExact = {
  for (final e in _exact.entries)
    if (e.key.toLowerCase() != e.key) e.key.toLowerCase(): e.value,
};

class _Pattern {
  _Pattern(this.regex, this.names, this.target, this.hint, {required this.hasDot});

  final RegExp regex;
  final List<String> names;
  final String target;

  /// Made of several parts joined by a dot.
  final bool hasDot;

  /// Longest fixed part, to skip patterns quickly.
  final String hint;

  String fill(RegExpMatch m, int depth) {
    final values = <String, String>{
      for (var i = 0; i < names.length; i++)
        names[i]: names[i].startsWith('#') ? m.group(i + 1) ?? '' : _translate(m.group(i + 1) ?? '', depth + 1),
    };
    return target.replaceAllMapped(_slotWithEnding, (s) {
      final value = values[s.group(1)];
      if (value == null) return s.group(0)!;
      final ending = s.group(2);
      return ending == null ? value : joinEnding(value, ending);
    });
  }
}

final RegExp _unitName = RegExp(r'^\{0\} (?:(?:District|Area|Local) Committee|Branch)$');
final RegExp _slot = RegExp(r'\{(#?\d+)\}');

/// A slot and the ending written after it: `{0}-ലേക്ക്`, `{0}-ൽ നിന്ന്`.
final RegExp _slotWithEnding = RegExp('\\{(#?\\d+)\\}(?:-((?:ൽ നിന്ന)?[\u0D00-\u0D7F]+))?');

/// Most specific first: the pattern with the most fixed text wins, so
/// 'Opened {#0} of {#1} circulars sent' is tried before 'Opened {0}'.
/// Ties keep the order they are written in.
final List<_Pattern> _compiled = () {
  final entries = _patterns.entries.toList();
  // A committee's name comes last, so "From Kollam District Committee" is
  // "from" + the name, not "From Kollam" + "District Committee".
  int fixed(String k) => _unitName.hasMatch(k) ? 0 : k.replaceAll(_slot, '').length;
  final order = List<int>.generate(entries.length, (i) => i)
    ..sort((a, b) {
      final byFixed = fixed(entries[b].key).compareTo(fixed(entries[a].key));
      return byFixed != 0 ? byFixed : a.compareTo(b);
    });
  return [for (final i in order) _compile(entries[i].key, entries[i].value)];
}();

_Pattern _compile(String source, String target) {
  final names = <String>[];
  final buf = StringBuffer('^');
  var last = 0;
  var hint = '';
  for (final m in _slot.allMatches(source)) {
    final literal = source.substring(last, m.start);
    if (literal.length > hint.length) hint = literal;
    buf.write(RegExp.escape(literal));
    final name = m.group(1)!;
    names.add(name);
    buf.write(name.startsWith('#') ? r'([0-9][0-9,.]*(?:%|K| ?L| ?Cr| ലക്ഷം| കോടി)?)' : r'(.+?)');
    last = m.end;
  }
  final tail = source.substring(last);
  if (tail.length > hint.length) hint = tail;
  buf
    ..write(RegExp.escape(tail))
    ..write(r'$');
  return _Pattern(RegExp(buf.toString(), dotAll: true), names, target, hint.trim(), hasDot: source.contains(' · '));
}

// ---------------------------------------------------------------- patterns
// Specific patterns first; the general ones at the end.

final Map<String, String> _patterns = {
  'In {#0} days': 'ഇനി {#0} ദിവസം',
  'Booth {#0} added.': 'ബൂത്ത് {#0} ചേർത്തു.',
  'in {#0} days': 'ഇനി {#0} ദിവസം',
  'Page {#0} bookmarked.': 'പേജ് {#0} ബുക്ക്മാർക്ക് ചെയ്തു.',
  'Note on page {#0}': 'പേജ് {#0}-ലെ കുറിപ്പ്',
  '{#0} items': '{#0} ഇനങ്ങൾ',
  '{#0} pages': '{#0} പേജ്',
  '{#0} waiting': '{#0} കാത്തിരിക്കുന്നു',
  '{#0} not approved yet': '{#0} എണ്ണം അംഗീകരിച്ചിട്ടില്ല',
  'Waiting {#0}': 'കാത്തിരിക്കുന്നു {#0}',
  'Approved {#0}': 'അംഗീകരിച്ചവ {#0}',
  'Returned {#0}': 'തിരിച്ചയച്ചവ {#0}',
  'I added {#0}': 'ഞാൻ ചേർത്തവ {#0}',
  'Inside the book in {#0} places': 'പുസ്തകത്തിനുള്ളിൽ {#0} ഇടങ്ങളിൽ',
  'Page {#0}': 'പേജ് {#0}',
  'Page {#0} / {#1}': 'പേജ് {#0} / {#1}',
  'Given by {0}': '{0} നൽകിയത്',
  'With {0}': '{0} എന്നിവർക്കൊപ്പം',
  'Secretary, {0}': 'സെക്രട്ടറി, {0}',
  'Since {0}': '{0} മുതൽ',
  'Overdue · due {0}': 'വൈകി · {0}',
  'Overdue · {0}': 'വൈകി · {0}',
  '{#0} committee members can vote and will be notified': '{#0} കമ്മിറ്റി അംഗങ്ങൾക്ക് വോട്ട് ചെയ്യാം, അവരെ അറിയിക്കും',
  'Every member in {0} and below can vote': '{0}-ലെയും താഴെയുമുള്ള എല്ലാ അംഗങ്ങൾക്കും വോട്ട് ചെയ്യാം',
  '{#0} not voted yet': '{#0} പേർ ഇനിയും വോട്ട് ചെയ്തില്ല',
  'Reminded {0}': '{0}-ന് ഓർമ്മിപ്പിച്ചു',
  'Tie between {0}': '{0} തമ്മിൽ തുല്യം',
  'Decided: {0} ({#0} of {#1} votes)': 'തീരുമാനം: {0} ({#1}-ൽ {#0} വോട്ട്)',
  '{#0} members were reminded.': '{#0} അംഗങ്ങളെ ഓർമ്മിപ്പിച്ചു.',
  '{#0} of {#1} voted': '{#1} പേരിൽ {#0} പേർ വോട്ട് ചെയ്തു',
  '{#0} people on {0}': '{0}-ൽ {#0} പേർ',
  'Every member in {0} and the committees and branches under it': '{0}-ലെയും അതിന് താഴെയുള്ള കമ്മിറ്റികളിലെയും ബ്രാഞ്ചുകളിലെയും എല്ലാ അംഗങ്ങളും',
  'Read by {0} and the committees above': '{0}-ഉം മേൽകമ്മിറ്റികളും വായിക്കും',
  'Tell {0} how things are going here: the work done, issues in the area, and any help you need.': 'ഇവിടെ കാര്യങ്ങൾ എങ്ങനെ പോകുന്നു എന്ന് {0}-നെ അറിയിക്കുക: ചെയ്ത പ്രവർത്തനങ്ങൾ, പ്രദേശത്തെ പ്രശ്നങ്ങൾ, വേണ്ട സഹായം.',
  'Written by {0}': 'എഴുതിയത്: {0}',
  'of {#0} committees reported': '/ {#0} കമ്മിറ്റികൾ റിപ്പോർട്ട് ചെയ്തു',
  '{#0} serious': '{#0} ഗുരുതരം',
  '{#0} asking for help': '{#0} സഹായം ചോദിക്കുന്നു',
  '{#0} need attention': '{#0} ശ്രദ്ധ വേണം',
  '{#0} of {#1} reported · {#2} meetings held': '{#1}-ൽ {#0} റിപ്പോർട്ട് ചെയ്തു · {#2} യോഗങ്ങൾ നടന്നു',
  'People who can post for {0}': '{0}-നുവേണ്ടി പോസ്റ്റ് ചെയ്യാവുന്നവർ',
  'Goes to {0} and everything below it': '{0}-ലും താഴെയുള്ള എല്ലാ ഘടകങ്ങളിലും എത്തും',
  'Reaches members in every district, marked "from {0}"': 'എല്ലാ ജില്ലകളിലെയും അംഗങ്ങൾക്ക് എത്തും — "{0}-ൽ നിന്ന്" എന്ന് കാണിക്കും',
  'Members in every district will get it, marked "from {0}". They are notified now.': 'എല്ലാ ജില്ലകളിലെയും അംഗങ്ങൾക്ക് "{0}-ൽ നിന്ന്" എന്ന പേരോടെ എത്തും. ഉടൻ അറിയിപ്പ് പോകും.',
  'In {0} Branch': '{0} ബ്രാഞ്ചിൽ',
  'In {0} Local Committee': '{0} ലോക്കൽ കമ്മിറ്റിയിൽ',
  'In {0} Area Committee': '{0} ഏരിയ കമ്മിറ്റിയിൽ',
  'In {0} District Committee': '{0} ജില്ലാ കമ്മിറ്റിയിൽ',
  'Sent to {0}': '{0}-ലേക്ക് അയച്ചു',
  'Kerala State Committee and below': 'സംസ്ഥാന കമ്മിറ്റിയും താഴെയും',
  '{0} and below': '{0}-ഉം താഴെയും',
  'Transferred to {0}': '{0}-ലേക്ക് മാറ്റി',
  'From {0}': '{0}-ൽ നിന്ന്',
  'Fewer than {#0} members have a community recorded, so no breakdown is shown.': '{#0}-ൽ താഴെ അംഗങ്ങളുടെ സമുദായമേ രേഖപ്പെടുത്തിയിട്ടുള്ളൂ, അതിനാൽ വിഭജനം കാണിക്കുന്നില്ല.',
  'Other communities (fewer than {#0} each)': 'മറ്റ് സമുദായങ്ങൾ (ഓരോന്നും {#0}-ൽ താഴെ)',
  '{#0} not recorded': '{#0} പേരുടെ രേഖപ്പെടുത്തിയിട്ടില്ല',
  ...geoPatterns,
  // Quick polls & birthdays
  'Sent to {0} committees': '{0} കമ്മിറ്റികൾക്ക് അയച്ചു',
  '{#0} circulars': '{#0} സർക്കുലറുകൾ',
  'From the State Committee · {#0} still current': 'സംസ്ഥാന കമ്മിറ്റിയിൽ നിന്ന് · {#0} എണ്ണം നിലവിലുണ്ട്',
  'Circulars received': 'ലഭിച്ച സർക്കുലറുകൾ',
  '1 circular': '1 സർക്കുലർ',
  'Issued': 'അയച്ചു',
  '{#0} open to follow up': 'തുടർനടപടിക്ക് {#0} എണ്ണം',
  'Public issues': 'പൊതുജന പ്രശ്നങ്ങൾ',
  'Reported by the public': 'പൊതുജനങ്ങൾ അറിയിച്ചത്',
  'Tell your local branch about a problem in your area.': 'നിങ്ങളുടെ പ്രദേശത്തെ പ്രശ്നം പ്രാദേശിക ബ്രാഞ്ചിനെ അറിയിക്കുക.',
  'Something wrong in your area?': 'നിങ്ങളുടെ പ്രദേശത്ത് എന്തെങ്കിലും പ്രശ്നമുണ്ടോ?',
  'Report': 'റിപ്പോർട്ട്',
  '{#0} to follow up': '{#0} എണ്ണം തുടർനടപടിക്ക്',
  'From the public': 'പൊതുജനങ്ങളിൽ നിന്ന്',
  'Volunteers · issues': 'സന്നദ്ധപ്രവർത്തകർ · പ്രശ്നങ്ങൾ',
  'Volunteer offers and issues sent by people in your area.': 'നിങ്ങളുടെ പ്രദേശത്തെ ആളുകൾ അയച്ച സന്നദ്ധസേവന വാഗ്ദാനങ്ങളും പ്രശ്നങ്ങളും.',
  'Active member': 'സജീവ അംഗം',
  'Give your time in your area, or tell your branch about a local problem.': 'നിങ്ങളുടെ പ്രദേശത്ത് സമയം നൽകുക, അല്ലെങ്കിൽ ഒരു പ്രാദേശിക പ്രശ്നം ബ്രാഞ്ചിനെ അറിയിക്കുക.',
  '1 vote': '1 വോട്ട്',
  'turns {#0}': '{#0} വയസ്സ് തികയുന്നു',
  '{#0} votes': '{#0} വോട്ടുകൾ',
  '{#0}% of {#1} members': '{#1} അംഗങ്ങളിൽ {#0}%',
  'Closes in {#0} min': '{#0} മിനിറ്റിൽ അവസാനിക്കും',
  'Closes in {#0} h': '{#0} മണിക്കൂറിൽ അവസാനിക്കും',
  'Closes in {#0} days': '{#0} ദിവസത്തിൽ അവസാനിക്കും',
  'Answer {#0}': 'ഉത്തരം {#0}',
  'For everyone in {0}': '{0}-ലെ എല്ലാവർക്കും',
  '{#0} polls are waiting for your vote': '{#0} അഭിപ്രായ വോട്ടുകൾ നിങ്ങളെ കാത്തിരിക്കുന്നു',
  '{#0} waiting for your vote': '{#0} എണ്ണം നിങ്ങളുടെ വോട്ടിനായി',
  '{#0} voters': '{#0} വോട്ടർമാർ',
  '{#0} different house names': '{#0} വ്യത്യസ്ത വീട്ടുപേരുകൾ',
  'In {#0} booths': '{#0} ബൂത്തുകളിൽ',
  'Goes to {0}': '{0}-ലേക്ക് പോകും',
  'Your reports go to {0}': 'നിങ്ങളുടെ പരാതികൾ {0}-ലേക്ക് പോകും',
  '{#0} open from members': 'അംഗങ്ങളുടെ {#0} പരാതികൾ ബാക്കി',
  '{0} views': '{0} കാഴ്ചകൾ',
  // Home & login
  'Added to {0} tasks.': '{0} ചുമതലകളിൽ ചേർത്തു.',
  '{0} meeting': '{0} യോഗം',
  'Demo: no SMS is sent yet. Enter code {0}.':
      'ഡെമോ: ഇപ്പോൾ SMS അയയ്ക്കുന്നില്ല. {0} എന്ന കോഡ് നൽകുക.',
  'Welcome, {0}.': 'സ്വാഗതം, {0}.',
  'Resend OTP in {#0}s': '{#0} സെക്കൻഡിൽ വീണ്ടും',
  'Copied: {0}': 'പകർത്തി: {0}',
  '{0} • {#0} min read': '{0} • {#0} മിനിറ്റ് വായന',
  '{#0} min read': '{#0} മിനിറ്റ് വായന',
  'Read more on {0}': '{0}-ൽ കൂടുതൽ വായിക്കുക',
  'Add {#0} photos': '{#0} ഫോട്ടോകൾ ചേർക്കുക',

  // Donate
  'In the live app this step opens {0} to pay ₹{1} to the {2}, and then shows your receipt. No money has been taken.':
      'ആപ്പ് പൂർണ്ണമായി പ്രവർത്തനക്ഷമമാകുമ്പോൾ, {2}-ലേക്ക് ₹{1} അടയ്ക്കാൻ ഈ ഘട്ടത്തിൽ {0} തുറക്കും; തുടർന്ന് രസീത് കാണിക്കും. പണമൊന്നും ഈടാക്കിയിട്ടില്ല.',
  'Donate ₹{0}': '₹{0} സംഭാവന നൽകുക',

  // Public pages & volunteering
  'Sent to {0}. They will contact you.': '{0}-ലേക്ക് അയച്ചു. അവർ നിങ്ങളെ ബന്ധപ്പെടും.',
  'Thank you, {0}!': 'നന്ദി, {0}!',
  'Your offer has gone to {0}. Someone from the branch will call you on {1}.':
      'നിങ്ങളുടെ താൽപര്യം {0}-ലേക്ക് അയച്ചു. ബ്രാഞ്ചിൽ നിന്ന് ഒരാൾ {1} എന്ന നമ്പറിൽ വിളിക്കും.',
  'What we stand for · {#0}/{#1}': 'ഞങ്ങളുടെ നിലപാടുകൾ · {#0}/{#1}',

  // Voter help
  'You’re 17+. Apply now with Form 6 — your name can be added from the {0} qualifying date.':
      'നിങ്ങൾക്ക് 17 വയസ്സ് കഴിഞ്ഞു. ഇപ്പോൾ ഫോം 6 വഴി അപേക്ഷിക്കാം — {0} എന്ന യോഗ്യതാ തീയതി മുതൽ പേര് ചേർക്കും.',
  'You can apply in advance from {0} (your 17th birthday), and be added from the {1} qualifying date.':
      '{0} (17-ാം ജന്മദിനം) മുതൽ മുൻകൂട്ടി അപേക്ഷിക്കാം; {1} എന്ന യോഗ്യതാ തീയതി മുതൽ പേര് ചേർക്കും.',
  'Form {0}': 'ഫോം {0}',

  // Organisation: membership & volunteers
  'Nothing waiting in {0}.': '{0}-ൽ ഒന്നും കാത്തിരിക്കുന്നില്ല.',
  '{#0} waiting in the branches under {0}.': '{0}-ന് കീഴിലെ ബ്രാഞ്ചുകളിൽ {#0} എണ്ണം കാത്തിരിക്കുന്നു.',
  'No new volunteers in {0}.': '{0}-ൽ പുതിയ സന്നദ്ധ പ്രവർത്തകരില്ല.',
  '{#0} new volunteer to call back.': '{#0} പുതിയ സന്നദ്ധ പ്രവർത്തകനെ തിരികെ വിളിക്കാനുണ്ട്.',
  '{#0} new volunteers to call back.': '{#0} പുതിയ സന്നദ്ധ പ്രവർത്തകരെ തിരികെ വിളിക്കാനുണ്ട്.',
  'No open issues in {0}.': '{0}-ൽ തീർപ്പാകാത്ത പരാതികളില്ല.',
  '{#0} unread': '{#0} വായിക്കാത്തവ',
  'Only {0} or the {1} secretary can update this task.': '{0}-നോ {1} സെക്രട്ടറിക്കോ മാത്രമേ ഈ ചുമതല പുതുക്കാനാകൂ.',
  'Only the secretary of {0} can reply for it.': '{0}-ന്റെ സെക്രട്ടറിക്ക് മാത്രമേ ഇതിന് മറുപടി നൽകാനാകൂ.',
  '{#0} open issue to follow up.': '{#0} പരാതിയിൽ തുടർനടപടി വേണം.',
  '{#0} open issues to follow up.': '{#0} പരാതികളിൽ തുടർനടപടി വേണം.',
  'It has gone to {0}. The branch secretary will contact you on {1}.':
      'അപേക്ഷ {0}-ലേക്ക് അയച്ചു. ബ്രാഞ്ച് സെക്രട്ടറി {1} എന്ന നമ്പറിൽ ബന്ധപ്പെടും.',
  'Approve {0}?': '{0}-നെ അംഗീകരിക്കണോ?',
  'Decline {0}?': '{0}-ന്റെ അപേക്ഷ നിരസിക്കണോ?',
  '{0} approved.': '{0}-നെ അംഗീകരിച്ചു.',
  '{0} marked as not approved.': '{0}-ന്റെ അപേക്ഷ അംഗീകരിച്ചില്ല.',
  'No applications waiting in {0}.': '{0}-ൽ അപേക്ഷകളൊന്നും കാത്തിരിക്കുന്നില്ല.',
  '{#0} yrs': '{#0} വയസ്സ്',
  'Recommended: {0}': 'ശുപാർശ: {0}',
  'Call {0} (demo)': '{0} വിളിക്കുക (ഡെമോ)',
  'Renewed for {#0}': '{#0}-ലേക്ക് പുതുക്കി',
  'Renew for {#0}': '{#0}-ലേക്ക് പുതുക്കുക',

  // Organisation: tiles & lists
  'Secretary: {0}': 'സെക്രട്ടറി: {0}',
  'Meets {0}': 'യോഗം: {0}',
  'All {#0} decisions done': 'എല്ലാ {#0} തീരുമാനങ്ങളും നടപ്പാക്കി',
  '{#0} of {#1} decisions done': '{#1}-ൽ {#0} തീരുമാനങ്ങൾ നടപ്പാക്കി',
  '{#0} of {#1} tasks completed': '{#1}-ൽ {#0} ചുമതലകൾ പൂർത്തിയായി',
  '{#0} of {#1} replied': '{#1}-ൽ {#0} മറുപടി നൽകി',
  '{#0} of {#1} done': '{#1}-ൽ {#0} പൂർത്തിയായി',
  '{#0}/{#1} replied': '{#1}-ൽ {#0} മറുപടി',
  'Mark as {0}': '{0} എന്ന് രേഖപ്പെടുത്തുക',
  'Overdue': 'വൈകിയവ',
  'Due {0}': 'അവസാന തീയതി {0}',
  'due {0}': 'അവസാന തീയതി {0}',
  'Decided at the {0} meeting': '{0}-ലെ യോഗത്തിൽ തീരുമാനിച്ചത്',
  'Passed on from {0}': '{0}-ൽ നിന്ന് കൈമാറിയത്',
  'Passed down to {#0} more units': '{#0} ഘടകങ്ങളിലേക്ക് കൂടി കൈമാറി',
  'Passed on to {#0} {0}.': '{#0} {0}-ലേക്ക് കൈമാറി.',
  'Passed on to {#0} {0}': '{#0} {0}-ലേക്ക് കൈമാറി',
  'Pass on to {0}': '{0}-ലേക്ക് കൈമാറുക',
  'Circular from {0}': '{0}-ൽ നിന്നുള്ള സർക്കുലർ',
  'Circular sent to {#0} {0}.': 'സർക്കുലർ {#0} {0}-ലേക്ക് അയച്ചു.',
  'Reminder sent to {#0} {0} (demo).': '{#0} {0}-ലേക്ക് ഓർമ്മപ്പെടുത്തൽ അയച്ചു (ഡെമോ).',
  'Remind {#0} {0}': '{#0} {0}-നെ ഓർമ്മിപ്പിക്കുക',
  'Issued {0}': '{0} പുറപ്പെടുവിച്ചു',
  'Reply by {0}': '{0}-നകം മറുപടി',
  'Replied {0}': '{0} മറുപടി നൽകി',
  'Goes to all {#0} {0} under this committee': 'ഈ കമ്മിറ്റിക്ക് കീഴിലെ എല്ലാ {#0} {0}-ലേക്കും പോകും',
  'Follow up: {0}': 'തുടർനടപടി: {0}',
  'Minutes saved. {#0} decision was sent to members as tasks.':
      'മിനിറ്റ്സ് സേവ് ചെയ്തു. {#0} തീരുമാനം ചുമതലയായി അംഗത്തിന് അയച്ചു.',
  'Minutes saved. {#0} decisions were sent to members as tasks.':
      'മിനിറ്റ്സ് സേവ് ചെയ്തു. {#0} തീരുമാനങ്ങൾ ചുമതലകളായി അംഗങ്ങൾക്ക് അയച്ചു.',
  'Meeting scheduled for {0}.': '{0}-ന് യോഗം നിശ്ചയിച്ചു.',
  'Showing {0}': '{0} കാണിക്കുന്നു',
  'No {0} added yet': '{0} ഇതുവരെ ചേർത്തിട്ടില്ല',
  '{#0} {0} reports to this committee': '{#0} {0} ഈ കമ്മിറ്റിക്ക് കീഴിൽ',
  '{#0} {0} report to this committee': '{#0} {0} ഈ കമ്മിറ്റിക്ക് കീഴിൽ',
  '{#0} members in this branch': 'ഈ ബ്രാഞ്ചിൽ {#0} അംഗങ്ങൾ',
  '{#0} members on this committee': 'ഈ കമ്മിറ്റിയിൽ {#0} അംഗങ്ങൾ',
  'Also {0}': 'കൂടാതെ {0}',
  'since {0}': '{0} മുതൽ',
  'Member since {0}': '{0} മുതൽ അംഗം',
  'Party member since {0}': '{0} മുതൽ പാർട്ടി അംഗം',
  'In {0} and the units below it.': '{0}-ലും താഴെയുള്ള ഘടകങ്ങളിലും.',
  'Contact {#0}': '{#0} പേർ',
  '{#0} to review': '{#0} അപേക്ഷകൾ',
  '{0} under you': '{0} നിങ്ങൾക്ക് കീഴിൽ',
  'Search within {0}': '{0}-ൽ തിരയുക',
  'Across {#0} units in {0}': '{0}-ലെ {#0} ഘടകങ്ങളിലായി',
  'Now viewing as {0}, member of {1}': '{1} അംഗം {0} ആയി കാണുന്നു',
  'You can follow everything in {0}. The secretary schedules meetings, records minutes and replies to circulars; you update the tasks given to you.':
      '{0}-ലെ എല്ലാ കാര്യങ്ങളും നിങ്ങൾക്ക് കാണാം. യോഗം നിശ്ചയിക്കുന്നതും മിനിറ്റ്സ് രേഖപ്പെടുത്തുന്നതും സർക്കുലറുകൾക്ക് മറുപടി നൽകുന്നതും സെക്രട്ടറിയാണ്; നിങ്ങൾക്ക് നൽകിയ ചുമതലകൾ നിങ്ങൾ പുതുക്കുക.',
  'Now viewing as {0}, {1}': '{0} ({1}) ആയി കാണുന്നു',
  'Call {0}': '{0}-നെ വിളിക്കുക',
  'WhatsApp {0}': '{0}-ന് വാട്സ്ആപ്പ്',
  'With real member records this will call {0} from your phone. Sample members have no phone numbers.':
      'യഥാർത്ഥ അംഗ വിവരങ്ങൾ ചേർത്താൽ ഇവിടെ നിന്ന് {0}-നെ ഫോണിൽ വിളിക്കാം. മാതൃകാ അംഗങ്ങൾക്ക് ഫോൺ നമ്പറില്ല.',
  'With real member records this will open a WhatsApp chat with {0}. Sample members have no phone numbers.':
      'യഥാർത്ഥ അംഗ വിവരങ്ങൾ ചേർത്താൽ ഇവിടെ നിന്ന് {0}-മായി WhatsApp ചാറ്റ് തുറക്കാം. മാതൃകാ അംഗങ്ങൾക്ക് ഫോൺ നമ്പറില്ല.',
  'With real member records this will start a text message to {0}. Sample members have no phone numbers.':
      'യഥാർത്ഥ അംഗ വിവരങ്ങൾ ചേർത്താൽ ഇവിടെ നിന്ന് {0}-ന് SMS അയയ്ക്കാം. മാതൃകാ അംഗങ്ങൾക്ക് ഫോൺ നമ്പറില്ല.',

  // Sample organisation data
  'Kerala State Committee': 'കേരള സംസ്ഥാന കമ്മിറ്റി',
  '{0} District Committee office': '{0} ജില്ലാ കമ്മിറ്റി ഓഫീസ്',
  '{0} Area Committee office': '{0} ഏരിയ കമ്മിറ്റി ഓഫീസ്',
  '{0} Local Committee office': '{0} ലോക്കൽ കമ്മിറ്റി ഓഫീസ്',
  '{0} District Committee': '{0} ജില്ലാ കമ്മിറ്റി',
  '{0} Area Committee': '{0} ഏരിയ കമ്മിറ്റി',
  '{0} Local Committee': '{0} ലോക്കൽ കമ്മിറ്റി',
  '{0} Branch': '{0} ബ്രാഞ്ച്',
  'Community hall, {0}': 'കമ്മ്യൂണിറ്റി ഹാൾ, {0}',
  'Branch members of {0}': '{0} ബ്രാഞ്ച് അംഗങ്ങൾ',
  'Two members of {0} branch': '{0} ബ്രാഞ്ചിലെ രണ്ട് അംഗങ്ങൾ',
  'Public issue from {0}: {1}': '{0} അറിയിച്ച പൊതുപ്രശ്നം: {1}',

  // Counts (general, keep last)
  '{#0} members': '{#0} അംഗങ്ങൾ',
  '{#0} people': '{#0} പേർ',
  '{#0} open': '{#0} ബാക്കി',
  '{#0} overdue': '{#0} വൈകി',
  '{#0} taken': '{#0} എടുത്തു',
  '{#0} shown': '{#0} എണ്ണം',
  '{#0} coming up': '{#0} വരാനിരിക്കുന്നു',
  '{#0} awaiting reply': '{#0} മറുപടി കാത്തിരിക്കുന്നു',
  '{#0} unit': '{#0} ഘടകം',
  '{#0} units': '{#0} ഘടകങ്ങൾ',
  '{#0} decision': '{#0} തീരുമാനം',
  '{#0} decisions': '{#0} തീരുമാനങ്ങൾ',
  '{#0} / {#1}': '{#0} / {#1}',
  'No. {0}': 'നമ്പർ {0}',
  'Sent {0}': '{0} അയച്ചു',
  '{0} {#0}': '{0} {#0}',
  '{#0} {0}': '{#0} {0}',
  // ---- Explore the party (visitors)
  '{#0} districts':
      '{#0} ജില്ലകൾ',
  '{#0} area committees':
      '{#0} ഏരിയ കമ്മിറ്റികൾ',
  '{0} ({#0})':
      '{0} ({#0})',
  '{#0} lakh':
      '{#0} ലക്ഷം',
  // ---- Branch picker
  '{#0} branches':
      '{#0} ബ്രാഞ്ചുകൾ',
  // ---- District tiles
  '{#0} areas':
      '{#0} ഏരിയകൾ',
  // ---- Kerala map
  'District Secretary · {0}':
      'ജില്ലാ സെക്രട്ടറി · {0}',
  // ---- Public forms: issue, volunteer, donate
  'Your report has gone to {0}. A party worker will call you on +91 {#0}.':
      'നിങ്ങളുടെ റിപ്പോർട്ട് {0}-ലേക്ക് അയച്ചു. ഒരു പാർട്ടി പ്രവർത്തകൻ +91 {#0} എന്ന നമ്പറിൽ നിങ്ങളെ വിളിക്കും.',
  'Your offer has gone to {0}. Someone from the branch will call you on +91 {#0}.':
      'നിങ്ങളുടെ താൽപ്പര്യം {0}-ലേക്ക് അയച്ചു. ബ്രാഞ്ചിൽ നിന്ന് ഒരാൾ +91 {#0} എന്ന നമ്പറിൽ വിളിക്കും.',
  // ---- Member records: add, edit, transfer, status, positions
  '{0} added to the rolls.':
      '{0} പട്ടികയിൽ ചേർത്തു.',
  'Transfer {0}?':
      '{0}-നെ മാറ്റണോ?',
  'Position on {0}':
      '{0}-ലെ സ്ഥാനം',
  'Take off {0}':
      '{0}-ൽ നിന്ന് ഒഴിവാക്കുക',
  'Add to {0}':
      '{0}-ൽ ചേർക്കുക',
  // ---- Party Organisation, phase 1
  'Point {#0}':
      'പോയിന്റ് {#0}',
  'Save minutes · {#0} tasks':
      'മിനിറ്റ്സ് സേവ് ചെയ്യുക · {#0} ചുമതലകൾ',
  'Save minutes · {#0} task':
      'മിനിറ്റ്സ് സേവ് ചെയ്യുക · {#0} ചുമതല',
  // ---- Adding a member who is already in the app
  'Already in the app: {0}':
      'ആപ്പിൽ ഇതിനകം ഉണ്ട്: {0}',
  'Move to {0}':
      '{0}-ലേക്ക് മാറ്റുക',
  'New member for {0}':
      '{0}-ൽ പുതിയ അംഗം',
  '{0} moved to {1}.':
      '{0}-നെ {1}-ലേക്ക് മാറ്റി.',
  '{0} added to {1}.':
      '{0}-നെ {1}-ൽ ചേർത്തു.',
  'Now in {0}':
      'ഇപ്പോൾ {0}-ൽ',
  'No mobile number on record for {0}.':
      '{0}-ന്റെ മൊബൈൽ നമ്പർ രേഖയിലില്ല.',
  'Member since {#0}':
      '{#0} മുതൽ അംഗം',
  'since {#0}':
      '{#0} മുതൽ',
  '{0} approved and added to the branch.':
      '{0}-ന്റെ അപേക്ഷ അംഗീകരിച്ച് ബ്രാഞ്ചിൽ ചേർത്തു.',
  '{0}’s membership renewed.':
      '{0}-ന്റെ അംഗത്വം പുതുക്കി.',
  'This mobile number already belongs to a member ({0}). Check with the applicant.':
      'ഈ മൊബൈൽ നമ്പർ ഇതിനകം ഒരു അംഗത്തിന്റേതാണ് ({0}). അപേക്ഷകനോട് ചോദിക്കുക.',
  // ---- State circulars
  'Reply in {#0} days':
      '{#0} ദിവസത്തിനകം മറുപടി',
  'Overdue by {#0} days':
      '{#0} ദിവസം വൈകി',
  'Edited · v{#0}':
      'തിരുത്തി · പതിപ്പ് {#0}',
  'From the State Committee to {0}.':
      'സംസ്ഥാന കമ്മിറ്റിയിൽ നിന്ന് {0} സെക്രട്ടറിക്ക്.',
  'Reaches the secretaries of up to {#0} committees at once':
      'ഒറ്റയടിക്ക് {#0} വരെ കമ്മിറ്റികളുടെ സെക്രട്ടറിമാരിലേക്ക് എത്തും',
  'It goes to the secretaries of {#0} committees now. You can edit it later; every version is kept.':
      'ഇത് ഇപ്പോൾ {#0} കമ്മിറ്റികളുടെ സെക്രട്ടറിമാർക്ക് ലഭിക്കും. പിന്നീട് തിരുത്താം; എല്ലാ പതിപ്പുകളും സൂക്ഷിക്കും.',
  'Saved as version {#0}.':
      'പതിപ്പ് {#0} ആയി സേവ് ചെയ്തു.',
  'Circular sent to {#0} committees.':
      'സർക്കുലർ {#0} കമ്മിറ്റികൾക്ക് അയച്ചു.',
  'Editing {0}':
      '{0} തിരുത്തുന്നു',
  '{#0} words':
      '{#0} വാക്കുകൾ',
  'Goes to {#0} committee secretaries.':
      '{#0} കമ്മിറ്റി സെക്രട്ടറിമാർക്ക് ലഭിക്കും.',
  'Save version {#0}':
      'പതിപ്പ് {#0} സേവ് ചെയ്യുക',
  'Send to {#0} committees':
      '{#0} കമ്മിറ്റികൾക്ക് അയയ്ക്കുക',
  'Version {#0}':
      'പതിപ്പ് {#0}',
  'The secretaries of all {0} committees':
      'എല്ലാ {0} കമ്മിറ്റികളുടെയും സെക്രട്ടറിമാർക്ക്',
  'To: {0}':
      'സ്വീകർത്താക്കൾ: {0}',
  'Please acknowledge and report action by {0}.':
      '{0}-നകം കൈപ്പറ്റൽ അറിയിക്കുകയും നടപടി റിപ്പോർട്ട് ചെയ്യുകയും ചെയ്യുക.',
  '{#0} of {#1} committees replied':
      '{#1} കമ്മിറ്റികളിൽ {#0} എണ്ണം മറുപടി നൽകി',
  'All {#0}':
      'എല്ലാം {#0}',
  'Not replied {#0}':
      'മറുപടി ഇല്ല {#0}',
  'Acknowledged {#0}':
      'കൈപ്പറ്റി {#0}',
  'Acted on {#0}':
      'നടപടി സ്വീകരിച്ചു {#0}',
  'Opened {0}':
      '{0}-ന് തുറന്നു',
  'Issued to {0}':
      '{0}-ലേക്ക് അയച്ചു',
  'Edited: {0}':
      'തിരുത്തി: {0}',
  '{0} opened it':
      '{0} തുറന്നു',
  '{0} acknowledged':
      '{0} കൈപ്പറ്റൽ അറിയിച്ചു',
  '{0} acted on it':
      '{0} നടപടി സ്വീകരിച്ചു',
  '{0} withdrew its reply':
      '{0} മറുപടി പിൻവലിച്ചു',
  'Hide version {#0}':
      'പതിപ്പ് {#0} മറയ്ക്കുക',
  'Show version {#0}':
      'പതിപ്പ് {#0} കാണുക',
  'Reply for {0}':
      '{0}-നുവേണ്ടി മറുപടി',
  // ---- Circulars one way (seen, due by)
  'Due in {#0} days':
      '{#0} ദിവസത്തിനകം',
  'Was due {0}':
      '{0}-ന് ആയിരുന്നു',
  'Seen by {#0} of {#1} committees':
      '{#1} കമ്മിറ്റികളിൽ {#0} എണ്ണം കണ്ടു',
  'Due by {0}':
      '{0}-നകം പൂർത്തിയാക്കണം',
  'To be carried out by {0}.':
      '{0}-നകം നടപ്പാക്കണം.',
  'Seen {#0}':
      'കണ്ടു {#0}',
  'Not seen yet {#0}':
      'കണ്ടിട്ടില്ല {#0}',
  'Read {0}':
      'വായിച്ചത് {0}',
  '{#0} new':
      '{#0} പുതിയത്',
  // ---- Official committee counts
  '{#0} of these are set up in the app so far; the rest receive it once their secretary is added.':
      'ഇവയിൽ {#0} എണ്ണമാണ് ഇതുവരെ ആപ്പിൽ ചേർത്തിട്ടുള്ളത്; ബാക്കിയുള്ളവയ്ക്ക് അവയുടെ സെക്രട്ടറിയെ ചേർക്കുന്നതോടെ ലഭിക്കും.',
  // ---- Circular compose redesign
  'Still needed: {0}':
      'ഇനിയും വേണ്ടത്: {0}',
  'Already sent to {#0} committees. Who receives it cannot be changed.':
      'ഇതിനകം {#0} കമ്മിറ്റികൾക്ക് അയച്ചു. സ്വീകർത്താക്കളെ മാറ്റാനാവില്ല.',
  'Party count, {0} ({1})':
      'പാർട്ടിയുടെ കണക്ക്, {0} ({1})',
  'Only {#0} of these committees are set up in the app yet, so only they receive it now. The others get it once their secretary is added.':
      'ഇവയിൽ {#0} കമ്മിറ്റികൾ മാത്രമേ ഇതുവരെ ആപ്പിൽ ചേർത്തിട്ടുള്ളൂ; അവയ്ക്കാണ് ഇപ്പോൾ ലഭിക്കുക. മറ്റുള്ളവയ്ക്ക് അവയുടെ സെക്രട്ടറിയെ ചേർക്കുന്നതോടെ ലഭിക്കും.',
  '{#0} committee secretaries':
      '{#0} കമ്മിറ്റി സെക്രട്ടറിമാർ',
  'Complete by {0}':
      '{0}-നകം പൂർത്തിയാക്കണം',
  '{#0} seen':
      '{#0} കണ്ടു',
  'delivered to {#0}':
      '{#0} കമ്മിറ്റികൾക്ക് ലഭിച്ചു',
  '{#0} of {#1} have opened it':
      '{#1} പേരിൽ {#0} പേർ തുറന്നു',
  'Delivered to {#0} committees in the app':
      'ആപ്പിലുള്ള {#0} കമ്മിറ്റികൾക്ക് ലഭിച്ചു',
  // ---- Circular drafts, attachments, search, sharing, alerts
  '{#0} NEW CIRCULARS':
      '{#0} പുതിയ സർക്കുലറുകൾ',
  '+{#0} more':
      '+{#0} കൂടി',
  'New circular: {0}':
      'പുതിയ സർക്കുലർ: {0}',
  '{#0} attachments':
      '{#0} ഫയലുകൾ',
  'Attachments ({#0})':
      'ഫയലുകൾ ({#0})',
  '{#0} drafts not sent yet':
      'അയയ്ക്കാത്ത {#0} ഡ്രാഫ്റ്റുകൾ',
  '{#0} files':
      '{#0} ഫയലുകൾ',
  'No circular matches “{0}”.':
      '“{0}” എന്നതുമായി ചേരുന്ന സർക്കുലർ ഇല്ല.',
  // ---- Meetings switched off
  'You can follow everything in {0}. The secretary receives the State circulars and keeps the member records.':
      '{0}-ലെ എല്ലാ കാര്യങ്ങളും നിങ്ങൾക്ക് കാണാം. സംസ്ഥാന സർക്കുലറുകൾ സ്വീകരിക്കുന്നതും അംഗങ്ങളുടെ രേഖകൾ സൂക്ഷിക്കുന്നതും സെക്രട്ടറിയാണ്.',
  // ---- Dashboard redesign
  '{#0} to contact':
      '{#0} പേരെ ബന്ധപ്പെടാം',
  '{#0} waiting for review':
      '{#0} പരിശോധനയ്ക്ക്',
  'Reading by {0}':
      '{0} തിരിച്ചുള്ള വായന',
  'Party count, {0} ({1}) · {#2} set up in the app so far':
      'പാർട്ടിയുടെ കണക്ക്, {0} ({1}) · ഇതുവരെ ആപ്പിൽ {#2}',
  'Sent {0} · {1}':
      '{0} അയച്ചു · {1}',
  '{#0} of {#1} committees have opened it':
      '{#1} കമ്മിറ്റികളിൽ {#0} എണ്ണം തുറന്നു',
  '{#0} sent this year':
      'ഈ വർഷം {#0} അയച്ചു',
  '{#0} still current':
      '{#0} നിലവിലുള്ളവ',
  '{#0} drafts waiting':
      '{#0} ഡ്രാഫ്റ്റുകൾ ബാക്കി',
  '{#0} new circulars':
      '{#0} പുതിയ സർക്കുലറുകൾ',
  '{#0} from the State Committee · {#1} still current':
      'സംസ്ഥാന കമ്മിറ്റിയിൽ നിന്ന് {#0} · {#1} നിലവിലുള്ളവ',
  'Opened {#0} of {#1} circulars sent':
      'അയച്ച {#1}-ൽ {#0} തുറന്നു',
  // ---- Kerala reading map
  'Opened {#0} of {#1}':
      '{#1}-ൽ {#0} തുറന്നു',
  'Only {0}':
      '{0} മാത്രം',
  // ---- Compact counts and clearer labels
  'Sent in {#0}':
      '{#0}-ൽ അയച്ചത്',
  'Reaches up to {#0} committee secretaries at once':
      'ഒറ്റയടിക്ക് {#0} വരെ കമ്മിറ്റി സെക്രട്ടറിമാരിലെത്തും',
  'Party figures · {0}':
      'പാർട്ടി കണക്ക് · {0}',
  '{#0} opened circulars':
      '{#0} സർക്കുലറുകൾ തുറന്നു',
  // ---- Premium Party and Circulars screens
  '{#0} of {#1} committees':
      '{#1}-ൽ {#0} കമ്മിറ്റികൾ',
  '{#0} still to open it':
      '{#0} എണ്ണം ഇനിയും തുറക്കാനുണ്ട്',
  'Show all {#0}':
      'എല്ലാം കാണിക്കുക ({#0})',
  // News & Media (14 Dec 2026).
  '{#0} channels': '{#0} ചാനലുകൾ',
  '{#0} min ago': '{#0} മിനിറ്റ് മുമ്പ്',
  '{#0} h ago': '{#0} മണിക്കൂർ മുമ്പ്',
  '{0} has no new videos yet.': '{0} — പുതിയ വീഡിയോകൾ ഇതുവരെയില്ല.',
  'No headlines from {0}': '{0} — തലക്കെട്ടുകളില്ല',

  // ---- Texts that had no Malayalam (24 December 2026)
  'You can follow everything in {0}. The secretary schedules meetings, records minutes and reads the State circulars.': '{0}: ഇവിടത്തെ എല്ലാ കാര്യങ്ങളും നിങ്ങൾക്ക് കാണാം. യോഗം വിളിക്കുന്നതും മിനിറ്റ്സ് എഴുതുന്നതും സംസ്ഥാന സർക്കുലറുകൾ വായിക്കുന്നതും സെക്രട്ടറിയാണ്.',
  'The secretaries of all {0}': 'സെക്രട്ടറിമാർ: എല്ലാ {0}',
  'Updated · version {#0}': 'പുതുക്കി · പതിപ്പ് {#0}',
  'Updated on {0} · version {#0}': '{0}-ന് പുതുക്കി · പതിപ്പ് {#0}',
  '{0} in the CPI(M) Kerala Connect app.': '{0}, സി.പി.ഐ(എം) കേരള കണക്ട് ആപ്പിൽ.',
  'They move to {0} ({1}). Their positions on other committees stay as they are.': 'ഇവർ {0} ({1}) എന്നതിലേക്ക് മാറും. മറ്റ് കമ്മിറ്റികളിലെ സ്ഥാനങ്ങൾ അതേപടി തുടരും.',
  '{0} transferred to {1}.': '{0}: {1} എന്നതിലേക്ക് മാറ്റി.',
  '{0} taken off {1}.': '{0}: {1} എന്നതിൽ നിന്ന് ഒഴിവാക്കി.',

  // ---- Voter pages (last, so they win)
  ...voterPatterns,
};

// ------------------------------------------------------------- exact strings

final Map<String, String> _exact = {
  // DYFI / SFI space
  // DYFI / SFI meetings and reports (party way)
  'Attendance not marked': 'ഹാജർ രേഖപ്പെടുത്തിയിട്ടില്ല',
  'Committees above can read this. Only "Serious" or help needed sends them a notification.': 'മേൽകമ്മിറ്റികൾക്ക് ഇത് വായിക്കാം. "ഗുരുതരം" അല്ലെങ്കിൽ സഹായം ആവശ്യപ്പെട്ടാൽ മാത്രം അവർക്ക് അറിയിപ്പ് പോകും.',
  'Help needed from above (optional)': 'മുകളിൽ നിന്ന് വേണ്ട സഹായം (നിർബന്ധമില്ല)',
  'How things are going': 'കാര്യങ്ങൾ എങ്ങനെ പോകുന്നു',
  'Latest note of this committee': 'ഈ കമ്മിറ്റിയുടെ അവസാന കുറിപ്പ്',
  'Meetings and attendance': 'യോഗങ്ങളും ഹാജറും',
  'Meetings of this committee': 'ഈ കമ്മിറ്റിയുടെ യോഗങ്ങൾ',
  'Meetings, attendance and the committees below': 'യോഗങ്ങൾ, ഹാജർ, താഴെയുള്ള കമ്മിറ്റികൾ',
  'Met': 'യോഗം ചേർന്നത്',
  'No note yet': 'കുറിപ്പ് ഇല്ല',
  'On leave': 'അവധി',
  'Tap a name: present → absent → on leave': 'പേരിൽ അമർത്തുക: ഹാജർ → ഹാജരില്ല → അവധി',
  'The committee has not met in 2 months': 'കമ്മിറ്റി 2 മാസമായി യോഗം ചേർന്നിട്ടില്ല',
  'The words are read by the area secretary and the DYFI / SFI in-charge.': 'വിശദാംശങ്ങൾ ഏരിയ സെക്രട്ടറിയും DYFI / SFI ചുമതലക്കാരനും വായിക്കും.',
  'To follow up': 'തുടർനടപടി വേണ്ടത്',
  'Written by': 'എഴുതിയത്',
  'came': 'പേർ പങ്കെടുത്തു',
  'committees or units without a secretary': 'സെക്രട്ടറിയില്ലാത്ത കമ്മിറ്റികൾ / യൂണിറ്റുകൾ',
  'committees with no meeting in 2 months': 'കമ്മിറ്റികൾ 2 മാസമായി യോഗം ചേർന്നിട്ടില്ല',
  'days ago': 'ദിവസം മുമ്പ്',
  'meetings not marked as held': 'യോഗങ്ങൾ നടന്നതായി രേഖപ്പെടുത്തിയിട്ടില്ല',
  'meetings without attendance': 'യോഗങ്ങളുടെ ഹാജർ രേഖപ്പെടുത്തിയിട്ടില്ല',
  'met in the last 2 months': 'കഴിഞ്ഞ 2 മാസത്തിൽ യോഗം ചേർന്നു',
  'need your attention': 'ശ്രദ്ധ വേണ്ടത്',
  'today': 'ഇന്ന്',
  'units held something': 'യൂണിറ്റുകൾ പരിപാടി നടത്തി',
  'units with nothing in 30 days': 'യൂണിറ്റുകൾ 30 ദിവസമായി ഒന്നും നടത്തിയിട്ടില്ല',
  'yesterday': 'ഇന്നലെ',
  'Write the note': 'കുറിപ്പ് എഴുതുക',
  'Saved. The committee above has been told.': 'സേവ് ചെയ്തു. മേൽകമ്മിറ്റിയെ അറിയിച്ചു.',
  'Saved. Committees above can read it.': 'സേവ് ചെയ്തു. മേൽകമ്മിറ്റികൾക്ക് വായിക്കാം.',
  'Tap to see who was away or correct it': 'ആരൊക്കെ വന്നില്ല എന്ന് കാണാനോ തിരുത്താനോ അമർത്തുക',
  'Marked by the committee': 'കമ്മിറ്റി രേഖപ്പെടുത്തിയത്',
  'Everyone starts as present. Tap only those who were away.': 'എല്ലാവരും ഹാജർ എന്ന് തുടങ്ങും. വരാത്തവരുടെ പേരിൽ മാത്രം അമർത്തുക.',
  'The committee marks it': 'കമ്മിറ്റി രേഖപ്പെടുത്തും',
  'Write a short note after the meeting: how things are going, issues, help needed. Committees above read it.': 'യോഗത്തിന് ശേഷം ഒരു ചെറിയ കുറിപ്പ് എഴുതുക: കാര്യങ്ങൾ എങ്ങനെ, പ്രശ്നങ്ങൾ, വേണ്ട സഹായം. മേൽകമ്മിറ്റികൾ വായിക്കും.',
  'The secretary writes a short note after the meeting.': 'യോഗത്തിന് ശേഷം സെക്രട്ടറി ഒരു ചെറിയ കുറിപ്പ് എഴുതും.',
  'committee has had no meeting in 2 months': 'കമ്മിറ്റി 2 മാസമായി യോഗം ചേർന്നിട്ടില്ല',
  'committees have had no meeting in 2 months': 'കമ്മിറ്റികൾ 2 മാസമായി യോഗം ചേർന്നിട്ടില്ല',
  'No meeting in 2 months': '2 മാസമായി യോഗമില്ല',
  'Meetings not marked': 'രേഖപ്പെടുത്താത്ത യോഗങ്ങൾ',
  'Without a secretary': 'സെക്രട്ടറിയില്ലാത്തവ',
  'Nothing in 30 days': '30 ദിവസമായി ഒന്നുമില്ല',
  '1 unit': '1 യൂണിറ്റ്',
  'From the': 'ഹാജർ രേഖപ്പെടുത്തിയ',
  'Shown to the committees of the organisation.': 'സംഘടനയുടെ കമ്മിറ്റികൾക്ക് മാത്രം കാണാം.',
  'Units with nothing in 30 days': '30 ദിവസമായി ഒന്നും നടത്താത്ത യൂണിറ്റുകൾ',
  'asking for help': 'സഹായം ആവശ്യപ്പെടുന്നു',
  'meetings where attendance was marked.': 'യോഗങ്ങളിൽ നിന്ന്.',
  'need attention': 'ശ്രദ്ധ വേണം',
  'serious': 'ഗുരുതരം',
  'units': 'യൂണിറ്റുകൾ',
  'wrote a note': 'കുറിപ്പ് എഴുതി',
  // DYFI / SFI profile
  'All of these are optional. Only you and the office-bearers of your unit and the committee just above it see them.': 'ഇവയെല്ലാം നിർബന്ധമില്ല. നിങ്ങൾക്കും നിങ്ങളുടെ യൂണിറ്റിന്റെയും തൊട്ടുമുകളിലെ കമ്മിറ്റിയുടെയും ഭാരവാഹികൾക്കും മാത്രം കാണാം.',
  'Course and year': 'കോഴ്സും വർഷവും',
  'Programmes, meetings, reminders and campaigns': 'പരിപാടികൾ, യോഗങ്ങൾ, ഓർമ്മപ്പെടുത്തലുകൾ, കാമ്പെയ്നുകൾ',
  'To change your name or phone number, ask your unit secretary.': 'പേരോ ഫോൺ നമ്പറോ മാറ്റാൻ യൂണിറ്റ് സെക്രട്ടറിയോട് പറയുക.',
  'Your details are seen only by you and the office-bearers of your unit and the committee just above it.': 'നിങ്ങളുടെ വിവരങ്ങൾ നിങ്ങൾക്കും യൂണിറ്റിന്റെയും തൊട്ടുമുകളിലെ കമ്മിറ്റിയുടെയും ഭാരവാഹികൾക്കും മാത്രം കാണാം.',
  'e.g. Plus Two, B.Com, ITI': 'ഉദാ. പ്ലസ് ടു, ബി.കോം, ഐ.ടി.ഐ',
  // DYFI / SFI date and time picker
  'Choose the date': 'തീയതി തിരഞ്ഞെടുക്കുക',
  'Choose the time': 'സമയം തിരഞ്ഞെടുക്കുക',
  'Already over: it is saved to record what happened. Members are not told.': 'കഴിഞ്ഞുപോയി: നടന്നത് രേഖപ്പെടുത്താൻ സേവ് ചെയ്യുന്നു. അംഗങ്ങളെ അറിയിക്കില്ല.',
  'Choose a date within the last 30 days or still to come.': 'കഴിഞ്ഞ 30 ദിവസത്തിനുള്ളിലോ വരാനിരിക്കുന്നതോ ആയ തീയതി തിരഞ്ഞെടുക്കുക.',
  // DYFI / SFI media (posts, reach, media admins)
  'Add a poster or a video link': 'പോസ്റ്ററോ വീഡിയോ ലിങ്കോ ചേർക്കുക',
  'Add a poster or photo': 'പോസ്റ്ററോ ഫോട്ടോയോ ചേർക്കുക',
  'Poster or photo from the gallery': 'ഗാലറിയിൽ നിന്ന് പോസ്റ്റർ / ഫോട്ടോ',
  'Or a YouTube link. Nothing added: a notice.': 'അല്ലെങ്കിൽ യൂട്യൂബ് ലിങ്ക്. ഒന്നും ചേർത്തില്ലെങ്കിൽ: അറിയിപ്പ്.',
  'Write a notice, or add a poster': 'അറിയിപ്പ് എഴുതാം, പോസ്റ്റർ ചേർക്കാം',
  'Post for': 'ആർക്കുവേണ്ടി പോസ്റ്റ് ചെയ്യുന്നു',
  'Everyone is told now': 'എല്ലാവരെയും ഇപ്പോൾ അറിയിക്കും',
  'Do not post photos of children at school programmes, or anything about a named person that is not proven.':
      'സ്കൂൾ പരിപാടികളിലെ കുട്ടികളുടെ ഫോട്ടോകളും, തെളിയിക്കപ്പെടാത്ത കാര്യങ്ങൾ ഒരാളുടെ പേരു പറഞ്ഞും പോസ്റ്റ് ചെയ്യരുത്.',
  'It is on everyone\'s Media now. You can undo it for 5 minutes.':
      'ഇപ്പോൾ എല്ലാവരുടെയും മീഡിയയിൽ ഉണ്ട്. 5 മിനിറ്റിനകം പിൻവലിക്കാം.',
  'Just posted. You can undo it for 5 minutes.': 'ഇപ്പോൾ പോസ്റ്റ് ചെയ്തു. 5 മിനിറ്റിനകം പിൻവലിക്കാം.',
  'Post taken back': 'പോസ്റ്റ് പിൻവലിച്ചു',
  'Post removed': 'പോസ്റ്റ് നീക്കി',
  'Remove this post': 'ഈ പോസ്റ്റ് നീക്കുക',
  'It goes from everyone\'s Media': 'എല്ലാവരുടെയും മീഡിയയിൽ നിന്ന് പോകും',
  'The person who posted it is told why': 'പോസ്റ്റ് ചെയ്തയാളെ കാരണം അറിയിക്കും',
  'It goes from everyone\'s Media. Shares already made stay where they were shared.':
      'എല്ലാവരുടെയും മീഡിയയിൽ നിന്ന് പോകും. ഇതിനകം ഷെയർ ചെയ്തവ അവിടെത്തന്നെ ഉണ്ടാകും.',
  'It goes from everyone\'s Media, and the person who posted it is told why.':
      'എല്ലാവരുടെയും മീഡിയയിൽ നിന്ന് പോകും; പോസ്റ്റ് ചെയ്തയാളെ കാരണം അറിയിക്കും.',
  'Wrong date; a newer poster is coming': 'തീയതി തെറ്റാണ്; പുതിയ പോസ്റ്റർ വരുന്നു',
  'Who opened and shared it, committee by committee': 'ആരൊക്കെ തുറന്നു, ഷെയർ ചെയ്തു — കമ്മിറ്റി തിരിച്ച്',
  'Who opened and shared, committee by committee': 'ആരൊക്കെ തുറന്നു, ഷെയർ ചെയ്തു — കമ്മിറ്റി തിരിച്ച്',
  'Committee by committee · shared': 'കമ്മിറ്റി തിരിച്ച് · ഷെയർ ചെയ്തത്',
  'Red: well below the others. Tap one to look inside it.':
      'ചുവപ്പ്: മറ്റുള്ളവയേക്കാൾ വളരെ താഴെ. ഉള്ളിൽ നോക്കാൻ ടാപ്പ് ചെയ്യുക.',
  'Names show only for a unit, to its own office-bearers and the committee just above. Others see totals.':
      'പേരുകൾ യൂണിറ്റിന് മാത്രം — അതിന്റെ ഭാരവാഹികൾക്കും തൊട്ടുമുകളിലെ കമ്മിറ്റിക്കും. മറ്റുള്ളവർക്ക് ആകെ എണ്ണം മാത്രം.',
  'Not set up yet': 'ഇനിയും രൂപീകരിച്ചിട്ടില്ല',
  '{#0} of {#1} shared': '{#1} പേരിൽ {#0} പേർ ഷെയർ ചെയ്തു',
  '{#0} opened': '{#0} തുറന്നു',
  '{#0} own posts': 'സ്വന്തം {#0} പോസ്റ്റുകൾ',
  '{#0} shares': '{#0} ഷെയറുകൾ',
  '{#0} use the app': '{#0} പേർ ആപ്പ് ഉപയോഗിക്കുന്നു',
  'Opened a post': 'ഒരു പോസ്റ്റെങ്കിലും തുറന്നു',
  'Shared a post': 'ഒരു പോസ്റ്റെങ്കിലും ഷെയർ ചെയ്തു',
  'Posts': 'പോസ്റ്റുകൾ',
  'No posts in the last 60 days.': 'കഴിഞ്ഞ 60 ദിവസം പോസ്റ്റുകളില്ല.',
  'No posts in the last 30 days. Posters and notices from your committees appear here to share.':
      'കഴിഞ്ഞ 30 ദിവസം പോസ്റ്റുകളില്ല. നിങ്ങളുടെ കമ്മിറ്റികളുടെ പോസ്റ്ററുകളും അറിയിപ്പുകളും ഷെയർ ചെയ്യാൻ ഇവിടെ വരും.',
  'No posts in the last 30 days. Tap New post to send a poster, a YouTube link or a notice to your committee and everything below it.':
      'കഴിഞ്ഞ 30 ദിവസം പോസ്റ്റുകളില്ല. നിങ്ങളുടെ കമ്മിറ്റിക്കും താഴെയുള്ള എല്ലാവർക്കും പോസ്റ്ററോ യൂട്യൂബ് ലിങ്കോ അറിയിപ്പോ അയയ്ക്കാൻ പുതിയ പോസ്റ്റ് ടാപ്പ് ചെയ്യുക.',
  'Name a media admin': 'മീഡിയ അഡ്മിനെ നിയമിക്കുക',
  'Media admin named': 'മീഡിയ അഡ്മിനെ നിയമിച്ചു',
  'Someone in this committee or a unit below it. They can post for the committee.':
      'ഈ കമ്മിറ്റിയിലോ താഴെയുള്ള യൂണിറ്റിലോ ഉള്ള ഒരാൾ. അവർക്ക് കമ്മിറ്റിക്കുവേണ്ടി പോസ്റ്റ് ചെയ്യാം.',
  'The secretary and president always post for the committee. Media admins can post too, and see Posts in my area. At most 3.':
      'സെക്രട്ടറിക്കും പ്രസിഡന്റിനും എപ്പോഴും കമ്മിറ്റിക്കുവേണ്ടി പോസ്റ്റ് ചെയ്യാം. മീഡിയ അഡ്മിൻമാർക്കും പോസ്റ്റ് ചെയ്യാനും എന്റെ ഏരിയയിലെ പോസ്റ്റുകൾ കാണാനും കഴിയും. പരമാവധി 3 പേർ.',
  'by': 'നൽകിയത്',
  'Posts that reached here': 'ഇവിടെ എത്തിയ പോസ്റ്റുകൾ',
  'Posted here and below': 'ഇവിടെയും താഴെയും പോസ്റ്റ് ചെയ്തത്',
  'Lowest first': 'കുറഞ്ഞത് ആദ്യം',
  'Highest first': 'കൂടിയത് ആദ്യം',
  'Shared: people who shared at least one post in the period. Red: well below the others.':
      'ഷെയർ: ഈ കാലയളവിൽ ഒരു പോസ്റ്റെങ്കിലും ഷെയർ ചെയ്തവർ. ചുവപ്പ്: മറ്റുള്ളവയേക്കാൾ വളരെ താഴെ.',
  'Each post: Posts in my area': 'ഓരോ പോസ്റ്റും: എന്റെ ഏരിയയിലെ പോസ്റ്റുകൾ',
  'From programmes and campaigns': 'പരിപാടികളിൽ നിന്നും ക്യാമ്പെയ്നുകളിൽ നിന്നും',
  'Posts come from your committees, and from your programmes and campaigns. Photos of children at school programmes should not be shared.':
      'പോസ്റ്റുകൾ നിങ്ങളുടെ കമ്മിറ്റികളിൽ നിന്നും പരിപാടികളിൽ നിന്നും ക്യാമ്പെയ്നുകളിൽ നിന്നും വരുന്നു. സ്കൂൾ പരിപാടികളിലെ കുട്ടികളുടെ ഫോട്ടോകൾ ഷെയർ ചെയ്യരുത്.',
  'Only the secretary, president or a media admin of this committee can post.':
      'ഈ കമ്മിറ്റിയുടെ സെക്രട്ടറി, പ്രസിഡന്റ് അല്ലെങ്കിൽ മീഡിയ അഡ്മിന് മാത്രമേ പോസ്റ്റ് ചെയ്യാനാകൂ.',
  'Add the photo again.': 'ഫോട്ടോ വീണ്ടും ചേർക്കുക.',
  'Paste a full link that starts with https://': 'https:// എന്ന് തുടങ്ങുന്ന പൂർണ്ണ ലിങ്ക് പേസ്റ്റ് ചെയ്യുക',
  'Write something to post.': 'പോസ്റ്റ് ചെയ്യാൻ എന്തെങ്കിലും എഴുതുക.',
  'Only the person who posted can undo it.': 'പോസ്റ്റ് ചെയ്തയാൾക്കു മാത്രമേ പിൻവലിക്കാനാകൂ.',
  'More than 5 minutes have passed. Remove the post instead.': '5 മിനിറ്റ് കഴിഞ്ഞു. പകരം പോസ്റ്റ് നീക്കുക.',
  'This post was already removed.': 'ഈ പോസ്റ്റ് ഇതിനകം നീക്കിയിട്ടുണ്ട്.',
  'Only the committee that posted it, or a committee above, can remove it.':
      'പോസ്റ്റ് ചെയ്ത കമ്മിറ്റിക്കോ അതിനു മുകളിലുള്ള കമ്മിറ്റിക്കോ മാത്രമേ നീക്കാനാകൂ.',
  'Say why it is removed; the person who posted it is told.': 'എന്തുകൊണ്ട് നീക്കുന്നു എന്ന് എഴുതുക; പോസ്റ്റ് ചെയ്തയാളെ അറിയിക്കും.',
  'Reach is for office-bearers.': 'റീച്ച് ഭാരവാഹികൾക്കുള്ളതാണ്.',
  'This post did not go to your committees.': 'ഈ പോസ്റ്റ് നിങ്ങളുടെ കമ്മിറ്റികളിലേക്ക് പോയിട്ടില്ല.',
  'Only office-bearers of this committee or above can see this.': 'ഈ കമ്മിറ്റിയുടെയോ മുകളിലെയോ ഭാരവാഹികൾക്കു മാത്രമേ ഇത് കാണാനാകൂ.',
  'Only the secretary or president of this committee, or of the committee above, can name a media admin.':
      'ഈ കമ്മിറ്റിയുടെയോ തൊട്ടുമുകളിലെ കമ്മിറ്റിയുടെയോ സെക്രട്ടറിക്കോ പ്രസിഡന്റിനോ മാത്രമേ മീഡിയ അഡ്മിനെ നിയമിക്കാനാകൂ.',
  'A media admin must be in this committee or a unit below it.': 'മീഡിയ അഡ്മിൻ ഈ കമ്മിറ്റിയിലോ താഴെയുള്ള യൂണിറ്റിലോ ഉള്ളയാളാകണം.',
  'A committee can have at most 3 media admins.': 'ഒരു കമ്മിറ്റിക്ക് പരമാവധി 3 മീഡിയ അഡ്മിൻമാർ.',
  'Only the secretary or president can remove a media admin.': 'സെക്രട്ടറിക്കോ പ്രസിഡന്റിനോ മാത്രമേ മീഡിയ അഡ്മിനെ നീക്കാനാകൂ.',

  // DYFI / SFI study library
  'Study · Struggle': 'പഠിക്കുക · പോരാടുക',
  'Plan, list and calendar': 'പ്ലാൻ, ലിസ്റ്റ്, കലണ്ടർ',
  'Learning Documents': 'പഠന രേഖകൾ',
  'Books, documents, committee reports, studies and articles': 'പുസ്തകങ്ങൾ, രേഖകൾ, കമ്മിറ്റി റിപ്പോർട്ടുകൾ, പഠനങ്ങൾ, ലേഖനങ്ങൾ',
  'From our magazine, website and channel': 'നമ്മുടെ മാസിക, വെബ്സൈറ്റ്, ചാനൽ എന്നിവയിൽ നിന്ന്',
  'Timeline, lives, archive photos and documents': 'കാലരേഖ, ജീവചരിത്രങ്ങൾ, ആർക്കൈവ് ഫോട്ടോകളും രേഖകളും',
  'Our publication': 'നമ്മുടെ പ്രസിദ്ധീകരണം',
  'For which committee?': 'ഏത് കമ്മിറ്റിക്ക്?',
  'Name a study admin': 'സ്റ്റഡി അഡ്മിനെ നിയമിക്കുക',
  'Study admin named': 'സ്റ്റഡി അഡ്മിനെ നിയമിച്ചു',
  'No study admins yet.': 'ഇതുവരെ സ്റ്റഡി അഡ്മിൻമാരില്ല.',
  'Books, class notes and history will appear here once they are added and approved.':
      'പുസ്തകങ്ങളും ക്ലാസ് നോട്ടുകളും ചരിത്രവും ചേർത്ത് അംഗീകരിച്ചാൽ ഇവിടെ കാണാം.',
  'Secretaries and presidents of committees above unit level add material; the State secretary and president look after the whole library. Study admins can add and approve material for their committee and everything below it.':
      'യൂണിറ്റിന് മുകളിലുള്ള കമ്മിറ്റികളുടെ സെക്രട്ടറിമാരും പ്രസിഡന്റുമാരും പഠനസാമഗ്രികൾ ചേർക്കുന്നു; സംസ്ഥാന സെക്രട്ടറിയും പ്രസിഡന്റും മുഴുവൻ ലൈബ്രറിയും നോക്കുന്നു. സ്റ്റഡി അഡ്മിൻമാർക്ക് അവരുടെ കമ്മിറ്റിക്കും താഴെയുള്ളവയ്ക്കും സാമഗ്രികൾ ചേർക്കാനും അംഗീകരിക്കാനും കഴിയും.',
  'The committee of an item cannot be changed.': 'ഒരു ഇനത്തിന്റെ കമ്മിറ്റി മാറ്റാനാവില്ല.',
  'Only a reviewer can approve or return an item.': 'പരിശോധകർക്കു മാത്രമേ അംഗീകരിക്കാനോ തിരിച്ചയയ്ക്കാനോ കഴിയൂ.',
  'This is already approved. Ask a study admin to change it.': 'ഇത് ഇതിനകം അംഗീകരിച്ചതാണ്. മാറ്റാൻ സ്റ്റഡി അഡ്മിനോട് ആവശ്യപ്പെടുക.',
  'You cannot review this item.': 'നിങ്ങൾക്ക് ഇത് പരിശോധിക്കാനാവില്ല.',
  'Only a study admin can choose today\'s reading.': 'സ്റ്റഡി അഡ്മിനു മാത്രമേ ഇന്നത്തെ വായന തിരഞ്ഞെടുക്കാനാകൂ.',
  'Only a secretary, president or study admin of this committee or a committee above can name a study admin here.':
      'ഈ കമ്മിറ്റിയുടെയോ മുകളിലെ കമ്മിറ്റിയുടെയോ സെക്രട്ടറി, പ്രസിഡന്റ് അല്ലെങ്കിൽ സ്റ്റഡി അഡ്മിനു മാത്രമേ ഇവിടെ സ്റ്റഡി അഡ്മിനെ നിയമിക്കാനാകൂ.',
  'A study admin must be in this committee or below it.': 'സ്റ്റഡി അഡ്മിൻ ഈ കമ്മിറ്റിയിലോ താഴെയോ ഉള്ളയാളാകണം.',
  'Only a secretary, president or study admin above can remove a study admin.':
      'മുകളിലുള്ള സെക്രട്ടറി, പ്രസിഡന്റ് അല്ലെങ്കിൽ സ്റ്റഡി അഡ്മിനു മാത്രമേ സ്റ്റഡി അഡ്മിനെ നീക്കാനാകൂ.',

  // DYFI / SFI meetings and programmes together
  'Meetings & programmes': 'യോഗങ്ങളും പരിപാടികളും',
  'New programme': 'പുതിയ പരിപാടി',
  'Change the meeting': 'യോഗം മാറ്റുക',
  'Call the meeting': 'യോഗം വിളിക്കുക',
  'Name of the meeting': 'യോഗത്തിന്റെ പേര്',
  'To finish': 'പൂർത്തിയാക്കാനുള്ളവ',
  'Attendance and the note for meetings; what happened for programmes.':
      'യോഗങ്ങൾക്ക് ഹാജരും കുറിപ്പും; പരിപാടികൾക്ക് എന്തു നടന്നു എന്നത്.',
  'No meeting yet.': 'ഇതുവരെ യോഗമില്ല.',
  'Nothing added yet.': 'ഇതുവരെ ഒന്നും ചേർത്തിട്ടില്ല.',
  'Nothing on this day. Tap to call a meeting.': 'ഈ ദിവസം ഒന്നുമില്ല. യോഗം വിളിക്കാൻ ടാപ്പ് ചെയ്യുക.',
  'Call a meeting or plan a programme': 'യോഗം വിളിക്കുക അല്ലെങ്കിൽ പരിപാടി പ്ലാൻ ചെയ്യുക',

  // Member Home: act from the Today card
  'Update': 'പുതുക്കുക',
  'Keep close': 'ഒപ്പം നിർത്തണം',
  'More houses': 'കൂടുതൽ വീടുകൾ',
  'All of Kerala': 'കേരളം മുഴുവൻ',
  'Post Office': 'പോസ്റ്റ് ഓഫീസ്',
  'CPI(M) Kerala State Committee': 'സി.പി.ഐ(എം) കേരള സംസ്ഥാന കമ്മിറ്റി',
  'post to share': 'പോസ്റ്റ് ഷെയർ ചെയ്യാൻ',
  'posts to share': 'പോസ്റ്റുകൾ ഷെയർ ചെയ്യാൻ',
  'On WhatsApp, Facebook and Instagram': 'വാട്സ്ആപ്പിലും ഫേസ്ബുക്കിലും',
  'Open to see who is coming': 'ആരൊക്കെ വരുമെന്ന് കാണാൻ തുറക്കുക',

  // Notifications page
  'Mark all read': 'എല്ലാം വായിച്ചതായി',
  'Unread': 'വായിക്കാത്തവ',
  'Could not load notifications.': 'അറിയിപ്പുകൾ ലഭിച്ചില്ല.',
  'Pull down to try again.': 'വീണ്ടും ശ്രമിക്കാൻ താഴേക്ക് വലിക്കുക.',
  'Nothing unread.': 'വായിക്കാത്തതൊന്നുമില്ല.',
  'You have seen everything.': 'എല്ലാം കണ്ടുകഴിഞ്ഞു.',
  'No notifications yet.': 'ഇതുവരെ അറിയിപ്പുകളില്ല.',
  'Meetings, tasks, circulars and posts to share show here for 30 days.':
      'യോഗങ്ങൾ, ചുമതലകൾ, സർക്കുലറുകൾ, ഷെയർ ചെയ്യാനുള്ള പോസ്റ്റുകൾ എന്നിവ 30 ദിവസം ഇവിടെ കാണാം.',

  // Member Party tab
  'Under': 'മേൽഘടകം:',
  'CPI(M) MEMBER': 'സി.പി.ഐ(എം) അംഗം',

  // Voters: who works on voters (voter admin, booth secretaries)
  'One member works with you': 'നിങ്ങളോടൊപ്പം ഒരു അംഗം',
  'Booth secretaries': 'ബൂത്ത് സെക്രട്ടറിമാർ',
  'One for each booth': 'ഓരോ ബൂത്തിനും ഒരാൾ',
  'Booth secretary': 'ബൂത്ത് സെക്രട്ടറി',
  'Your booth': 'നിങ്ങളുടെ ബൂത്ത്',
  'booth': 'ബൂത്ത്',
  'every voter of the booth': 'ബൂത്തിലെ എല്ലാ വോട്ടർമാരും',
  'Choose the voter admin': 'വോട്ടർ അഡ്മിനെ തിരഞ്ഞെടുക്കുക',
  'This ends the access of': 'ഇതോടെ ഇവരുടെ ചുമതല അവസാനിക്കും:',
  'is now the voter admin': 'ഇനി വോട്ടർ അഡ്മിൻ',
  'Their updates stay. They can no longer open your branch\'s voters.': 'അവർ ചേർത്ത വിവരങ്ങൾ നിലനിൽക്കും. ഇനി അവർക്ക് ബ്രാഞ്ചിലെ വോട്ടർമാരെ തുറക്കാനാവില്ല.',
  'Voter admin removed': 'വോട്ടർ അഡ്മിനെ മാറ്റി',
  'One member works on the voters with you': 'വോട്ടർ പ്രവർത്തനത്തിന് ഒരംഗം കൂടി',
  'The branch secretary chooses the voter admin of the branch.': 'ബ്രാഞ്ചിന്റെ വോട്ടർ അഡ്മിനെ ബ്രാഞ്ച് സെക്രട്ടറിയാണ് തിരഞ്ഞെടുക്കുന്നത്.',
  'A branch has one voter admin. Choosing someone new ends the earlier one\'s access; their updates stay.': 'ഒരു ബ്രാഞ്ചിന് ഒരു വോട്ടർ അഡ്മിൻ മാത്രം. പുതിയ ആളെ തിരഞ്ഞെടുത്താൽ മുമ്പുള്ളയാളുടെ ചുമതല അവസാനിക്കും; അവർ ചേർത്ത വിവരങ്ങൾ നിലനിൽക്കും.',
  'The voter admin sees and updates the voters of this branch only, like you.': 'നിങ്ങളെപ്പോലെ, ഈ ബ്രാഞ്ചിലെ വോട്ടർമാരെ മാത്രമേ വോട്ടർ അഡ്മിൻ കാണുകയും പുതുക്കുകയും ചെയ്യൂ.',
  'No voter admin yet': 'വോട്ടർ അഡ്മിൻ ഇല്ല',
  'voters updated': 'വോട്ടർമാരുടെ വിവരം പുതുക്കി',
  'Choose one member of your branch': 'ബ്രാഞ്ചിലെ ഒരു അംഗത്തെ തിരഞ്ഞെടുക്കുക',
  'Booth secretary for booth': 'ബൂത്ത് സെക്രട്ടറി, ബൂത്ത്',
  'is now the booth secretary': 'ഇനി ബൂത്ത് സെക്രട്ടറി',
  'Booth secretary removed': 'ബൂത്ത് സെക്രട്ടറിയെ മാറ്റി',
  'without one': 'ആളില്ലാത്തവ',
  'Your booths show here once houses in them are linked to your branches.': 'ബൂത്തിലെ വീടുകൾ നിങ്ങളുടെ ബ്രാഞ്ചുകളുമായി ബന്ധിപ്പിച്ചാൽ ബൂത്തുകൾ ഇവിടെ കാണാം.',
  'A booth secretary sees and updates every voter of the booth, whichever branch the house belongs to.': 'വീട് ഏത് ബ്രാഞ്ചിലായാലും, ബൂത്തിലെ എല്ലാ വോട്ടർമാരെയും ബൂത്ത് സെക്രട്ടറി കാണുകയും പുതുക്കുകയും ചെയ്യും.',
  'Choose a member of your local committee, from a branch that has houses in the booth.': 'ബൂത്തിൽ വീടുകളുള്ള ഒരു ബ്രാഞ്ചിൽ നിന്ന്, നിങ്ങളുടെ ലോക്കൽ കമ്മിറ്റിയിലെ ഒരു അംഗത്തെ തിരഞ്ഞെടുക്കുക.',
  'No booth secretary yet': 'ബൂത്ത് സെക്രട്ടറി ഇല്ല',
  'Choose someone else': 'മറ്റൊരാളെ തിരഞ്ഞെടുക്കുക',
  'Name or phone': 'പേര് അല്ലെങ്കിൽ ഫോൺ',
  'You can see the voters. The branch secretary, the voter admin and the booth secretary update them.': 'നിങ്ങൾക്ക് വോട്ടർമാരെ കാണാം. ബ്രാഞ്ച് സെക്രട്ടറി, വോട്ടർ അഡ്മിൻ, ബൂത്ത് സെക്രട്ടറി എന്നിവരാണ് വിവരങ്ങൾ പുതുക്കുന്നത്.',
  'Only the branch secretary, the branch\'s voter admin or the booth secretary can change this voter.': 'ബ്രാഞ്ച് സെക്രട്ടറി, ബ്രാഞ്ചിന്റെ വോട്ടർ അഡ്മിൻ, ബൂത്ത് സെക്രട്ടറി എന്നിവർക്കു മാത്രമേ ഈ വോട്ടറുടെ വിവരം മാറ്റാനാകൂ.',

  // Voters: tap-only visit card
  'Ours': 'നമ്മുടെ',
  'Can win': 'അനുകൂലമാക്കാം',
  'Neutral': 'നിഷ്പക്ഷം',
  'UDF': 'യുഡിഎഫ്',
  'BJP': 'ബിജെപി',
  'UDF / BJP': 'യുഡിഎഫ് / ബിജെപി',
  'Hindu': 'ഹിന്ദു',
  'Muslim': 'മുസ്ലിം',
  'Christian': 'ക്രിസ്ത്യൻ',
  'Not told': 'പറഞ്ഞില്ല',
  'Govt job': 'സർക്കാർ ജോലി',
  'Gulf / abroad': 'ഗൾഫ് / വിദേശം',
  'Fishing': 'മത്സ്യബന്ധനം',
  'Business': 'കച്ചവടം',
  'No job': 'ജോലിയില്ല',
  'Side': 'ഏത് പക്ഷം',
  'Job': 'ജോലി',
  'Community': 'സമുദായം',
  'Which job?': 'ഏത് ജോലി?',
  'Here': 'ഇവിടെയുണ്ട്',
  'Will they vote?': 'വോട്ട് ചെയ്യുമോ?',
  'Same side and community for the whole family': 'കുടുംബത്തിലെ എല്ലാവർക്കും ഇതേ പക്ഷവും സമുദായവും',
  'Same for the whole family?': 'കുടുംബത്തിലെ എല്ലാവർക്കും ഇതുതന്നെയോ?',
  'for everyone on the roll in this house. You can change anyone who is different.': 'ഈ വീട്ടിൽ പട്ടികയിലുള്ള എല്ലാവർക്കും. വ്യത്യാസമുള്ളവരെ പിന്നീട് മാറ്റാം.',
  'Yes, for all': 'അതെ, എല്ലാവർക്കും',
  'Saved for the whole family.': 'കുടുംബത്തിലെ എല്ലാവർക്കും സേവ് ചെയ്തു.',
  'Note side and community only as the voter told you or as you saw yourself. Never guess them from a name.': 'വോട്ടർ പറഞ്ഞതോ നിങ്ങൾ നേരിട്ട് കണ്ടതോ മാത്രം രേഖപ്പെടുത്തുക. പേര് നോക്കി ഊഹിക്കരുത്.',
  'You can look, not change. The branch secretary, the voter admin or the booth secretary notes the visits.': 'നിങ്ങൾക്ക് കാണാം, മാറ്റാനാവില്ല. ബ്രാഞ്ച് സെക്രട്ടറി, വോട്ടർ അഡ്മിൻ, ബൂത്ത് സെക്രട്ടറി എന്നിവരാണ് സന്ദർശനം രേഖപ്പെടുത്തുന്നത്.',
  'Phone, remark and more (optional)': 'ഫോൺ, കുറിപ്പ്, മറ്റുള്ളവ (നിർബന്ധമില്ല)',
  'Phone, remark, birthday, wedding day': 'ഫോൺ, കുറിപ്പ്, ജന്മദിനം, വിവാഹദിനം',
  'Save · next': 'സേവ് · അടുത്തത്',

  // Voters: branch dashboard
  'Voters at a glance': 'വോട്ടർമാർ ഒറ്റനോട്ടത്തിൽ',
  'Houses': 'വീടുകൾ',
  '"Ours" shows as a share once 50 voters are noted.': '50 വോട്ടർമാരെ രേഖപ്പെടുത്തിയ ശേഷം "നമ്മുടെ" ശതമാനമായി കാണിക്കും.',
  'voters noted so far': 'വോട്ടർമാരെ ഇതുവരെ രേഖപ്പെടുത്തി',
  'All voters': 'എല്ലാ വോട്ടർമാരും',
  'Which side': 'ഏത് പക്ഷം',
  'noted': 'രേഖപ്പെടുത്തി',
  'Not noted yet': 'ഇനിയും രേഖപ്പെടുത്തിയിട്ടില്ല',
  'Side not noted': 'പക്ഷം രേഖപ്പെടുത്താത്തവർ',
  'Only as told': 'പറഞ്ഞതു മാത്രം',
  'Community not noted': 'സമുദായം രേഖപ്പെടുത്താത്തവർ',
  'Other job': 'മറ്റു ജോലി',
  'Job not noted': 'ജോലി രേഖപ്പെടുത്താത്തവർ',
  'Will vote': 'വോട്ട് ചെയ്യും',
  'Away, coming to vote': 'പുറത്താണ്, വോട്ടിന് വരും',
  'Died, still on roll': 'മരിച്ചു, പട്ടികയിൽ ഇപ്പോഴും',
  'ours': 'നമ്മുടെ',
  'Numbers only. Names are in the lists, for those who work on these voters.': 'എണ്ണം മാത്രം. പേരുകൾ പട്ടികകളിലാണ്, ഈ വോട്ടർമാർക്കിടയിൽ പ്രവർത്തിക്കുന്നവർക്കു മാത്രം.',
  'No voters here yet. They show once the roll is loaded and houses are linked.': 'ഇവിടെ ഇതുവരെ വോട്ടർമാരില്ല. പട്ടിക ചേർത്ത് വീടുകൾ ബന്ധിപ്പിച്ചാൽ കാണാം.',
  'Open dashboard': 'ഡാഷ്ബോർഡ് തുറക്കുക',

  // Voters: booths for branches (step 4)
  'Our booths': 'നമ്മുടെ ബൂത്തുകൾ',
  'Pick the booths your branch works in': 'ബ്രാഞ്ച് പ്രവർത്തിക്കുന്ന ബൂത്തുകൾ തിരഞ്ഞെടുക്കാം',
  'Booth branches': 'ബൂത്തിലെ ബ്രാഞ്ചുകൾ',
  'Which branch has which street': 'ഏത് ഭാഗം ഏത് ബ്രാഞ്ചിന്',
  'Booths we picked': 'നമ്മൾ എടുത്ത ബൂത്തുകൾ',
  'Booths near you': 'അടുത്തുള്ള ബൂത്തുകൾ',
  'Search results': 'തിരഞ്ഞതിന്റെ ഫലം',
  'Booth number or school name': 'ബൂത്ത് നമ്പറോ സ്കൂളോ',
  'Branches and streets': 'ബ്രാഞ്ചുകളും ഭാഗങ്ങളും',
  'Branches in this booth': 'ഈ ബൂത്തിലെ ബ്രാഞ്ചുകൾ',
  'Streets on the roll': 'വോട്ടർ പട്ടികയിലെ ഭാഗങ്ങൾ',
  'Fine tuning': 'ചെറിയ മാറ്റങ്ങൾ',
  'Which branch?': 'ഏത് ബ്രാഞ്ച്?',
  'Which booth?': 'ഏത് ബൂത്ത്?',
  'Pick booths for': 'ബൂത്തുകൾ എടുക്കുന്നത്',
  'Shared booth': 'പങ്കിട്ട ബൂത്ത്',
  'Shared by branches': 'ഒന്നിലധികം ബ്രാഞ്ചുകൾ പങ്കിടുന്നു',
  'Picked by another branch': 'മറ്റൊരു ബ്രാഞ്ച് എടുത്തു',
  'Picked first': 'ആദ്യം എടുത്തത്',
  'To settle': 'തീരുമാനിക്കാനുണ്ട്',
  '1 street to settle': '1 ഭാഗം തീരുമാനിക്കാനുണ്ട്',
  'street to settle': 'ഭാഗം തീരുമാനിക്കാനുണ്ട്',
  'streets to settle': 'ഭാഗങ്ങൾ തീരുമാനിക്കാനുണ്ട്',
  'to settle': 'തീരുമാനിക്കാനുണ്ട്',
  'All streets': 'എല്ലാ ഭാഗങ്ങളും',
  'Street': 'ഭാഗം',
  'Streets': 'ഭാഗങ്ങൾ',
  'streets': 'ഭാഗങ്ങൾ',
  'houses': 'വീടുകൾ',
  'Also': 'കൂടെ',
  'also': 'കൂടെ',
  'Asked for by': 'ചോദിച്ചത്',
  'settled': 'തീരുമാനിച്ചു',
  'picked': 'എടുത്തു',
  'is shared': 'പങ്കിട്ട ബൂത്തായി',
  'give to': 'ആർക്ക് നൽകണം',
  'which streets?': 'ഏതെല്ലാം ഭാഗങ്ങൾ?',
  'Your branch left it': 'ബ്രാഞ്ച് ഒഴിഞ്ഞു',
  'Now with': 'ഇപ്പോൾ',
  'Pick': 'എടുക്കുക',
  'Pick booth': 'ബൂത്ത് എടുക്കുക',
  'Pick the whole booth': 'ബൂത്ത് മുഴുവൻ എടുക്കുക',
  'Pick these streets': 'ഈ ഭാഗങ്ങൾ എടുക്കുക',
  'Change streets': 'ഭാഗങ്ങൾ മാറ്റുക',
  'Leave this booth': 'ഈ ബൂത്ത് ഒഴിയുക',
  'Move single houses': 'ഓരോ വീടായി മാറ്റുക',
  'House numbers to another branch': 'വീട്ടുനമ്പറുകൾ മറ്റൊരു ബ്രാഞ്ചിലേക്ക്',
  'For example 1 to 40 go to one branch': 'ഉദാഹരണം: 1 മുതൽ 40 വരെ ഒരു ബ്രാഞ്ചിന്',
  'Tick houses and give them to a branch': 'വീടുകൾ ടിക്ക് ചെയ്ത് ഒരു ബ്രാഞ്ചിന് നൽകാം',
  'houses moved so far': 'വീടുകൾ ഇതുവരെ മാറ്റി',
  'house has no branch yet': 'വീടിന് ഇനിയും ബ്രാഞ്ച് ഇല്ല',
  'houses have no branch yet': 'വീടുകൾക്ക് ഇനിയും ബ്രാഞ്ച് ഇല്ല',
  'nobody picked their street': 'അവരുടെ ഭാഗം ആരും എടുത്തിട്ടില്ല',
  'Tick the streets your branch works in': 'ബ്രാഞ്ച് പ്രവർത്തിക്കുന്ന ഭാഗങ്ങൾ ടിക്ക് ചെയ്യുക',
  'Already picked by': 'ഇതിനകം എടുത്തത്:',
  'Every house in this booth comes to your branch.': 'ഈ ബൂത്തിലെ എല്ലാ വീടുകളും നമ്മുടെ ബ്രാഞ്ചിലേക്ക് വരും.',
  'The booth becomes shared. Until the booth secretary decides, it stays with the branch that picked it first. The booth secretary can also move house numbers or single houses to your branch.': 'ബൂത്ത് പങ്കിട്ടതാകും. ബൂത്ത് സെക്രട്ടറി തീരുമാനിക്കും വരെ ആദ്യം എടുത്ത ബ്രാഞ്ചിന്റെ കൂടെ തുടരും. വീട്ടുനമ്പറുകളോ ഓരോ വീടോ നമ്മുടെ ബ്രാഞ്ചിലേക്ക് മാറ്റാനും ബൂത്ത് സെക്രട്ടറിക്ക് കഴിയും.',
  'If only your branch picks a booth, the whole booth is yours.': 'ഒരു ബ്രാഞ്ച് മാത്രം എടുത്ത ബൂത്ത് മുഴുവൻ ആ ബ്രാഞ്ചിന്റേതാണ്.',
  'If two branches pick the same booth, it is shared. The booth secretary gives each street to one branch.': 'രണ്ട് ബ്രാഞ്ചുകൾ ഒരേ ബൂത്ത് എടുത്താൽ അത് പങ്കിട്ട ബൂത്താകും. ഓരോ ഭാഗവും ഏത് ബ്രാഞ്ചിനെന്ന് ബൂത്ത് സെക്രട്ടറി തീരുമാനിക്കും.',
  'Voter lists are loaded by our team. You only pick where your branch works.': 'വോട്ടർ പട്ടിക നമ്മുടെ ടീം ചേർക്കും. ബ്രാഞ്ച് എവിടെ പ്രവർത്തിക്കുന്നു എന്ന് മാത്രം തിരഞ്ഞെടുത്താൽ മതി.',
  'No booths yet. Pick the booths your branch\'s houses are in.': 'ബൂത്തുകൾ ഒന്നും എടുത്തിട്ടില്ല. ബ്രാഞ്ചിലെ വീടുകൾ ഉള്ള ബൂത്തുകൾ എടുക്കുക.',
  'No booth found. Try the booth number.': 'ബൂത്ത് കണ്ടില്ല. ബൂത്ത് നമ്പർ നൽകി നോക്കൂ.',
  'Search for a booth by its number or school name.': 'ബൂത്ത് നമ്പറോ സ്കൂളിന്റെ പേരോ നൽകി തിരയുക.',
  'The booth secretary will decide who takes the shared street.': 'പങ്കിട്ട ഭാഗം ആർക്കെന്ന് ബൂത്ത് സെക്രട്ടറി തീരുമാനിക്കും.',
  'Ask your local secretary to choose a booth secretary. They decide who takes the shared street.': 'ബൂത്ത് സെക്രട്ടറിയെ നിശ്ചയിക്കാൻ ലോക്കൽ സെക്രട്ടറിയോട് പറയുക. പങ്കിട്ട ഭാഗം ആർക്കെന്ന് ബൂത്ത് സെക്രട്ടറി തീരുമാനിക്കും.',
  'Single houses can still be moved to the other branch afterwards.': 'പിന്നീട് ഓരോ വീടായി മറ്റേ ബ്രാഞ്ചിലേക്ക് മാറ്റാം.',
  'Its houses go to the other branches, or to "No branch yet"': 'വീടുകൾ മറ്റ് ബ്രാഞ്ചുകളിലേക്കോ "ബ്രാഞ്ച് ഇല്ല" പട്ടികയിലേക്കോ പോകും',
  'No booth secretary yet. The local secretary chooses one.': 'ബൂത്ത് സെക്രട്ടറി ആയിട്ടില്ല. ലോക്കൽ സെക്രട്ടറിയാണ് നിശ്ചയിക്കേണ്ടത്.',
  'One street is asked for by more than one branch. Tap it to give it to one.': 'ഒരു ഭാഗം ഒന്നിലധികം ബ്രാഞ്ചുകൾ ചോദിച്ചിട്ടുണ്ട്. അതിൽ അമർത്തി ഒരു ബ്രാഞ്ചിന് നൽകുക.',
  'streets are asked for by more than one branch. Tap each to give it to one.': 'ഭാഗങ്ങൾ ഒന്നിലധികം ബ്രാഞ്ചുകൾ ചോദിച്ചിട്ടുണ്ട്. ഓരോന്നിലും അമർത്തി ഒരു ബ്രാഞ്ചിന് നൽകുക.',
  'Some streets are asked for by more than one branch. The booth secretary decides; until then they stay with the branch that picked the booth first.': 'ചില ഭാഗങ്ങൾ ഒന്നിലധികം ബ്രാഞ്ചുകൾ ചോദിച്ചിട്ടുണ്ട്. ബൂത്ത് സെക്രട്ടറി തീരുമാനിക്കും; അതുവരെ ആദ്യം എടുത്ത ബ്രാഞ്ചിന്റെ കൂടെ തുടരും.',
  'No branch has picked this booth yet.': 'ഈ ബൂത്ത് ഒരു ബ്രാഞ്ചും എടുത്തിട്ടില്ല.',
  'voters have no street on the roll (added later, or living abroad). They go with the branch that picked the booth first; move single houses if needed.': 'വോട്ടർമാർക്ക് പട്ടികയിൽ ഭാഗം ഇല്ല (പിന്നീട് ചേർത്തവരോ പ്രവാസികളോ). അവർ ആദ്യം ബൂത്ത് എടുത്ത ബ്രാഞ്ചിന്റെ കൂടെ; വേണമെങ്കിൽ ഓരോ വീടായി മാറ്റാം.',
  'What decides a house: a house moved by hand, then house numbers, then its street, then the branch that picked the booth first.': 'ഒരു വീട് ഏത് ബ്രാഞ്ചിനെന്ന് തീരുമാനിക്കുന്ന ക്രമം: കൈകൊണ്ട് മാറ്റിയ വീട്, പിന്നെ വീട്ടുനമ്പർ, പിന്നെ ഭാഗം, പിന്നെ ആദ്യം ബൂത്ത് എടുത്ത ബ്രാഞ്ച്.',
  'Pick your branch\'s booths': 'ബ്രാഞ്ചിന്റെ ബൂത്തുകൾ എടുക്കുക',
  'Your voters show here once you pick the booths your branch works in.': 'ബ്രാഞ്ച് പ്രവർത്തിക്കുന്ന ബൂത്തുകൾ എടുത്താൽ വോട്ടർമാർ ഇവിടെ കാണാം.',
  'Pick your branch\'s booths in "Our booths" below. Their voters will show here.': 'താഴെ "നമ്മുടെ ബൂത്തുകൾ" തുറന്ന് ബ്രാഞ്ചിന്റെ ബൂത്തുകൾ എടുക്കുക. അവിടത്തെ വോട്ടർമാർ ഇവിടെ കാണാം.',
  'Your branch secretary picks the booths your branch works in. Their voters will show here.': 'ബ്രാഞ്ച് പ്രവർത്തിക്കുന്ന ബൂത്തുകൾ ബ്രാഞ്ച് സെക്രട്ടറി എടുക്കും. അവിടത്തെ വോട്ടർമാർ ഇവിടെ കാണാം.',
  'Your booths show here once your branches pick them.': 'ബ്രാഞ്ചുകൾ ബൂത്തുകൾ എടുത്താൽ അവ ഇവിടെ കാണാം.',
  'These houses go back to the branch their street gives.': 'ഈ വീടുകൾ അവരുടെ ഭാഗത്തിന്റെ ബ്രാഞ്ചിലേക്ക് തിരികെ പോകും.',
  'Please try again.': 'വീണ്ടും ശ്രമിക്കുക.',
  // Voters: booth page and polling day (step 5)
  'voted': 'വോട്ട് ചെയ്തു',
  'Ours not voted yet': 'നമ്മുടെ ആളുകളിൽ വോട്ട് ചെയ്യാത്തവർ',
  'Mark who voted': 'വോട്ട് ചെയ്തവരെ അടയാളപ്പെടുത്തുക',
  'Who works this booth': 'ഈ ബൂത്തിൽ പ്രവർത്തിക്കുന്നവർ',
  'Booth page': 'ബൂത്ത് പേജ്',
  'Open booth page': 'ബൂത്ത് പേജ് തുറക്കുക',
  'Choose booth secretary': 'ബൂത്ത് സെക്രട്ടറിയെ നിശ്ചയിക്കുക',
  'Not voted yet': 'വോട്ട് ചെയ്തിട്ടില്ല',
  'not voted yet': 'പേർ വോട്ട് ചെയ്തിട്ടില്ല',
  'roll order': 'പട്ടികയിലെ ക്രമത്തിൽ',
  'Roll number or name': 'ക്രമനമ്പർ അല്ലെങ്കിൽ പേര്',
  'Roll no.': 'ക്രമനമ്പർ',
  'marked as voted': 'വോട്ട് ചെയ്തതായി അടയാളപ്പെടുത്തി',
  'tick removed': 'അടയാളം മാറ്റി',
  'Remove tick': 'അടയാളം മാറ്റുക',
  'Ours voted': 'നമ്മുടെ ആളുകൾ വോട്ട് ചെയ്തത്',
  'Can win voted': 'അനുകൂലമാക്കാവുന്നവർ വോട്ട് ചെയ്തത്',
  'of the booth has voted': 'പേർ ബൂത്തിൽ വോട്ട് ചെയ്തു',
  'of ours still to vote': 'നമ്മുടെ ആളുകൾ ഇനിയും വോട്ട് ചെയ്യാനുണ്ട്',
  'No one is marked as voted yet.': 'ഇതുവരെ ആരെയും വോട്ട് ചെയ്തതായി അടയാളപ്പെടുത്തിയിട്ടില്ല.',
  'Everyone has voted.': 'എല്ലാവരും വോട്ട് ചെയ്തു.',
  'Everyone on this list has voted.': 'ഈ പട്ടികയിലെ എല്ലാവരും വോട്ട് ചെയ്തു.',
  'No one in this booth is noted on this side yet. Sides are noted on house visits.': 'ഈ ബൂത്തിൽ ഈ വിഭാഗത്തിൽ ആരെയും രേഖപ്പെടുത്തിയിട്ടില്ല. ഭവന സന്ദർശനത്തിലാണ് ഇത് രേഖപ്പെടുത്തുന്നത്.',
  'You can see the lists. The booth secretary, the branch secretary and the voter admin tick who voted.': 'നിങ്ങൾക്ക് പട്ടിക കാണാം. വോട്ട് ചെയ്തവരെ അടയാളപ്പെടുത്തുന്നത് ബൂത്ത് സെക്രട്ടറിയും ബ്രാഞ്ച് സെക്രട്ടറിയും വോട്ടർ അഡ്മിനുമാണ്.',
  'Ticks count for today only. The next election starts clean.': 'അടയാളങ്ങൾ ഇന്നത്തേക്ക് മാത്രം. അടുത്ത തിരഞ്ഞെടുപ്പിൽ പുതുതായി തുടങ്ങും.',
  'M': 'പു',
  'F': 'സ്ത്രീ',
  // Voters: above the branch (step 6)
  'Most neutral first, among those with 50 or more marked': 'കൂടുതൽ നിഷ്പക്ഷർ ഉള്ളവ ആദ്യം (50 പേരെങ്കിലും രേഖപ്പെടുത്തിയവയിൽ)',
  'Weakest first, among those with 50 or more marked': 'ദുർബലമായവ ആദ്യം (50 പേരെങ്കിലും രേഖപ്പെടുത്തിയവയിൽ)',
  'Open its dashboard': 'ഡാഷ്ബോർഡ് തുറക്കുക',
  'Lowest visited first': 'സന്ദർശനം കുറഞ്ഞവ ആദ്യം',
  'Numbers only. Voter names are seen by the branch and local committees.': 'എണ്ണങ്ങൾ മാത്രം. വോട്ടർമാരുടെ പേരുകൾ ബ്രാഞ്ച്, ലോക്കൽ കമ്മിറ്റികൾക്ക് മാത്രം.',
  'Numbers and charts only. Voter names are seen by the branch and local committees.': 'എണ്ണങ്ങളും ചാർട്ടുകളും മാത്രം. വോട്ടർമാരുടെ പേരുകൾ ബ്രാഞ്ച്, ലോക്കൽ കമ്മിറ്റികൾക്ക് മാത്രം.',
  // Voters: State overview (charts)
  'Overview': 'ആകെ ചിത്രം',
  'Booths and branches': 'ബൂത്തുകളും ബ്രാഞ്ചുകളും',
  'Booths with a branch': 'ബ്രാഞ്ച് ഉള്ള ബൂത്തുകൾ',
  'Have a booth secretary': 'ബൂത്ത് സെക്രട്ടറി ഉള്ളവ',
  'Branches at work this week': 'ഈ ആഴ്ച പ്രവർത്തിച്ച ബ്രാഞ്ചുകൾ',
  'Branches working on voters': 'വോട്ടർ പ്രവർത്തനം തുടങ്ങിയ ബ്രാഞ്ചുകൾ',
  'Voter admins chosen': 'നിശ്ചയിച്ച വോട്ടർ അഡ്മിൻമാർ',
  'Shared booths': 'പങ്കിട്ട ബൂത്തുകൾ',
  'Streets to settle': 'തീരുമാനിക്കാനുള്ള ഭാഗങ്ങൾ',
  'Booths with no branch': 'ബ്രാഞ്ച് ഇല്ലാത്ത ബൂത്തുകൾ',
  'Voters with no branch': 'ബ്രാഞ്ച് ഇല്ലാത്ത വോട്ടർമാർ',
  'Each week counts voters whose latest note was made that week.': 'ഓരോ ആഴ്ചയും, അവസാന വിവരം ആ ആഴ്ച രേഖപ്പെടുത്തിയ വോട്ടർമാരുടെ എണ്ണം.',
  'Jobs': 'തൊഴിൽ',
  'Needs help first': 'സഹായം വേണ്ടവ ആദ്യം',
  'Strongest first': 'ശക്തമായവ ആദ്യം',
  'No sides noted yet. They come from house visits.': 'ഇതുവരെ ഒന്നും രേഖപ്പെടുത്തിയിട്ടില്ല. ഭവന സന്ദർശനത്തിലാണ് ഇത് വരുന്നത്.',
  'Nothing noted yet.': 'ഇതുവരെ ഒന്നും രേഖപ്പെടുത്തിയിട്ടില്ല.',
  'Ours + can win': 'നമ്മുടെ + അനുകൂലമാക്കാവുന്നവർ',
  'UDF + BJP': 'യുഡിഎഫ് + ബിജെപി',
  'Ours, among noted': 'നമ്മുടെ (രേഖപ്പെടുത്തിയവരിൽ)',
  'Shares are among voters noted so far': 'ശതമാനം ഇതുവരെ രേഖപ്പെടുത്തിയ വോട്ടർമാരിൽ നിന്ന്',
  'of all voters': 'ആകെ വോട്ടർമാരുടെ',
  'Shares show once 50 voters are noted.': '50 വോട്ടർമാരെ രേഖപ്പെടുത്തിയ ശേഷം ശതമാനം കാണിക്കും.',
  'State › district › area › local › branch, the one that needs help first': 'സംസ്ഥാനം › ജില്ല › ഏരിയ › ലോക്കൽ › ബ്രാഞ്ച്, സഹായം വേണ്ടത് ആദ്യം',
  'Who the voters are': 'വോട്ടർമാർ ആരെല്ലാം',
  'on last week': 'കഴിഞ്ഞ ആഴ്ചയെക്കാൾ',
  'told': 'പറഞ്ഞവർ',
  'voters visited': 'വോട്ടർമാരെ സന്ദർശിച്ചു',
  '"Ours" is compared only where 50 or more voters are noted.': '50-ൽ അധികം വോട്ടർമാരെ രേഖപ്പെടുത്തിയ ഇടങ്ങളിൽ മാത്രം "നമ്മുടെ" താരതമ്യം ചെയ്യുന്നു.',
  // Voters: State overview, seats and funnel
  'From house visits': 'ഭവന സന്ദർശനത്തിൽ നിന്ന്',
  'Each dot is a constituency: are we ahead or behind among voters noted?': 'ഓരോ കുത്തും ഒരു മണ്ഡലം: രേഖപ്പെടുത്തിയ വോട്ടർമാരിൽ നമ്മൾ മുന്നിലോ പിന്നിലോ?',
  'ahead': 'മുന്നിൽ',
  'behind': 'പിന്നിൽ',
  'close': 'ഒപ്പത്തിനൊപ്പം',
  'Ahead by 10 or more': '10-ൽ കൂടുതൽ മുന്നിൽ',
  'Ahead by 3 to 10': '3 മുതൽ 10 വരെ മുന്നിൽ',
  'Close, within 3': 'ഒപ്പത്തിനൊപ്പം (3-നുള്ളിൽ)',
  'Behind by 3 to 10': '3 മുതൽ 10 വരെ പിന്നിൽ',
  'Behind by 10 or more': '10-ൽ കൂടുതൽ പിന്നിൽ',
  'Not enough visits yet': 'സന്ദർശനം മതിയായിട്ടില്ല',
  'Not a forecast. Only what workers saw or heard on visits; tap a colour for its constituencies.': 'ഇതൊരു പ്രവചനമല്ല. സന്ദർശനത്തിൽ പ്രവർത്തകർ കണ്ടതും കേട്ടതും മാത്രം; മണ്ഡലങ്ങൾ കാണാൻ ഒരു നിറത്തിൽ അമർത്തുക.',
  'From voter to vote': 'വോട്ടറിൽ നിന്ന് വോട്ടിലേക്ക്',
  'Side noted': 'നിലപാട് രേഖപ്പെടുത്തിയവർ',
  'With us (ours + can win)': 'നമ്മോടൊപ്പം (നമ്മുടെ + അനുകൂലമാക്കാവുന്നവർ)',
  'Will vote, said so': 'വോട്ട് ചെയ്യുമെന്ന് പറഞ്ഞവർ',
  'Bigger tile, more voters.': 'വലിയ കള്ളി, കൂടുതൽ വോട്ടർമാർ.',
  'Visited →': 'സന്ദർശനം →',
  'Strong, worked': 'ശക്തം, പ്രവർത്തിച്ചത്',
  'Needs a push': 'കൂടുതൽ ശ്രമം വേണം',
  // Voters: State page, new top and headlines
  'Of every 100 voters': 'ഓരോ 100 വോട്ടർമാരിലും',
  'is the largest group': 'ആണ് ഏറ്റവും വലിയ വിഭാഗം',
  'No sides noted yet': 'ഇതുവരെ ഒന്നും രേഖപ്പെടുത്തിയിട്ടില്ല',
  'visited this week': 'പേരെ ഈ ആഴ്ച കണ്ടു',
  'same as last week': 'കഴിഞ്ഞ ആഴ്ചയിലെ അത്ര തന്നെ',
  'of booths have a branch': 'ബൂത്തുകൾക്ക് ബ്രാഞ്ച് ഉണ്ട്',
  'largest age group': 'ഏറ്റവും കൂടുതൽ പ്രായം',
  'of those who told': 'പറഞ്ഞവരിൽ',
  'need transport': 'പേർക്ക് വാഹനം വേണം',
  'home voting': 'വീട്ടിൽ വോട്ട്',
  'needs the most help': 'ആണ് ഏറ്റവും സഹായം വേണ്ടത്',
  'Ahead in': 'മുന്നിൽ:',
  'Demo data': 'ഡെമോ വിവരം',
  'Real data': 'യഥാർത്ഥ വിവരം',
  'lists loaded for': 'പട്ടിക ചേർത്തത്',
  'voters visited so far': 'വോട്ടർമാരെ ഇതുവരെ സന്ദർശിച്ചു',
  'Kerala average': 'കേരള ശരാശരി',
  'Ours ↑': 'നമ്മുടെ ↑',
  // Voters: State page, needs attention
  'Fewest house visits of all districts. Call the district secretary.': 'ഏറ്റവും കുറവ് ഭവന സന്ദർശനം ഉള്ള ജില്ല. ജില്ലാ സെക്രട്ടറിയെ വിളിക്കുക.',
  'Visits fell': 'സന്ദർശനം കുറഞ്ഞു',
  'against': 'മുൻപ്',
  'last week': 'കഴിഞ്ഞ ആഴ്ച',
  'close fight': 'മണ്ഡലത്തിൽ കടുത്ത മത്സരം',
  'close fights': 'മണ്ഡലങ്ങളിൽ കടുത്ത മത്സരം',
  'Constituencies within 3 points among voters noted': 'രേഖപ്പെടുത്തിയ വോട്ടർമാരിൽ 3 പോയിന്റിനുള്ളിലുള്ള മണ്ഡലങ്ങൾ',
  'Behind in': 'പിന്നിൽ:',
  'Where UDF and BJP are ahead among voters noted': 'രേഖപ്പെടുത്തിയ വോട്ടർമാരിൽ യുഡിഎഫും ബിജെപിയും മുന്നിലുള്ളിടം',
  'booths have no branch': 'ബൂത്തുകൾക്ക് ബ്രാഞ്ച് ഇല്ല',
  'voters nobody is visiting yet': 'വോട്ടർമാരെ ഇതുവരെ ആരും സന്ദർശിക്കുന്നില്ല',
  'Two branches asked for the same street; the booth secretary decides': 'ഒരേ ഭാഗം രണ്ട് ബ്രാഞ്ചുകൾ ചോദിച്ചു; ബൂത്ത് സെക്രട്ടറി തീരുമാനിക്കും',
  'booths without a booth secretary': 'ബൂത്തുകൾക്ക് ബൂത്ത് സെക്രട്ടറി ഇല്ല',
  'Local secretaries choose them': 'ലോക്കൽ സെക്രട്ടറിമാരാണ് നിശ്ചയിക്കേണ്ടത്',
  'Nothing needs attention now.': 'ഇപ്പോൾ ശ്രദ്ധിക്കേണ്ടതായി ഒന്നുമില്ല.',
  'Showing real numbers': 'യഥാർത്ഥ എണ്ണങ്ങൾ കാണിക്കുന്നു',
  'Showing demo numbers': 'ഡെമോ എണ്ണങ്ങൾ കാണിക്കുന്നു',
  // DYFI / SFI committee tab
  'Committee tree': 'കമ്മിറ്റി ഘടന',
  'No one matches.': 'ആരെയും കണ്ടെത്തിയില്ല.',
  'Call a meeting': 'യോഗം വിളിക്കുക',
  'office-bearers': 'ഭാരവാഹികൾ',
  'without a secretary': 'എണ്ണത്തിന് സെക്രട്ടറിയില്ല',
  'Every one has a secretary': 'എല്ലാറ്റിനും സെക്രട്ടറിയുണ്ട്',
  'Name and mobile number': 'പേരും മൊബൈൽ നമ്പറും',
  'Search name, committee or number': 'പേര്, കമ്മിറ്റി അല്ലെങ്കിൽ നമ്പർ തിരയുക',
  'Search by name or place': 'പേരോ സ്ഥലമോ തിരയുക',
  'No meeting called yet.': 'ഇതുവരെ യോഗം വിളിച്ചിട്ടില്ല.',
  'No meeting held in the last 60 days.': 'കഴിഞ്ഞ 60 ദിവസത്തിൽ യോഗം നടന്നിട്ടില്ല.',
  'No meeting called. Call the next one: everyone gets a notice and a reminder.': 'യോഗം വിളിച്ചിട്ടില്ല. അടുത്തത് വിളിക്കുക: എല്ലാവർക്കും അറിയിപ്പും ഓർമ്മപ്പെടുത്തലും ലഭിക്കും.',
  "Members' names and phones are kept with the unit and the committee just above it. Open a unit to see who leads it.": 'അംഗങ്ങളുടെ പേരും ഫോണും യൂണിറ്റിനും തൊട്ടുമുകളിലെ കമ്മിറ്റിക്കും മാത്രം. ആരാണ് നയിക്കുന്നതെന്ന് കാണാൻ യൂണിറ്റ് തുറക്കുക.',
  // DYFI / SFI tabs
  'Posts to share': 'ഷെയർ ചെയ്യാനുള്ള പോസ്റ്റുകൾ',
  'new to share': 'പുതിയത് ഷെയർ ചെയ്യാൻ',
  'shared': 'ഷെയർ ചെയ്തു',
  'Share with photos': 'ഫോട്ടോകൾ സഹിതം ഷെയർ ചെയ്യുക',
  'Nothing to share yet. When your committees add what happened with photos, or a campaign starts, the posts appear here.': 'ഇപ്പോൾ ഷെയർ ചെയ്യാൻ ഒന്നുമില്ല. കമ്മിറ്റികൾ ഫോട്ടോ സഹിതം നടന്നത് ചേർക്കുമ്പോഴോ ക്യാമ്പയിൻ തുടങ്ങുമ്പോഴോ പോസ്റ്റുകൾ ഇവിടെ വരും.',
  'Posts are made from your programmes and campaigns. Photos of children at school programmes should not be shared.': 'പോസ്റ്റുകൾ നിങ്ങളുടെ പരിപാടികളിൽ നിന്നും ക്യാമ്പയിനുകളിൽ നിന്നുമാണ്. സ്കൂൾ പരിപാടികളിലെ കുട്ടികളുടെ ഫോട്ടോ ഷെയർ ചെയ്യരുത്.',
  'Committees above and below': 'മുകളിലും താഴെയുമുള്ള കമ്മിറ്റികൾ',
  'Nothing on this day. Tap to plan a programme.': 'ഈ ദിവസം ഒന്നുമില്ല. പരിപാടി പ്ലാൻ ചെയ്യാൻ അമർത്തുക.',
  'Programmes, reminders, reports and campaigns': 'പരിപാടികൾ, ഓർമ്മപ്പെടുത്തലുകൾ, റിപ്പോർട്ടുകൾ, ക്യാമ്പയിനുകൾ',
  'Only your name and mobile number are kept. Office-bearers of your unit and the committee just above it see them.': 'നിങ്ങളുടെ പേരും മൊബൈൽ നമ്പറും മാത്രമേ സൂക്ഷിക്കൂ. നിങ്ങളുടെ യൂണിറ്റിലെയും തൊട്ടു മുകളിലെ കമ്മിറ്റിയിലെയും ഭാരവാഹികൾക്ക് മാത്രം കാണാം.',
  'reports in': 'റിപ്പോർട്ടുകൾ ലഭിച്ചു',
  'Need a look': 'ശ്രദ്ധിക്കേണ്ടവ',
  'Every report is in, and none says Serious or Needs attention.': 'എല്ലാ റിപ്പോർട്ടുകളും ലഭിച്ചു; ഒന്നിലും ഗുരുതരമോ ശ്രദ്ധ വേണമെന്നോ ഇല്ല.',
  'report says Serious': 'റിപ്പോർട്ട് ഗുരുതരം എന്ന് പറയുന്നു',
  'reports say Serious': 'റിപ്പോർട്ടുകൾ ഗുരുതരം എന്ന് പറയുന്നു',
  'This month in': 'ഈ മാസം',
  'Our committee\'s programmes': 'നമ്മുടെ കമ്മിറ്റിയുടെ പരിപാടികൾ',
  'Latest from the units': 'യൂണിറ്റുകളിൽ നിന്ന് ഏറ്റവും പുതിയത്',
  'Across': 'ആകെ',
  'Held by the committees below in the last 30 days.': 'കഴിഞ്ഞ 30 ദിവസം താഴെയുള്ള കമ്മിറ്റികൾ നടത്തിയവ.',
  'Members\' names and phones are kept with the unit and the committee just above it.': 'അംഗങ്ങളുടെ പേരും ഫോണും യൂണിറ്റിനും തൊട്ടു മുകളിലെ കമ്മിറ്റിക്കും മാത്രമേ കാണാനാവൂ.',
  'committee has not sent the': 'കമ്മിറ്റി ഇതുവരെ അയച്ചിട്ടില്ല:',
  'committees have not sent the': 'കമ്മിറ്റികൾ ഇതുവരെ അയച്ചിട്ടില്ല:',
  'All done': 'എല്ലാം പൂർത്തിയായി',
  'Needs you': 'നിങ്ങളെ കാത്തിരിക്കുന്നത്',
  'Nothing waits for you. Reports are in and every programme has its "what happened".': 'ഒന്നും ബാക്കിയില്ല. റിപ്പോർട്ടുകൾ അയച്ചു, എല്ലാ പരിപാടികൾക്കും "നടന്നത്" ചേർത്തു.',
  'None running': 'ഒന്നും നടക്കുന്നില്ല',
  'running': 'നടക്കുന്നു',
  'Invites and photos': 'ക്ഷണങ്ങളും ഫോട്ടോകളും',
  'Nothing planned yet': 'ഇതുവരെ ഒന്നും പ്ലാൻ ചെയ്തിട്ടില്ല',
  'Members get a notice now and reminders the evening before and on the day.': 'അംഗങ്ങൾക്ക് ഉടൻ അറിയിപ്പും തലേന്ന് വൈകിട്ടും അന്നും ഓർമ്മപ്പെടുത്തലും കിട്ടും.',
  'Plan': 'പ്ലാൻ',
  'On WhatsApp, Facebook, Instagram': 'വാട്സ്ആപ്പിലും ഫേസ്ബുക്കിലും',
  'Invite people': 'ആളുകളെ ക്ഷണിക്കുക',
  'Bring friends to the next programmes.': 'അടുത്ത പരിപാടികളിലേക്ക് സുഹൃത്തുക്കളെ കൊണ്ടുവരൂ.',
  'Show what you did': 'നിങ്ങൾ ചെയ്തത് കാണിക്കൂ',
  'Last 30 days, with the photos.': 'കഴിഞ്ഞ 30 ദിവസം, ഫോട്ടോകൾ സഹിതം.',
  'Join us': 'ഞങ്ങളോടൊപ്പം ചേരൂ',
  'Could not share. Please try again.': 'ഷെയർ ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കൂ.',
  'photos': 'ഫോട്ടോകൾ',
  // DYFI / SFI campaigns
  'Ended': 'അവസാനിച്ചു',
  'Starts': 'തുടങ്ങുന്നത്',
  'Running': 'നടക്കുന്നു',
  'day left': 'ദിവസം ബാക്കി',
  'days left': 'ദിവസം ബാക്കി',
  '+ Start': '+ തുടങ്ങുക',
  'Start a campaign: every committee below is told, and the programmes they hold for it add up here.': 'ക്യാമ്പയിൻ തുടങ്ങൂ: താഴെയുള്ള എല്ലാ കമ്മിറ്റികളെയും അറിയിക്കും, അതിനായി നടത്തുന്ന പരിപാടികൾ ഇവിടെ കൂട്ടിച്ചേർക്കും.',
  'at a glance': 'ഒറ്റനോട്ടത്തിൽ',
  'sent the': 'അയച്ചു:',
  'This campaign is no longer here.': 'ഈ ക്യാമ്പയിൻ ഇപ്പോൾ ഇവിടെ ഇല്ല.',
  'Programme type': 'പരിപാടിയുടെ തരം',
  'No programme for this campaign yet. Units choose it when they plan a programme.': 'ഈ ക്യാമ്പയിനിൽ ഇതുവരെ പരിപാടി ഇല്ല. പരിപാടി പ്ലാൻ ചെയ്യുമ്പോൾ യൂണിറ്റുകൾ ഇത് തിരഞ്ഞെടുക്കും.',
  'End the campaign today': 'ക്യാമ്പയിൻ ഇന്ന് അവസാനിപ്പിക്കുക',
  'End the campaign today?': 'ക്യാമ്പയിൻ ഇന്ന് അവസാനിപ്പിക്കണോ?',
  'Units can no longer add programmes to it. The results stay.': 'യൂണിറ്റുകൾക്ക് ഇനി പരിപാടി ചേർക്കാനാവില്ല. ഫലങ്ങൾ നിലനിൽക്കും.',
  'End it': 'അവസാനിപ്പിക്കുക',
  'Campaign ended.': 'ക്യാമ്പയിൻ അവസാനിപ്പിച്ചു.',
  'units took part': 'യൂണിറ്റുകൾ പങ്കെടുത്തു',
  'By committee': 'കമ്മിറ്റി തിരിച്ച്',
  'held': 'നടന്നു',
  'Start a campaign': 'ക്യാമ്പയിൻ തുടങ്ങുക',
  'Name of the campaign': 'ക്യാമ്പയിന്റെ പേര്',
  'What units should do': 'യൂണിറ്റുകൾ ചെയ്യേണ്ടത്',
  'For example: a camp in every unit; note how many gave blood': 'ഉദാ: എല്ലാ യൂണിറ്റിലും ക്യാമ്പ്; എത്ര പേർ രക്തം നൽകി എന്ന് രേഖപ്പെടുത്തുക',
  'Programme type (optional)': 'പരിപാടിയുടെ തരം (നിർബന്ധമില്ല)',
  'From': 'മുതൽ',
  'The secretaries, presidents and reporters of every committee below are told now.': 'താഴെയുള്ള എല്ലാ കമ്മിറ്റികളിലെയും സെക്രട്ടറി, പ്രസിഡന്റ്, റിപ്പോർട്ടർമാരെ ഇപ്പോൾ അറിയിക്കും.',
  'Start campaign': 'ക്യാമ്പയിൻ തുടങ്ങുക',
  'Campaign started. The committees below have been told.': 'ക്യാമ്പയിൻ തുടങ്ങി. താഴെയുള്ള കമ്മിറ്റികളെ അറിയിച്ചു.',
  'Part of a campaign?': 'ഏതെങ്കിലും ക്യാമ്പയിന്റെ ഭാഗമാണോ?',
  'Other campaign (optional)': 'മറ്റ് ക്യാമ്പയിൻ (നിർബന്ധമില്ല)',
  'The programme date is outside the campaign.': 'പരിപാടിയുടെ തീയതി ക്യാമ്പയിൻ കാലയളവിന് പുറത്താണ്.',
  'This campaign is not for your committee.': 'ഈ ക്യാമ്പയിൻ നിങ്ങളുടെ കമ്മിറ്റിക്കുള്ളതല്ല.',
  'Only the secretary or president of a State or district committee can start a campaign.': 'സംസ്ഥാന / ജില്ലാ കമ്മിറ്റിയുടെ സെക്രട്ടറിക്കോ പ്രസിഡന്റിനോ മാത്രമേ ക്യാമ്പയിൻ തുടങ്ങാനാവൂ.',
  'Give the campaign a name.': 'ക്യാമ്പയിന് ഒരു പേര് നൽകുക.',
  'Choose when the campaign starts and ends.': 'ക്യാമ്പയിൻ തുടങ്ങുന്നതും അവസാനിക്കുന്നതും തിരഞ്ഞെടുക്കുക.',
  'The campaign must end today or later.': 'ക്യാമ്പയിൻ ഇന്നോ അതിനു ശേഷമോ അവസാനിക്കണം.',
  'A campaign can run for a year at most.': 'ഒരു ക്യാമ്പയിൻ പരമാവധി ഒരു വർഷം.',
  'This campaign can no longer be changed.': 'ഈ ക്യാമ്പയിൻ ഇനി മാറ്റാനാവില്ല.',
  'Could not load the results. Please try again.': 'ഫലങ്ങൾ ലോഡ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കൂ.',
  'Could not load the results. Check your connection and try again.': 'ഫലങ്ങൾ ലോഡ് ചെയ്യാനായില്ല. കണക്ഷൻ നോക്കി വീണ്ടും ശ്രമിക്കൂ.',
  // DYFI / SFI monthly report
  'Not said': 'പറഞ്ഞിട്ടില്ല',
  'Seen by the party': 'പാർട്ടി കണ്ടു',
  'Not sent yet': 'ഇതുവരെ അയച്ചിട്ടില്ല',
  'was due': 'അവസാന തീയതി',
  'due by': 'അവസാന തീയതി',
  'Monthly report': 'മാസ റിപ്പോർട്ട്',
  'Monthly reports': 'മാസ റിപ്പോർട്ടുകൾ',
  'To the party': 'പാർട്ടി',
  'by the 5th of each month': 'എല്ലാ മാസവും 5-നകം',
  'Earlier reports': 'മുൻ റിപ്പോർട്ടുകൾ',
  'Month still running': 'മാസം തീർന്നിട്ടില്ല',
  'month still running': 'മാസം തീർന്നിട്ടില്ല',
  'No report yet.': 'ഇതുവരെ റിപ്പോർട്ട് ഇല്ല.',
  'report': 'റിപ്പോർട്ട്',
  'From the programmes added in the app': 'ആപ്പിൽ ചേർത്ത പരിപാടികളിൽ നിന്ന്',
  'Send the': 'അയയ്ക്കണോ:',
  'report?': 'റിപ്പോർട്ട്?',
  'It goes to the party area secretary and the in-charge. You can correct it for 7 days.': 'ഇത് പാർട്ടി ഏരിയ സെക്രട്ടറിക്കും ചുമതലക്കാരനും പോകും. 7 ദിവസത്തിനകം തിരുത്താം.',
  'Report corrected.': 'റിപ്പോർട്ട് തിരുത്തി.',
  'Report sent to the Area Committee.': 'റിപ്പോർട്ട് ഏരിയ കമ്മിറ്റിക്ക് അയച്ചു.',
  'Draft saved.': 'ഡ്രാഫ്റ്റ് സേവ് ചെയ്തു.',
  'Tap to try again.': 'വീണ്ടും ശ്രമിക്കാൻ അമർത്തുക.',
  'programmes this month have no "what happened" yet. Add it so they count.': 'പരിപാടികൾക്ക് ഇതുവരെ "നടന്നത്" ചേർത്തിട്ടില്ല. എണ്ണത്തിൽ വരാൻ അത് ചേർക്കുക.',
  'The area secretary is told at once. For an incident that cannot wait, call them as well.': 'ഏരിയ സെക്രട്ടറിയെ ഉടൻ അറിയിക്കും. കാത്തിരിക്കാനാവാത്ത സംഭവമാണെങ്കിൽ ഫോണിലും വിളിക്കുക.',
  'Total members': 'ആകെ അംഗങ്ങൾ',
  'New this month': 'ഈ മാസം പുതിയവർ',
  'The full membership, not only the members who use the app.': 'ആപ്പ് ഉപയോഗിക്കുന്നവർ മാത്രമല്ല, മുഴുവൻ അംഗത്വം.',
  'What went well': 'നന്നായി നടന്നത്',
  'The main programmes and what came of them': 'പ്രധാന പരിപാടികളും അവയുടെ ഫലവും',
  'Problems of young people or students, and in the organisation': 'യുവാക്കളുടെ / വിദ്യാർത്ഥികളുടെ പ്രശ്നങ്ങൾ, സംഘടനയിലെ പ്രശ്നങ്ങൾ',
  'Help needed from the party': 'പാർട്ടിയിൽ നിന്ന് വേണ്ട സഹായം',
  'Speakers, support on an issue, anything else': 'പ്രസംഗകർ, ഒരു വിഷയത്തിൽ പിന്തുണ, മറ്റെന്തെങ്കിലും',
  'Write facts about activities and issues. Do not name people in allegations.': 'പ്രവർത്തനങ്ങളെയും പ്രശ്നങ്ങളെയും കുറിച്ചുള്ള വസ്തുതകൾ എഴുതുക. ആരോപണങ്ങളിൽ ആളുകളുടെ പേര് പറയരുത്.',
  'Save the correction': 'തിരുത്തൽ സേവ് ചെയ്യുക',
  'Send to the Area Committee': 'ഏരിയ കമ്മിറ്റിക്ക് അയയ്ക്കുക',
  'corrected': 'തിരുത്തി',
  'new this month': 'ഈ മാസം പുതിയവർ',
  'You see how things are going and the figures. The full report is read by the area secretary and the DYFI / SFI in-charge.': 'നിങ്ങൾക്ക് സ്ഥിതിയും കണക്കുകളും കാണാം. മുഴുവൻ റിപ്പോർട്ട് ഏരിയ സെക്രട്ടറിക്കും DYFI / SFI ചുമതലക്കാരനും മാത്രം.',
  'the party': 'പാർട്ടി',
  'Mark as seen': 'കണ്ടതായി രേഖപ്പെടുത്തുക',
  'Correct the report': 'റിപ്പോർട്ട് തിരുത്തുക',
  'A sent report can be corrected for 7 days.': 'അയച്ച റിപ്പോർട്ട് 7 ദിവസത്തിനകം തിരുത്താം.',
  'Note to the committee (optional)': 'കമ്മിറ്റിക്കുള്ള കുറിപ്പ് (നിർബന്ധമില്ല)',
  'A reply, a decision, help the party will give': 'മറുപടി, തീരുമാനം, പാർട്ടി നൽകുന്ന സഹായം',
  'The secretary and the reporter are told that the party has seen it.': 'പാർട്ടി കണ്ടുവെന്ന് സെക്രട്ടറിയെയും റിപ്പോർട്ടറെയും അറിയിക്കും.',
  'Marked as seen.': 'കണ്ടതായി രേഖപ്പെടുത്തി.',
  'Could not load the figures. Please try again.': 'കണക്കുകൾ ലോഡ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കൂ.',
  'Could not load the figures. Check your connection and try again.': 'കണക്കുകൾ ലോഡ് ചെയ്യാനായില്ല. കണക്ഷൻ നോക്കി വീണ്ടും ശ്രമിക്കൂ.',
  'Only the office-bearers and the reporter of this committee can write its report.': 'ഈ കമ്മിറ്റിയുടെ ഭാരവാഹികൾക്കും റിപ്പോർട്ടർക്കും മാത്രമേ റിപ്പോർട്ട് എഴുതാനാവൂ.',
  'Choose this month or one of the last two.': 'ഈ മാസമോ കഴിഞ്ഞ രണ്ട് മാസങ്ങളിൽ ഒന്നോ തിരഞ്ഞെടുക്കുക.',
  'This report was sent more than 7 days ago and can no longer be changed.': 'ഈ റിപ്പോർട്ട് അയച്ചിട്ട് 7 ദിവസം കഴിഞ്ഞു; ഇനി മാറ്റാനാവില്ല.',
  'Only the area secretary and the in-charge can mark this report as seen.': 'ഏരിയ സെക്രട്ടറിക്കും ചുമതലക്കാരനും മാത്രമേ കണ്ടതായി രേഖപ്പെടുത്താനാവൂ.',
  'Keep the note under 500 letters.': 'കുറിപ്പ് 500 അക്ഷരത്തിൽ താഴെയാക്കുക.',
  // DYFI / SFI on the party side
  'DYFI and SFI, by Area Committee': 'ഏരിയ കമ്മിറ്റി തിരിച്ച് DYFI, SFI',
  'Last': 'അവസാനം',
  'No DYFI or SFI committee is linked to this Area Committee yet.': 'ഈ ഏരിയ കമ്മിറ്റിയുമായി DYFI അല്ലെങ്കിൽ SFI കമ്മിറ്റി ഇതുവരെ ബന്ധിപ്പിച്ചിട്ടില്ല.',
  'No office-bearers named yet.': 'ഭാരവാഹികളെ ഇതുവരെ ചേർത്തിട്ടില്ല.',
  'No programme added yet': 'ഇതുവരെ പരിപാടി ചേർത്തിട്ടില്ല',
  'No programme added yet.': 'ഇതുവരെ പരിപാടി ചേർത്തിട്ടില്ല.',
  'Nothing planned yet.': 'ഇതുവരെ ഒന്നും പ്ലാൻ ചെയ്തിട്ടില്ല.',
  'Programmes held': 'നടന്ന പരിപാടികൾ',
  'Units active': 'സജീവ യൂണിറ്റുകൾ',
  'units active': 'യൂണിറ്റുകൾ സജീവം',
  'held this month': 'ഈ മാസം നടന്നു',
  'units held a programme in the last 30 days': 'യൂണിറ്റുകൾ കഴിഞ്ഞ 30 ദിവസത്തിൽ പരിപാടി നടത്തി',
  'No programme in 30 days': '30 ദിവസമായി പരിപാടി ഇല്ലാത്തവ',
  'DYFI / SFI': 'DYFI / SFI',
  'You see office-bearers, reports and photos. The rest of the Area Committee sees names, dates and counts. DYFI and SFI members are not shown here.': 'നിങ്ങൾക്ക് ഭാരവാഹികൾ, റിപ്പോർട്ടുകൾ, ഫോട്ടോകൾ കാണാം. ഏരിയ കമ്മിറ്റിയിലെ മറ്റുള്ളവർക്ക് പേരുകളും തീയതികളും എണ്ണവും മാത്രം. DYFI, SFI അംഗങ്ങളെ ഇവിടെ കാണിക്കില്ല.',
  'You see names, dates and counts. Office-bearers, reports and photos are seen by the area secretary and the DYFI / SFI in-charge.': 'നിങ്ങൾക്ക് പേരുകളും തീയതികളും എണ്ണവും കാണാം. ഭാരവാഹികൾ, റിപ്പോർട്ടുകൾ, ഫോട്ടോകൾ ഏരിയ സെക്രട്ടറിക്കും DYFI / SFI ചുമതലക്കാരനും മാത്രം.',
  'The one-line report and photos are seen by the area secretary and the DYFI / SFI in-charge.': 'ഒറ്റവരി റിപ്പോർട്ടും ഫോട്ടോകളും ഏരിയ സെക്രട്ടറിക്കും DYFI / SFI ചുമതലക്കാരനും മാത്രം കാണാം.',
  // DYFI / SFI programmes
  '+ Plan': '+ പ്ലാൻ ചെയ്യുക',
  'Add what happened': 'നടന്നത് ചേർക്കുക',
  'Change what happened': 'നടന്നത് തിരുത്തുക',
  'Already added?': 'നേരത്തെ ചേർത്തതാണോ?',
  'At school programmes, keep children\'s faces out of the photos.': 'സ്കൂൾ പരിപാടികളിൽ കുട്ടികളുടെ മുഖം ഫോട്ടോയിൽ വരാതെ നോക്കുക.',
  'Gallery': 'ഗാലറി',
  'Campaign (optional)': 'ക്യാമ്പയിൻ (നിർബന്ധമില്ല)',
  'Cancel it': 'റദ്ദാക്കുക',
  'Cancel the programme': 'പരിപാടി റദ്ദാക്കുക',
  'Cancel the programme?': 'പരിപാടി റദ്ദാക്കണോ?',
  'Cancelled': 'റദ്ദാക്കി',
  'Change date, time or place': 'തീയതി, സമയം, സ്ഥലം മാറ്റുക',
  'Done lately': 'അടുത്തിടെ നടന്നവ',
  'Everyone in this committee and below. Reminders go anyway.': 'ഈ കമ്മിറ്റിയിലും താഴെയുമുള്ള എല്ലാവർക്കും. ഓർമ്മപ്പെടുത്തൽ എന്തായാലും പോകും.',
  'Everyone who was told gets a notice.': 'അറിയിപ്പ് കിട്ടിയ എല്ലാവർക്കും വിവരം പോകും.',
  'Go back': 'തിരികെ',
  'It is another one': 'ഇത് വേറെ പരിപാടിയാണ്',
  'Last 60 days': 'കഴിഞ്ഞ 60 ദിവസം',
  'Notes for members (optional)': 'അംഗങ്ങൾക്കുള്ള കുറിപ്പ് (നിർബന്ധമില്ല)',
  'One line on how it went': 'എങ്ങനെ നടന്നു എന്ന് ഒരു വരി',
  'Over': 'കഴിഞ്ഞു',
  'Programme cancelled.': 'പരിപാടി റദ്ദാക്കി.',
  'Programme changed.': 'പരിപാടി മാറ്റി.',
  'Programme planned.': 'പരിപാടി പ്ലാൻ ചെയ്തു.',
  'Programme planned. Members have been told.': 'പരിപാടി പ്ലാൻ ചെയ്തു. അംഗങ്ങളെ അറിയിച്ചു.',
  'Reason (optional)': 'കാരണം (നിർബന്ധമില്ല)',
  'Reminder at 6 pm the day before and 7 am on the day': 'തലേന്ന് വൈകിട്ട് 6-നും അന്ന് രാവിലെ 7-നും ഓർമ്മപ്പെടുത്തും',
  'Said they would come': 'വരാമെന്ന് പറഞ്ഞവർ',
  'said they would come.': 'പേർ വരാമെന്ന് പറഞ്ഞിരുന്നു.',
  'Saved. It goes into the monthly report.': 'സേവ് ചെയ്തു. ഇത് മാസ റിപ്പോർട്ടിൽ ചേരും.',
  'This programme is no longer here.': 'ഈ പരിപാടി ഇപ്പോൾ ഇവിടെ ഇല്ല.',
  'Took part': 'പങ്കെടുത്തവർ',
  'took part': 'പേർ പങ്കെടുത്തു',
  'Type': 'തരം',
  'You can\'t come': 'നിങ്ങൾക്ക് വരാനാവില്ല',
  'can\'t come': 'പേർക്ക് വരാനാവില്ല',
  'coming': 'പേർ വരും',
  'on that day.': 'അന്നേ ദിവസം ഉണ്ട്.',
  'This committee already has': 'ഈ കമ്മിറ്റിക്ക് ഇതിനകം',
  'I\'ll come': 'ഞാൻ വരും',
  'Can\'t come': 'വരാനാവില്ല',
  'Nothing planned. Plan the next programme; members get a notice and a reminder.': 'ഒന്നും പ്ലാൻ ചെയ്തിട്ടില്ല. അടുത്ത പരിപാടി പ്ലാൻ ചെയ്യൂ; അംഗങ്ങൾക്ക് അറിയിപ്പും ഓർമ്മപ്പെടുത്തലും കിട്ടും.',
  'Plan a programme': 'പരിപാടി പ്ലാൻ ചെയ്യുക',
  'Change the programme': 'പരിപാടി മാറ്റുക',
  'Plan programme': 'പ്ലാൻ ചെയ്യുക',
  'Tell the members now': 'അംഗങ്ങളെ ഇപ്പോൾ അറിയിക്കുക',
  'Tell the members about the change': 'മാറ്റം അംഗങ്ങളെ അറിയിക്കുക',
  'On': 'തീയതി',
  'Choose the type of programme.': 'പരിപാടിയുടെ തരം തിരഞ്ഞെടുക്കുക.',
  'Give it a name.': 'ഒരു പേര് നൽകുക.',
  'Choose the date and time.': 'തീയതിയും സമയവും തിരഞ്ഞെടുക്കുക.',
  'Choose a date and time still to come.': 'വരാനിരിക്കുന്ന തീയതിയും സമയവും തിരഞ്ഞെടുക്കുക.',
  'Enter how many took part.': 'എത്ര പേർ പങ്കെടുത്തു എന്ന് നൽകുക.',
  'Could not open the photos.': 'ഫോട്ടോകൾ തുറക്കാനായില്ല.',
  'Add what happened once the programme has started.': 'പരിപാടി തുടങ്ങിയ ശേഷം നടന്നത് ചേർക്കാം.',
  'Answer yes or no.': 'വരും അല്ലെങ്കിൽ ഇല്ല എന്ന് പറയുക.',
  'Choose a date within the next year.': 'ഒരു വർഷത്തിനുള്ളിലെ തീയതി തിരഞ്ഞെടുക്കുക.',
  'Only office-bearers and the reporter can add what happened.': 'ഭാരവാഹികൾക്കും റിപ്പോർട്ടർക്കും മാത്രമേ നടന്നത് ചേർക്കാനാവൂ.',
  'Only office-bearers and the reporter can cancel a programme.': 'ഭാരവാഹികൾക്കും റിപ്പോർട്ടർക്കും മാത്രമേ പരിപാടി റദ്ദാക്കാനാവൂ.',
  'Only office-bearers and the reporter can plan programmes.': 'ഭാരവാഹികൾക്കും റിപ്പോർട്ടർക്കും മാത്രമേ പരിപാടി പ്ലാൻ ചെയ്യാനാവൂ.',
  'Photo not found.': 'ഫോട്ടോ കണ്ടെത്താനായില്ല.',
  'This programme can no longer be cancelled.': 'ഈ പരിപാടി ഇനി റദ്ദാക്കാനാവില്ല.',
  'This programme can no longer be changed.': 'ഈ പരിപാടി ഇനി മാറ്റാനാവില്ല.',
  'This programme is not for your unit.': 'ഈ പരിപാടി നിങ്ങളുടെ യൂണിറ്റിനുള്ളതല്ല.',
  'This programme is over.': 'ഈ പരിപാടി കഴിഞ്ഞു.',
  'This programme was cancelled.': 'ഈ പരിപാടി റദ്ദാക്കി.',
  'This was added more than 7 days ago and can no longer be changed.': 'ഇത് 7 ദിവസത്തിലേറെ മുമ്പ് ചേർത്തതാണ്; ഇനി മാറ്റാനാവില്ല.',
  'President': 'പ്രസിഡന്റ്',
  'Reporter': 'റിപ്പോർട്ടർ',
  'Units': 'യൂണിറ്റുകൾ',
  'Unit': 'യൂണിറ്റ്',
  'Block Committee': 'ബ്ലോക്ക് കമ്മിറ്റി',
  'Mekhala Committee': 'മേഖലാ കമ്മിറ്റി',
  'Block Committees': 'ബ്ലോക്ക് കമ്മിറ്റികൾ',
  'Mekhala Committees': 'മേഖലാ കമ്മിറ്റികൾ',
  'Campus': 'ക്യാമ്പസ്',
  'Enter the full name.': 'മുഴുവൻ പേര് നൽകുക.',
  'Your committees': 'നിങ്ങളുടെ കമ്മിറ്റികൾ',
  'Could not load. Pull down to try again.': 'ലോഡ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കാൻ താഴേക്ക് വലിക്കുക.',
  'You hold no DYFI or SFI position now. Ask your unit secretary.': 'ഇപ്പോൾ നിങ്ങൾക്ക് ഡിവൈഎഫ്ഐയിലോ എസ്എഫ്ഐയിലോ സ്ഥാനമില്ല. യൂണിറ്റ് സെക്രട്ടറിയോട് ചോദിക്കുക.',
  'You are': 'നിങ്ങൾ',
  'Name one reporter who logs programmes with photos on the day.': 'പരിപാടി നടന്ന ദിവസം തന്നെ ഫോട്ടോ സഹിതം രേഖപ്പെടുത്താൻ ഒരു റിപ്പോർട്ടറെ നിയമിക്കുക.',
  '+ Add': '+ ചേർക്കുക',
  'Name one': 'നിയമിക്കുക',
  'No members yet. Add the first one.': 'ഇതുവരെ അംഗങ്ങളില്ല. ആദ്യത്തെയാളെ ചേർക്കുക.',
  'No members yet.': 'ഇതുവരെ അംഗങ്ങളില്ല.',
  'When your unit plans a programme, it shows here with a reminder the day before.': 'യൂണിറ്റ് ഒരു പരിപാടി നിശ്ചയിക്കുമ്പോൾ അത് ഇവിടെ കാണാം; തലേന്ന് ഓർമ്മപ്പെടുത്തലും ലഭിക്കും.',
  'Who leads you': 'നിങ്ങളെ നയിക്കുന്നവർ',
  'No secretary yet': 'സെക്രട്ടറി ഇല്ല',
  'below': 'താഴെ',
  'Not named yet': 'ഇതുവരെ നിയമിച്ചിട്ടില്ല',
  'Also a party member': 'പാർട്ടി അംഗവും',
  'Remove from unit': 'യൂണിറ്റിൽ നിന്ന് നീക്കുക',
  'They leave this unit and can no longer open it. Their record is kept with today\'s date.': 'ഇവർ ഈ യൂണിറ്റിൽ നിന്ന് ഒഴിവാകും; ഇനി ഇത് തുറക്കാനാവില്ല. ഇന്നത്തെ തീയതിയോടെ രേഖ സൂക്ഷിക്കും.',
  'removed from the unit.': 'യൂണിറ്റിൽ നിന്ന് നീക്കി.',
  'added.': 'ചേർത്തു.',
  'is now': 'ഇനി',
  'steps down. Their record is kept.': 'സ്ഥാനമൊഴിയുന്നു. രേഖ സൂക്ഷിക്കും.',
  'This person is 18 or over': 'ഇവർക്ക് 18 വയസ്സോ അതിൽ കൂടുതലോ ഉണ്ട്',
  'They sign in with this number. They see their unit\'s programmes, not reports or other members.': 'ഈ നമ്പർ ഉപയോഗിച്ച് ലോഗിൻ ചെയ്യാം. യൂണിറ്റിന്റെ പരിപാടികൾ കാണാം; റിപ്പോർട്ടുകളും മറ്റ് അംഗങ്ങളെയും കാണില്ല.',
  'They sign in with this number and look after this committee from today.': 'ഈ നമ്പർ ഉപയോഗിച്ച് ലോഗിൻ ചെയ്ത് ഇന്നുമുതൽ ഈ കമ്മിറ്റിയുടെ ചുമതല വഹിക്കും.',
  'Only the name and mobile number are kept. No address, caste or religion.': 'പേരും മൊബൈൽ നമ്പറും മാത്രം സൂക്ഷിക്കും. വിലാസമോ ജാതിയോ മതമോ ഇല്ല.',
  'logs programmes with photos on the day': 'പരിപാടി നടന്ന ദിവസം ഫോട്ടോ സഹിതം രേഖപ്പെടുത്തും',
  'Name or phone number': 'പേര് അല്ലെങ്കിൽ ഫോൺ നമ്പർ',
  'Add members first, then name one of them.': 'ആദ്യം അംഗങ്ങളെ ചേർക്കുക, പിന്നെ അവരിൽ ഒരാളെ നിയമിക്കുക.',
  'No one found.': 'ആരെയും കണ്ടെത്തിയില്ല.',
  'is now the reporter.': 'ഇനി റിപ്പോർട്ടർ.',
  'No reporter': 'റിപ്പോർട്ടർ വേണ്ട',
  'Reporter removed.': 'റിപ്പോർട്ടറെ നീക്കി.',
  'You can sign in again with your mobile number.': 'മൊബൈൽ നമ്പർ ഉപയോഗിച്ച് വീണ്ടും ലോഗിൻ ചെയ്യാം.',
  'Only people aged 18 or over can be added.': 'പതിനെട്ട് വയസ്സ് തികഞ്ഞവരെ മാത്രമേ ചേർക്കാനാകൂ.',
  'Already a member of this unit.': 'ഇതിനകം ഈ യൂണിറ്റിലെ അംഗമാണ്.',
  'Only the secretary of this unit or a committee above it can add members.': 'ഈ യൂണിറ്റിന്റെയോ മുകളിലെ കമ്മിറ്റിയുടെയോ സെക്രട്ടറിക്ക് മാത്രമേ അംഗങ്ങളെ ചേർക്കാനാകൂ.',
  'Only the secretary can name the reporter.': 'സെക്രട്ടറിക്ക് മാത്രമേ റിപ്പോർട്ടറെ നിയമിക്കാനാകൂ.',
  'Choose someone from this committee or below it.': 'ഈ കമ്മിറ്റിയിൽ നിന്നോ താഴെ നിന്നോ ഒരാളെ തിരഞ്ഞെടുക്കുക.',
  'The secretary can already log programmes. Choose someone else.': 'സെക്രട്ടറിക്ക് ഇപ്പോൾ തന്നെ പരിപാടികൾ രേഖപ്പെടുത്താം. മറ്റൊരാളെ തിരഞ്ഞെടുക്കുക.',
  'The committee above records a new secretary or president.': 'പുതിയ സെക്രട്ടറിയെയോ പ്രസിഡന്റിനെയോ മുകളിലെ കമ്മിറ്റിയാണ് രേഖപ്പെടുത്തുന്നത്.',
  'You cannot remove this member.': 'ഈ അംഗത്തെ നീക്കാനാവില്ല.',
  'Members are added to a unit.': 'അംഗങ്ങളെ യൂണിറ്റിലാണ് ചേർക്കുന്നത്.',
  'DYFI in-charge': 'ഡിവൈഎഫ്ഐ ചുമതലക്കാരൻ',
  'SFI in-charge': 'എസ്എഫ്ഐ ചുമതലക്കാരൻ',
  'Reads the DYFI reports of an area committee and follows them up': 'ഏരിയ കമ്മിറ്റിയുടെ ഡിവൈഎഫ്ഐ റിപ്പോർട്ടുകൾ വായിച്ച് തുടർനടപടി എടുക്കുന്നു',
  'Reads the SFI reports of an area committee and follows them up': 'ഏരിയ കമ്മിറ്റിയുടെ എസ്എഫ്ഐ റിപ്പോർട്ടുകൾ വായിച്ച് തുടർനടപടി എടുക്കുന്നു',
  'Read every monthly DYFI report of your area': 'ഏരിയയിലെ എല്ലാ ഡിവൈഎഫ്ഐ മാസ റിപ്പോർട്ടുകളും വായിക്കുക',
  'Read every monthly SFI report of your area': 'ഏരിയയിലെ എല്ലാ എസ്എഫ്ഐ മാസ റിപ്പോർട്ടുകളും വായിക്കുക',
  'Call the block secretary when a report is late or asks for help': 'റിപ്പോർട്ട് വൈകുകയോ സഹായം ചോദിക്കുകയോ ചെയ്താൽ ബ്ലോക്ക് സെക്രട്ടറിയെ വിളിക്കുക',
  'Call the SFI area secretary when a report is late or asks for help': 'റിപ്പോർട്ട് വൈകുകയോ സഹായം ചോദിക്കുകയോ ചെയ്താൽ എസ്എഫ്ഐ ഏരിയ സെക്രട്ടറിയെ വിളിക്കുക',
  'Bring DYFI work to the area committee meeting': 'ഡിവൈഎഫ്ഐ പ്രവർത്തനം ഏരിയ കമ്മിറ്റി യോഗത്തിൽ അവതരിപ്പിക്കുക',
  'Bring SFI work to the area committee meeting': 'എസ്എഫ്ഐ പ്രവർത്തനം ഏരിയ കമ്മിറ്റി യോഗത്തിൽ അവതരിപ്പിക്കുക',
  'Respect DYFI as a separate organisation: follow up, do not run it': 'ഡിവൈഎഫ്ഐ സ്വതന്ത്ര സംഘടനയാണ്: തുടർനടപടി എടുക്കുക, നടത്തിക്കൊണ്ടുപോകരുത്',
  'Respect SFI as a separate organisation: follow up, do not run it': 'എസ്എഫ്ഐ സ്വതന്ത്ര സംഘടനയാണ്: തുടർനടപടി എടുക്കുക, നടത്തിക്കൊണ്ടുപോകരുത്',
  // Home and module tabs
  "From AI's general knowledge": 'AI-യുടെ പൊതുവിജ്ഞാനത്തിൽ നിന്ന്',
  'Not from the party library, and no sources. AI can make mistakes — check before you use it.': 'പാർട്ടി ലൈബ്രറിയിൽ നിന്നല്ല, സ്രോതസ്സുകളുമില്ല. AI-ക്ക് തെറ്റുപറ്റാം — ഉപയോഗിക്കുന്നതിന് മുമ്പ് പരിശോധിക്കൂ.',
  'Same as my question': 'ചോദ്യത്തിന്റെ ഭാഷയിൽ',
  'Answer in': 'ഉത്തരം ഏത് ഭാഷയിൽ',
  'A Malayalam or Manglish question gets a Malayalam answer': 'മലയാളത്തിലോ മംഗ്ലീഷിലോ ചോദിച്ചാൽ ഉത്തരം മലയാളത്തിൽ',
  'Answer: same language': 'ഉത്തരം: ചോദ്യത്തിന്റെ ഭാഷ',
  'Rename chat': 'ചാറ്റിന്റെ പേര് മാറ്റുക',
  'Delete all chats?': 'എല്ലാ ചാറ്റുകളും ഡിലീറ്റ് ചെയ്യണോ?',
  'Delete this chat?': 'ഈ ചാറ്റ് ഡിലീറ്റ് ചെയ്യണോ?',
  'It is removed from your chats. The State study team keeps the questions in its question log.': 'ഇത് നിങ്ങളുടെ ചാറ്റുകളിൽ നിന്ന് നീക്കും. ചോദ്യങ്ങൾ സംസ്ഥാന പഠന ടീമിന്റെ ചോദ്യ രേഖയിൽ ഉണ്ടാകും.',
  'Delete all': 'എല്ലാം ഡിലീറ്റ് ചെയ്യുക',
  'Chat deleted.': 'ചാറ്റ് ഡിലീറ്റ് ചെയ്തു.',
  'All chats deleted.': 'എല്ലാ ചാറ്റുകളും ഡിലീറ്റ് ചെയ്തു.',
  'Not renamed': 'പേര് മാറ്റിയില്ല',
  'Not deleted': 'ഡിലീറ്റ് ചെയ്തില്ല',
  'Could not open the chat': 'ചാറ്റ് തുറക്കാനായില്ല',
  'Copy': 'കോപ്പി',
  'What would you like to learn?': 'എന്താണ് അറിയേണ്ടത്?',
  'Your chats will appear here.': 'നിങ്ങളുടെ ചാറ്റുകൾ ഇവിടെ കാണാം.',
  'Delete all chats': 'എല്ലാ ചാറ്റുകളും ഡിലീറ്റ് ചെയ്യുക',
  'Previous 7 days': 'കഴിഞ്ഞ 7 ദിവസം',
  'Previous 30 days': 'കഴിഞ്ഞ 30 ദിവസം',
  'Older': 'പഴയവ',
  'Rename': 'പേര് മാറ്റുക',
  'AI can make mistakes. Check important facts in the sources.': 'AI-ക്ക് തെറ്റുപറ്റാം. പ്രധാന കാര്യങ്ങൾ സ്രോതസ്സിൽ പരിശോധിക്കൂ.',
  'The library': 'ലൈബ്രറി',
  'For secretaries and study admins': 'സെക്രട്ടറിമാർക്കും പഠന അഡ്മിൻമാർക്കും',
  'Ask about a document, a date or a leader': 'ഒരു രേഖയെക്കുറിച്ചോ തീയതിയെക്കുറിച്ചോ നേതാവിനെക്കുറിച്ചോ ചോദിക്കാം',
  'Kind': 'തരം',
  'Pages': 'പേജുകൾ',
  'Reading time': 'വായനാ സമയം',
  'Size': 'വലുപ്പം',
  'Books, class notes, reports, history': 'പുസ്തകങ്ങൾ, ക്ലാസ് കുറിപ്പുകൾ, റിപ്പോർട്ടുകൾ, ചരിത്രം',
  'Books & Documents': 'പുസ്തകങ്ങളും രേഖകളും',
  'Books & documents': 'പുസ്തകങ്ങളും രേഖകളും',
  'Party books, official documents, committee reports, studies and articles': 'പാർട്ടി പുസ്തകങ്ങൾ, ഔദ്യോഗിക രേഖകൾ, കമ്മിറ്റി റിപ്പോർട്ടുകൾ, പഠനങ്ങൾ, ലേഖനങ്ങൾ',
  'Committee report': 'കമ്മിറ്റി റിപ്പോർട്ട്',
  'Study assistant': 'പഠന അസിസ്റ്റന്റ്',
  'Library first · then the web': 'ആദ്യം ലൈബ്രറി · പിന്നെ ഇന്റർനെറ്റ്',
  'Try asking': 'ഇങ്ങനെ ചോദിച്ചുനോക്കൂ',
  'Something went wrong. Please try again.': 'എന്തോ പിശക് സംഭവിച്ചു. വീണ്ടും ശ്രമിക്കൂ.',
  'Your committee secretary will see this request.': 'നിങ്ങളുടെ കമ്മിറ്റി സെക്രട്ടറിക്ക് ഈ അഭ്യർത്ഥന കാണാം.',
  'Request sent': 'അഭ്യർത്ഥന അയച്ചു',
  'Ask in Malayalam or English…': 'മലയാളത്തിലോ ഇംഗ്ലീഷിലോ ചോദിക്കൂ…',
  'From the party library': 'പാർട്ടി ലൈബ്രറിയിൽ നിന്ന്',
  'Answers come from approved party documents first, with the document and page.': 'ഉത്തരങ്ങൾ ആദ്യം പാർട്ടി അംഗീകരിച്ച രേഖകളിൽ നിന്ന് — രേഖയും പേജും സഹിതം.',
  'From the web': 'ഇന്റർനെറ്റിൽ നിന്ന്',
  'If the library has nothing, the AI searches the internet. Not party-approved — check the sources.': 'ലൈബ്രറിയിൽ ഇല്ലെങ്കിൽ AI ഇന്റർനെറ്റിൽ തിരയും. ഇത് പാർട്ടി അംഗീകരിച്ചതല്ല — ഉറവിടങ്ങൾ പരിശോധിക്കുക.',
  'AI can make mistakes': 'AI-ക്ക് തെറ്റ് പറ്റാം',
  'Always check important facts in the source.': 'പ്രധാന വസ്തുതകൾ ഉറവിടത്തിൽ പരിശോധിക്കുക.',
  'Looking in the party library…': 'പാർട്ടി ലൈബ്രറിയിൽ തിരയുന്നു…',
  'Not in the party library — found on the web': 'പാർട്ടി ലൈബ്രറിയിൽ ഇല്ല — ഇന്റർനെറ്റിൽ കണ്ടെത്തിയത്',
  'Not party-approved. AI can make mistakes — check the sources.': 'പാർട്ടി അംഗീകരിച്ചതല്ല. AI-ക്ക് തെറ്റ് പറ്റാം — ഉറവിടങ്ങൾ പരിശോധിക്കുക.',
  'Not found': 'കണ്ടെത്തിയില്ല',
  'The library and the web did not give a reliable answer. The assistant does not guess. You can ask for material on this topic.': 'ലൈബ്രറിയിലും ഇന്റർനെറ്റിലും വിശ്വസനീയമായ ഉത്തരം കണ്ടെത്തിയില്ല. പഠന അസിസ്റ്റന്റ് ഊഹിച്ച് ഉത്തരം നൽകില്ല. ഈ വിഷയത്തിൽ സാമഗ്രി ആവശ്യപ്പെടാം.',
  'Sources': 'ഉറവിടങ്ങൾ',
  'Helpful': 'ഉപകാരപ്പെട്ടു',
  'Not helpful': 'ഉപകാരപ്പെട്ടില്ല',
  'Requested': 'ആവശ്യപ്പെട്ടു',
  'Request material': 'സാമഗ്രി ആവശ്യപ്പെടുക',
  'Opens the web page': 'വെബ് പേജ് തുറക്കും',
  'Material requests': 'സാമഗ്രി അഭ്യർത്ഥനകൾ',
  'Mark as answered': 'മറുപടി നൽകിയതായി രേഖപ്പെടുത്തുക',
  'Close the request': 'അഭ്യർത്ഥന അടയ്ക്കുക',
  'e.g. Added the class notes on land reform': 'ഉദാ: ഭൂപരിഷ്കരണത്തെക്കുറിച്ചുള്ള ക്ലാസ് കുറിപ്പ് ചേർത്തു',
  'Why it is closed (optional)': 'അടയ്ക്കാനുള്ള കാരണം (വേണമെങ്കിൽ)',
  'The member has been told.': 'അംഗത്തെ അറിയിച്ചു.',
  'No open requests': 'തുറന്ന അഭ്യർത്ഥനകളില്ല',
  'Nothing closed yet': 'ഇതുവരെ ഒന്നും അടച്ചിട്ടില്ല',
  'When members ask for material the library does not have, it appears here.': 'ലൈബ്രറിയിൽ ഇല്ലാത്ത സാമഗ്രി അംഗങ്ങൾ ആവശ്യപ്പെടുമ്പോൾ അത് ഇവിടെ കാണാം.',
  'Topics members asked the library for': 'അംഗങ്ങൾ ലൈബ്രറിയിൽ ആവശ്യപ്പെട്ട വിഷയങ്ങൾ',
  'Ask the study assistant': 'പഠന അസിസ്റ്റന്റിനോട് ചോദിക്കൂ',
  'Answers from the party library, with the page': 'പാർട്ടി ലൈബ്രറിയിൽ നിന്നുള്ള ഉത്തരം, പേജ് സഹിതം',
  "From the party's own publications": 'പാർട്ടിയുടെ സ്വന്തം പ്രസിദ്ധീകരണങ്ങളിൽ നിന്ന്',
  'Add a news link': 'വാർത്താ ലിങ്ക് ചേർക്കുക',
  'News sources': 'വാർത്താ ഉറവിടങ്ങൾ',
  'No news yet': 'ഇതുവരെ വാർത്തകളില്ല',
  'News from Deshabhimani, Chintha, the party website and the YouTube channel will appear here.': 'ദേശാഭിമാനി, ചിന്ത, പാർട്ടി വെബ്സൈറ്റ്, യൂട്യൂബ് ചാനൽ എന്നിവയിലെ വാർത്തകൾ ഇവിടെ കാണാം.',
  'Original article': 'മൂല ലേഖനം',
  'Watch on YouTube': 'യൂട്യൂബിൽ കാണുക',
  'Read the original article': 'മൂല ലേഖനം വായിക്കുക',
  'Related study material': 'ബന്ധപ്പെട്ട പഠന രേഖകൾ',
  'Add a feed': 'ഫീഡ് ചേർക്കുക',
  'Not checked yet': 'ഇതുവരെ പരിശോധിച്ചിട്ടില്ല',
  'Checked': 'പരിശോധിച്ചത്',
  'Feed address (RSS)': 'ഫീഡ് വിലാസം (RSS)',
  'e.g. Deshabhimani — Kerala': 'ഉദാ: ദേശാഭിമാനി — കേരളം',
  'Write the name and the full feed address (https://…).': 'പേരും പൂർണ ഫീഡ് വിലാസവും (https://…) എഴുതുക.',
  'Feed added. Its news comes in within the hour.': 'ഫീഡ് ചേർത്തു. ഒരു മണിക്കൂറിനകം വാർത്തകൾ എത്തും.',
  'Only State study admins can add feeds.': 'സംസ്ഥാന പഠന അഡ്മിൻമാർക്ക് മാത്രമേ ഫീഡ് ചേർക്കാനാകൂ.',
  'New items from these feeds are added every hour. Deshabhimani, Chintha and the party website need a feed (RSS) address from their web teams; until then, add their articles with "Add a news link".': 'ഈ ഫീഡുകളിലെ പുതിയവ ഓരോ മണിക്കൂറിലും സ്വയം ചേർക്കും. ദേശാഭിമാനി, ചിന്ത, പാർട്ടി വെബ്സൈറ്റ് എന്നിവയ്ക്ക് അവരുടെ വെബ് ടീമിൽ നിന്ന് ഫീഡ് (RSS) വിലാസം വേണം; അതുവരെ "വാർത്താ ലിങ്ക് ചേർക്കുക" വഴി ലേഖനങ്ങൾ ചേർക്കുക.',
  'Opening…': 'തുറക്കുന്നു…',
  'Opening the book…': 'പുസ്തകം തുറക്കുന്നു…',
  'Bookmarks and notes': 'ബുക്ക്മാർക്കും കുറിപ്പുകളും',
  'Bookmark': 'ബുക്ക്മാർക്ക്',
  'Listen': 'കേൾക്കാം',
  'Bookmark removed.': 'ബുക്ക്മാർക്ക് നീക്കി.',
  'Listening in Malayalam comes in the next phase.': 'മലയാളത്തിൽ കേൾക്കാനുള്ള സൗകര്യം അടുത്ത ഘട്ടത്തിൽ.',
  'Note saved.': 'കുറിപ്പ് സേവ് ചെയ്തു.',
  'The line it is about (optional)': 'ഏത് വരിയെക്കുറിച്ച് (നിർബന്ധമില്ല)',
  'My note': 'എന്റെ കുറിപ്പ്',
  'Save note': 'കുറിപ്പ് സേവ് ചെയ്യുക',
  'Bookmark a page or write a note, and it shows here.': 'ഒരു പേജ് ബുക്ക്മാർക്ക് ചെയ്യുകയോ കുറിപ്പ് എഴുതുകയോ ചെയ്താൽ ഇവിടെ കാണാം.',
  'Page': 'പേജ്',
  'Write the name.': 'പേര് എഴുതുക.',
  'In the library': 'ലൈബ്രറിയിൽ',
  'Timeline': 'കാലരേഖ',
  'Biographies': 'ജീവചരിത്രങ്ങൾ',
  'Archive photos': 'ആർക്കൈവ് ഫോട്ടോകൾ',
  'Archive documents': 'ആർക്കൈവ് രേഖകൾ',
  'No events yet': 'ഇതുവരെ സംഭവങ്ങളില്ല',
  'Events are added with their year and source, and checked before members see them.': 'ഓരോ സംഭവവും വർഷവും ഉറവിടവും സഹിതം ചേർത്ത്, അംഗങ്ങൾ കാണും മുമ്പ് പരിശോധിക്കുന്നു.',
  'No biographies yet': 'ഇതുവരെ ജീവചരിത്രങ്ങളില്ല',
  'Lives of leaders and martyrs, with their sources.': 'നേതാക്കളുടെയും രക്തസാക്ഷികളുടെയും ജീവിതം, ഉറവിടങ്ങൾ സഹിതം.',
  'No archive photos yet': 'ഇതുവരെ ആർക്കൈവ് ഫോട്ടോകളില്ല',
  'No archive documents yet': 'ഇതുവരെ ആർക്കൈവ് രേഖകളില്ല',
  'Study Centre': 'പഠന കേന്ദ്രം',
  'Read · Search · Learn': 'വായിക്കാം · തിരയാം · പഠിക്കാം',
  'Book, topic, person…': 'പുസ്തകം, വിഷയം, വ്യക്തി…',
  "Today's reading": 'ഇന്നത്തെ വായന',
  'Continue reading': 'തുടർന്ന് വായിക്കുക',
  'Recently added': 'പുതുതായി ചേർത്തവ',
  'Books & Publications': 'പുസ്തകങ്ങളും പ്രസിദ്ധീകരണങ്ങളും',
  'Research & Articles': 'ഗവേഷണവും ലേഖനങ്ങളും',
  'Party Learning Documents': 'പാർട്ടി പഠന രേഖകൾ',
  'History & Archives': 'ചരിത്രവും ആർക്കൈവ്സും',
  'News, media': 'വാർത്ത, മാധ്യമം',
  'Research': 'ഗവേഷണം',
  'Learning docs': 'പഠന രേഖകൾ',
  'Learning paths': 'പഠന പാതകൾ',
  'Next phase': 'അടുത്ത ഘട്ടത്തിൽ',
  'Coming soon': 'ഉടൻ വരുന്നു',
  '1 item': '1 ഇനം',
  'Party publications, official documents and approved reading': 'പാർട്ടി പ്രസിദ്ധീകരണങ്ങൾ, ഔദ്യോഗിക രേഖകൾ, അംഗീകൃത വായനാ സാമഗ്രികൾ',
  "From the party's own daily, weeklies, website and channel": 'പാർട്ടിയുടെ ദിനപത്രം, വാരികകൾ, വെബ്സൈറ്റ്, ചാനൽ എന്നിവയിൽ നിന്ന്',
  'Studies, reports and articles chosen by admins': 'അഡ്മിൻ തിരഞ്ഞെടുത്ത പഠനങ്ങളും റിപ്പോർട്ടുകളും ലേഖനങ്ങളും',
  'Class notes, study aids and training material': 'ക്ലാസ് കുറിപ്പുകൾ, പഠന സഹായികൾ, പരിശീലന രേഖകൾ',
  'Timeline, biographies, archive photos and documents': 'കാലരേഖ, ജീവചരിത്രങ്ങൾ, ആർക്കൈവ് ഫോട്ടോകൾ, രേഖകൾ',
  'Party publication': 'പാർട്ടി പ്രസിദ്ധീകരണം',
  'Official document': 'ഔദ്യോഗിക രേഖ',
  'History publication': 'ചരിത്ര പ്രസിദ്ധീകരണം',
  'Classic in Malayalam': 'ക്ലാസിക് — മലയാളത്തിൽ',
  'Daily': 'ദിനപത്രം',
  'YouTube': 'യൂട്യൂബ്',
  'Article': 'ലേഖനം',
  'Public data': 'പൊതുവിവരം',
  'Class notes': 'ക്ലാസ് കുറിപ്പുകൾ',
  'Study aid': 'പഠന സഹായി',
  'Training material': 'പരിശീലന രേഖ',
  'Timeline event': 'കാലരേഖയിലെ സംഭവം',
  'Biography': 'ജീവചരിത്രം',
  'Archive photo': 'ആർക്കൈവ് ഫോട്ടോ',
  'Archive document': 'ആർക്കൈവ് രേഖ',
  'Returned': 'തിരിച്ചയച്ചത്',
  'Written here': 'ഇവിടെ എഴുതിയത്',
  'Malayalam': 'മലയാളം',
  'English': 'ഇംഗ്ലീഷ്',
  'The library is being set up': 'ലൈബ്രറി തയ്യാറായിക്കൊണ്ടിരിക്കുന്നു',
  'Add the first books, class notes or history. Another secretary or a study admin approves each item before members see it.': 'ആദ്യ പുസ്തകങ്ങളോ ക്ലാസ് കുറിപ്പുകളോ ചരിത്രമോ ചേർക്കുക. അംഗങ്ങൾ കാണുന്നതിന് മുമ്പ് മറ്റൊരു സെക്രട്ടറിയോ പഠന അഡ്മിനോ ഓരോന്നും അംഗീകരിക്കും.',
  'Books, class notes and party history will appear here once they are added and approved.': 'പുസ്തകങ്ങളും ക്ലാസ് കുറിപ്പുകളും പാർട്ടി ചരിത്രവും ചേർത്ത് അംഗീകരിച്ചാൽ ഇവിടെ കാണാം.',
  'Books, class notes, research, history': 'പുസ്തകം, ക്ലാസ് കുറിപ്പ്, ഗവേഷണം, ചരിത്രം',
  'Waiting for your review': 'നിങ്ങളുടെ പരിശോധനയ്ക്ക്',
  'What I added': 'ഞാൻ ചേർത്തവ',
  'Approved and returned items': 'അംഗീകരിച്ചതും തിരിച്ചയച്ചതും',
  'Study admins': 'പഠന അഡ്മിൻമാർ',
  'Who adds and approves material': 'സാമഗ്രി ചേർക്കുന്നവരും അംഗീകരിക്കുന്നവരും',
  'Nothing here yet': 'ഇതുവരെ ഒന്നുമില്ല',
  'Nothing matches': 'പൊരുത്തപ്പെടുന്നവ ഇല്ല',
  'Try another filter.': 'മറ്റൊരു തരം തിരഞ്ഞെടുക്കുക.',
  'This is no longer in the library': 'ഇത് ഇപ്പോൾ ലൈബ്രറിയിൽ ഇല്ല',
  'Topics': 'വിഷയങ്ങൾ',
  'Source': 'ഉറവിടം',
  'Source checked': 'ഉറവിടം പരിശോധിച്ചത്',
  'Added by': 'ചേർത്തത്',
  "Make it today's reading": 'ഇന്നത്തെ വായനയാക്കുക',
  "It is today's reading now.": 'ഇപ്പോൾ ഇതാണ് ഇന്നത്തെ വായന.',
  'Hidden from members': 'അംഗങ്ങളിൽ നിന്ന് മറച്ചു',
  'A study admin has hidden it.': 'ഒരു പഠന അഡ്മിൻ ഇത് മറച്ചിരിക്കുന്നു.',
  'Members see it once another secretary or a study admin approves it.': 'മറ്റൊരു സെക്രട്ടറിയോ പഠന അഡ്മിനോ അംഗീകരിച്ചാൽ അംഗങ്ങൾക്ക് കാണാം.',
  'Returned with a note': 'കുറിപ്പോടെ തിരിച്ചയച്ചു',
  'Fix and send again': 'തിരുത്തി വീണ്ടും അയയ്ക്കുക',
  'It goes back for approval': 'ഇത് വീണ്ടും അംഗീകാരത്തിന് പോകും',
  'Read it before deciding': 'തീരുമാനിക്കും മുമ്പ് വായിക്കുക',
  'Watch it before deciding': 'തീരുമാനിക്കും മുമ്പ് കാണുക',
  'Open it before deciding': 'തീരുമാനിക്കും മുമ്പ് തുറക്കുക',
  'Return': 'തിരിച്ചയയ്ക്കുക',
  'Approved. Members can see it now.': 'അംഗീകരിച്ചു. അംഗങ്ങൾക്ക് ഇപ്പോൾ കാണാം.',
  'Return with a note': 'കുറിപ്പോടെ തിരിച്ചയയ്ക്കുക',
  'What needs fixing': 'എന്താണ് തിരുത്തേണ്ടത്',
  'Write what needs fixing.': 'എന്താണ് തിരുത്തേണ്ടതെന്ന് എഴുതുക.',
  'Returned with your note.': 'നിങ്ങളുടെ കുറിപ്പോടെ തിരിച്ചയച്ചു.',
  'Add the source': 'ഉറവിടം ചേർക്കുക',
  'Wrong section': 'വിഭാഗം തെറ്റാണ്',
  'Check the title': 'തലക്കെട്ട് പരിശോധിക്കുക',
  'File does not open': 'ഫയൽ തുറക്കുന്നില്ല',
  'Life': 'ജീവിതരേഖ',
  'Born': 'ജനനം',
  'Died': 'അന്തരിച്ചു',
  'Review': 'പരിശോധന',
  'Nothing waiting': 'ഒന്നും കാത്തിരിക്കുന്നില്ല',
  'You have not approved anything yet': 'നിങ്ങൾ ഇതുവരെ ഒന്നും അംഗീകരിച്ചിട്ടില്ല',
  'You have not returned anything': 'നിങ്ങൾ ഒന്നും തിരിച്ചയച്ചിട്ടില്ല',
  'You have not added anything yet': 'നിങ്ങൾ ഇതുവരെ ഒന്നും ചേർത്തിട്ടില്ല',
  'New material from the committees below you will appear here.': 'താഴെയുള്ള കമ്മിറ്റികൾ ചേർക്കുന്ന പുതിയ സാമഗ്രികൾ ഇവിടെ കാണാം.',
  'For': 'ആർക്കുവേണ്ടി',
  'Written by (optional)': 'എഴുതിയത് (നിർബന്ധമില്ല)',
  'Source (needed)': 'ഉറവിടം (നിർബന്ധം)',
  'Source (optional)': 'ഉറവിടം (നിർബന്ധമില്ല)',
  'e.g. Area study class, December 2026': 'ഉദാ: ഏരിയ പഠന ക്ലാസ്',
  'Year (needed)': 'വർഷം (നിർബന്ധം)',
  'e.g. 1957': 'ഉദാ: 1957',
  'Add a topic': 'വിഷയം ചേർക്കുക',
  'e.g. Organisation, Land reform': 'ഉദാ: സംഘടന, ചരിത്രം',
  'The material': 'സാമഗ്രി',
  'Write here': 'ഇവിടെ എഴുതുക',
  'Choose the PDF': 'PDF തിരഞ്ഞെടുക്കുക',
  'Up to 40 MB': '40 MB വരെ',
  'Text inside the PDF becomes searchable. Scanned books will be readable once OCR is switched on.': 'PDF-നുള്ളിലെ വാക്കുകൾ തിരയാനാകും. സ്കാൻ ചെയ്ത പുസ്തകങ്ങൾ OCR സംവിധാനം വന്നശേഷം വായിച്ചെടുക്കും.',
  'Choose a photo': 'ഫോട്ടോ തിരഞ്ഞെടുക്കുക',
  'Change the photo': 'ഫോട്ടോ മാറ്റുക',
  'A photo is attached. Choose another to replace it.': 'ഒരു ഫോട്ടോ ചേർത്തിട്ടുണ്ട്. മാറ്റാൻ മറ്റൊന്ന് തിരഞ്ഞെടുക്കുക.',
  'Photo (optional)': 'ഫോട്ടോ (നിർബന്ധമില്ല)',
  'The reading': 'വായനാ ഭാഗം',
  'A short lesson members can read in 5–10 minutes': '5–10 മിനിറ്റിൽ വായിക്കാവുന്ന ചെറിയ പാഠം',
  'Video link (YouTube)': 'വീഡിയോ ലിങ്ക് (യൂട്യൂബ്)',
  'Reading time in minutes (optional)': 'വായിക്കാൻ എത്ര മിനിറ്റ്',
  'Another secretary or a study admin checks the source and approves it before members see it.': 'അംഗങ്ങൾ കാണും മുമ്പ് മറ്റൊരു സെക്രട്ടറിയോ പഠന അഡ്മിനോ ഉറവിടം പരിശോധിച്ച് അംഗീകരിക്കും.',
  'Another secretary or a study admin approves it before members see it.': 'അംഗങ്ങൾ കാണും മുമ്പ് മറ്റൊരു സെക്രട്ടറിയോ പഠന അഡ്മിനോ അംഗീകരിക്കും.',
  'Exact date (optional)': 'കൃത്യമായ തീയതി (നിർബന്ധമില്ല)',
  'Place': 'സ്ഥലം',
  'e.g. Pinarayi, Kannur': 'ഉദാ: പിണറായി, കണ്ണൂർ',
  'What happened': 'എന്താണ് സംഭവിച്ചത്',
  'Born (year)': 'ജനനം (വർഷം)',
  'Died (year)': 'മരണം (വർഷം)',
  'e.g. Elamkulam, Malappuram': 'ഉദാ: ഏലംകുളം, മലപ്പുറം',
  'Positions, one per line': 'പദവികൾ, ഓരോ വരിയിൽ ഒന്ന്',
  'Life, one year per line': 'ജീവിതരേഖ, ഓരോ വരിയിൽ ഒരു വർഷം',
  'Life story': 'ജീവിതകഥ',
  'Send for review': 'പരിശോധനയ്ക്ക് അയയ്ക്കുക',
  'Sent for review. You will be told when it is approved.': 'പരിശോധനയ്ക്ക് അയച്ചു. അംഗീകരിച്ചാൽ അറിയിക്കും.',
  'Some details need fixing.': 'ചില വിവരങ്ങൾ തിരുത്തണം.',
  'History needs a source (book, archive, newspaper, person).': 'ചരിത്രത്തിന് ഉറവിടം വേണം (പുസ്തകം, ആർക്കൈവ്, പത്രം, വ്യക്തി).',
  'Write a year like 1957.': '1957 പോലെ വർഷം എഴുതുക.',
  'An event needs its year.': 'സംഭവത്തിന് വർഷം വേണം.',
  'Choose the photo.': 'ഫോട്ടോ തിരഞ്ഞെടുക്കുക.',
  'Write the reading here.': 'വായനാ ഭാഗം ഇവിടെ എഴുതുക.',
  'Paste the full web address.': 'പൂർണ വെബ് വിലാസം ഒട്ടിക്കുക.',
  'That file is larger than 40 MB.': 'ഈ ഫയൽ 40 MB-യിൽ കൂടുതലാണ്.',
  'You cannot add to the library.': 'നിങ്ങൾക്ക് ലൈബ്രറിയിൽ ചേർക്കാനാവില്ല.',
  'Study admins add books, class notes, research and history for a committee and everything below it, and approve what others add there. Nobody approves their own additions.': 'പഠന അഡ്മിൻമാർ ഒരു കമ്മിറ്റിക്കും അതിന് താഴെയുള്ളവയ്ക്കും വേണ്ടി പുസ്തകങ്ങളും ക്ലാസ് കുറിപ്പുകളും ഗവേഷണവും ചരിത്രവും ചേർക്കുകയും മറ്റുള്ളവർ ചേർക്കുന്നവ അംഗീകരിക്കുകയും ചെയ്യുന്നു. സ്വന്തം ചേർക്കലുകൾ ആരും സ്വയം അംഗീകരിക്കില്ല.',
  'No study admins yet': 'ഇതുവരെ പഠന അഡ്മിൻമാർ ഇല്ല',
  'Appoint': 'നിയമിക്കുക',
  'Appoint a study admin': 'പഠന അഡ്മിനെ നിയമിക്കുക',
  'Search members': 'അംഗങ്ങളെ തിരയുക',
  'No member found.': 'അംഗത്തെ കണ്ടെത്തിയില്ല.',
  'Remove this study admin?': 'ഈ പഠന അഡ്മിനെ നീക്കണോ?',
  'Study admin appointed. They have been told.': 'പഠന അഡ്മിനെ നിയമിച്ചു. അവരെ അറിയിച്ചു.',
  'Type in Malayalam, English or Manglish — "bhooparishkaranam" finds ഭൂപരിഷ്കരണം.': 'മലയാളത്തിലോ ഇംഗ്ലീഷിലോ മംഗ്ലീഷിലോ ടൈപ്പ് ചെയ്യാം — "bhooparishkaranam" എന്ന് ടൈപ്പ് ചെയ്താലും ഭൂപരിഷ്കരണം കണ്ടെത്തും.',
  'Nothing found': 'ഒന്നും കണ്ടെത്തിയില്ല',
  'Try a shorter word, or the same word in Malayalam or English.': 'ചെറിയ വാക്കോ മലയാളത്തിലോ ഇംഗ്ലീഷിലോ ഉള്ള അതേ വാക്കോ ശ്രമിക്കുക.',
  'Search the whole library': 'ലൈബ്രറി മുഴുവൻ തിരയുക',
  'Books, news, research, class notes and history, and the words inside PDFs.': 'പുസ്തകം, വാർത്ത, ഗവേഷണം, ക്ലാസ് കുറിപ്പ്, ചരിത്രം — PDF-നുള്ളിലെ വാക്കുകളും.',
  'In the title or details': 'തലക്കെട്ടിലോ വിവരങ്ങളിലോ',
  'Given by': 'നൽകിയയാൾ',
  'Marked done. Whoever gave it will be told.': 'പൂർത്തിയായി എന്ന് രേഖപ്പെടുത്തി. ചുമതല നൽകിയയാളെ അറിയിക്കും.',
  'Add a progress note': 'പുരോഗതി കുറിക്കുക',
  'Update progress': 'പുരോഗതി പുതുക്കുക',
  'Standing responsibilities': 'സ്ഥിരം ചുമതലകൾ',
  'Who holds what': 'ആർക്ക് ഏത് ചുമതല',
  'No standing responsibilities yet. Give someone the branch media, voter list or fund work.': 'ഇതുവരെ സ്ഥിരം ചുമതലകളില്ല. ബ്രാഞ്ച് മീഡിയ, വോട്ടർ പട്ടിക, ഫണ്ട് തുടങ്ങിയ ചുമതലകൾ ആർക്കെങ്കിലും നൽകുക.',
  'Who takes it on?': 'ആര് ഏറ്റെടുക്കും?',
  'Due date changed.': 'അവസാന തീയതി മാറ്റി.',
  'Delete this task?': 'ഈ ചുമതല ഒഴിവാക്കണോ?',
  'Task deleted.': 'ചുമതല ഒഴിവാക്കി.',
  'Change due date': 'അവസാന തീയതി മാറ്റുക',
  'Delete task': 'ചുമതല ഒഴിവാക്കുക',
  'Update this task': 'ഈ ചുമതല പുതുക്കുക',
  'Set how each task is going. Whoever gave it sees your progress.': 'ഓരോ ചുമതലയും എവിടെ വരെയായി എന്ന് രേഖപ്പെടുത്തുക. ചുമതല നൽകിയയാൾക്ക് പുരോഗതി കാണാം.',
  'Tap a task to see it, update it or add a note.': 'കാണാനും പുതുക്കാനും കുറിപ്പ് ചേർക്കാനും ചുമതലയിൽ അമർത്തുക.',
  'Write': 'എഴുതുക',
  'Deadline': 'സമയപരിധി',
  'Priority': 'മുൻഗണന',
  'Urgent circulars are shown first, in red, and the notification says so': 'അടിയന്തര സർക്കുലറുകൾ ആദ്യം ചുവപ്പിൽ കാണിക്കും; അറിയിപ്പിലും അത് പറയും',
  'Which levels': 'ഏതൊക്കെ തലങ്ങൾ',
  'Secretaries of these committees receive it.': 'ഈ കമ്മിറ്റികളുടെ സെക്രട്ടറിമാർക്ക് ലഭിക്കും.',
  'It goes one way to the committee secretaries you choose: nobody replies, and nothing records who has opened it.': 'നിങ്ങൾ തിരഞ്ഞെടുക്കുന്ന കമ്മിറ്റി സെക്രട്ടറിമാർക്ക് ഇത് ഒരു വഴിക്ക് മാത്രം പോകുന്നു: ആരും മറുപടി നൽകേണ്ട, ആര് തുറന്നു എന്നും രേഖപ്പെടുത്തില്ല.',
  'Share with your committee': 'നിങ്ങളുടെ കമ്മിറ്റിയുമായി ഷെയർ ചെയ്യുക',
  'Open file': 'ഫയൽ തുറക്കുക',
  'Files': 'ഫയലുകൾ',
  'Attachments': 'അനുബന്ധങ്ങൾ',
  'Show month': 'മാസം തിരഞ്ഞെടുക്കുക',
  'Complaints are for branch members': 'പരാതികൾ ബ്രാഞ്ച് അംഗങ്ങൾക്കുള്ളതാണ്',
  'Members of a branch send complaints straight to the district secretary. As a member of a committee above the branch, raise the matter in your committee meeting or with the secretary of the committee above.': 'ബ്രാഞ്ച് അംഗങ്ങൾ പരാതികൾ നേരിട്ട് ജില്ലാ സെക്രട്ടറിക്ക് അയയ്ക്കുന്നു. ബ്രാഞ്ചിന് മുകളിലുള്ള ഒരു കമ്മിറ്റിയിലെ അംഗമെന്ന നിലയിൽ, വിഷയം നിങ്ങളുടെ കമ്മിറ്റി യോഗത്തിലോ മേൽകമ്മിറ്റി സെക്രട്ടറിയോടോ ഉന്നയിക്കുക.',
  'Complaints to the district secretary are sent by branch members. Raise this in your committee.': 'ജില്ലാ സെക്രട്ടറിക്ക് പരാതി അയയ്ക്കുന്നത് ബ്രാഞ്ച് അംഗങ്ങളാണ്. ഇത് നിങ്ങളുടെ കമ്മിറ്റിയിൽ ഉന്നയിക്കുക.',
  'Ask a question': 'ചോദ്യം ചോദിക്കുക',
  'Closes': 'അവസാനിക്കുന്നത്',
  'Voting closes': 'വോട്ട് അവസാനിക്കുന്നത്',
  'How members will see it': 'അംഗങ്ങൾ കാണുന്നത് ഇങ്ങനെ',
  'Your question': 'നിങ്ങളുടെ ചോദ്യം',
  'Yes / No': 'അതെ / അല്ല',
  'Yes / No / Not sure': 'അതെ / അല്ല / ഉറപ്പില്ല',
  'Agree / Disagree': 'യോജിക്കുന്നു / വിയോജിക്കുന്നു',
  'Not sure': 'ഉറപ്പില്ല',
  'Agree': 'യോജിക്കുന്നു',
  'Disagree': 'വിയോജിക്കുന്നു',
  'e.g. Shall we hold the protest march on Friday?': 'ഉദാ. പ്രതിഷേധ മാർച്ച് വെള്ളിയാഴ്ച നടത്തണോ?',
  'Two answers are the same.': 'രണ്ട് ഉത്തരങ്ങൾ ഒന്നുതന്നെയാണ്.',
  'Pick a time at least half an hour from now.': 'ഇപ്പോൾ മുതൽ അരമണിക്കൂറിന് ശേഷമുള്ള സമയം തിരഞ്ഞെടുക്കുക.',
  'Committee members have been told and can vote now.': 'കമ്മിറ്റി അംഗങ്ങളെ അറിയിച്ചു, അവർക്ക് ഇപ്പോൾ വോട്ട് ചെയ്യാം.',
  'Waiting for your vote': 'നിങ്ങളുടെ വോട്ടിനായി കാത്തിരിക്കുന്നവ',
  'Remind': 'ഓർമ്മിപ്പിക്കുക',
  'No one voted': 'ആരും വോട്ട് ചെയ്തില്ല',
  '1 member was reminded.': '1 അംഗത്തെ ഓർമ്മിപ്പിച്ചു.',
  'Reminder sent': 'ഓർമ്മപ്പെടുത്തൽ അയച്ചു',
  'Tap an answer to cast your vote': 'വോട്ട് ചെയ്യാൻ ഒരു ഉത്തരത്തിൽ അമർത്തുക',
  'Tap an answer to vote': 'വോട്ട് ചെയ്യാൻ ഒരു ഉത്തരത്തിൽ അമർത്തുക',
  'Your vote': 'നിങ്ങളുടെ വോട്ട്',
  'Tap another answer to change it': 'മാറ്റാൻ മറ്റൊരു ഉത്തരത്തിൽ അമർത്തുക',
  'Poll': 'അഭിപ്രായ വോട്ട്',
  'Votes are secret unless marked open': 'തുറന്ന വോട്ടല്ലെങ്കിൽ വോട്ട് രഹസ്യം',
  'From your committees': 'നിങ്ങളുടെ കമ്മിറ്റികളിൽ നിന്ന്',
  'Polls': 'അഭിപ്രായ വോട്ട്',
  'All members': 'എല്ലാ അംഗങ്ങളും',
  'Open vote': 'തുറന്ന വോട്ട്',
  'Secret vote': 'രഹസ്യ വോട്ട്',
  'See who voted': 'ആര് വോട്ട് ചെയ്തു എന്ന് കാണുക',
  'Hide who voted': 'വോട്ട് ചെയ്തവരെ മറയ്ക്കുക',
  'Who votes?': 'ആരാണ് വോട്ട് ചെയ്യുന്നത്?',
  'Committee members only': 'കമ്മിറ്റി അംഗങ്ങൾ മാത്രം',
  'All members below': 'താഴെയുള്ള എല്ലാ അംഗങ്ങളും',
  'Committee members see who voted for what, like a show of hands.': 'കൈ ഉയർത്തിയുള്ള വോട്ടുപോലെ, ആര് ഏതിന് വോട്ട് ചെയ്തു എന്ന് കമ്മിറ്റി അംഗങ്ങൾക്ക് കാണാം.',
  'Open vote: names are shown with the result.': 'തുറന്ന വോട്ട്: ഫലത്തിനൊപ്പം പേരുകളും കാണിക്കും.',
  'Committee members can vote now.': 'കമ്മിറ്റി അംഗങ്ങൾക്ക് ഇപ്പോൾ വോട്ട് ചെയ്യാം.',
  'Ask the committee': 'കമ്മിറ്റിയോട് ചോദിക്കുക',
  'A quick vote among committee members, or among all members below.': 'കമ്മിറ്റി അംഗങ്ങൾക്കിടയിലോ താഴെയുള്ള എല്ലാ അംഗങ്ങൾക്കിടയിലോ ഒരു അഭിപ്രായ വോട്ട്.',
  'No polls in this committee yet.': 'ഈ കമ്മിറ്റിയിൽ ഇതുവരെ അഭിപ്രായ വോട്ടുകളില്ല.',
  'Questions from your committees. Votes are secret unless the poll is an open vote.': 'നിങ്ങളുടെ കമ്മിറ്റികളിൽ നിന്നുള്ള ചോദ്യങ്ങൾ. തുറന്ന വോട്ടല്ലെങ്കിൽ വോട്ട് രഹസ്യമാണ്.',
  'Going well': 'നന്നായി പോകുന്നു',
  'Serious': 'ഗുരുതരം',
  'Organisation': 'സംഘടന',
  'Members & levy': 'അംഗങ്ങളും ലെവിയും',
  'Elections & voters': 'തിരഞ്ഞെടുപ്പും വോട്ടർമാരും',
  'Mass organisations': 'ബഹുജന സംഘടനകൾ',
  'Discipline': 'അച്ചടക്കം',
  'Help needed from above': 'മേൽകമ്മിറ്റിയിൽ നിന്ന് വേണ്ട സഹായം',
  'Work done': 'ചെയ്ത പ്രവർത്തനങ്ങൾ',
  'Issues in the area': 'പ്രദേശത്തെ പ്രശ്നങ്ങൾ',
  'Political situation': 'രാഷ്ട്രീയ സാഹചര്യം',
  'No report for this meeting.': 'ഈ യോഗത്തിന് റിപ്പോർട്ടില്ല.',
  'Open the meeting': 'യോഗം തുറക്കുക',
  'Report saved. The committees above can see it.': 'റിപ്പോർട്ട് സേവ് ചെയ്തു. മേൽകമ്മിറ്റികൾക്ക് കാണാം.',
  'The secretary hasn\'t written the report for this meeting yet.': 'ഈ യോഗത്തിന്റെ റിപ്പോർട്ട് സെക്രട്ടറി ഇതുവരെ എഴുതിയിട്ടില്ല.',
  'Secretary\'s report': 'സെക്രട്ടറിയുടെ റിപ്പോർട്ട്',
  'Write your report': 'നിങ്ങളുടെ റിപ്പോർട്ട് എഴുതുക',
  'Write report': 'റിപ്പോർട്ട് എഴുതുക',
  'Edit report': 'റിപ്പോർട്ട് തിരുത്തുക',
  'Save report': 'റിപ്പോർട്ട് സേവ് ചെയ്യുക',
  'Save changes': 'മാറ്റങ്ങൾ സേവ് ചെയ്യുക',
  'How are things going?': 'കാര്യങ്ങൾ എങ്ങനെ പോകുന്നു?',
  'Pick all that apply. The committees above see these added up.': 'ബാധകമായവയെല്ലാം തിരഞ്ഞെടുക്കുക. മേൽകമ്മിറ്റികൾ ഇവയുടെ ആകെ എണ്ണം കാണും.',
  'Political situation (optional)': 'രാഷ്ട്രീയ സാഹചര്യം (വേണമെങ്കിൽ)',
  'House visits, campaigns, fund collection, voter list work…': 'ഭവന സന്ദർശനം, ക്യാമ്പയിൻ, ഫണ്ട് പിരിവ്, വോട്ടർ പട്ടിക പ്രവർത്തനം…',
  'Problems people face, or problems inside the committee': 'ജനങ്ങൾ നേരിടുന്ന പ്രശ്നങ്ങൾ, അല്ലെങ്കിൽ കമ്മിറ്റിക്കുള്ളിലെ പ്രശ്നങ്ങൾ',
  'Leave empty if nothing is needed': 'ഒന്നും വേണ്ടെങ്കിൽ ഒഴിച്ചിടുക',
  'How people are responding, opposition activity': 'ജനങ്ങളുടെ പ്രതികരണം, എതിരാളികളുടെ പ്രവർത്തനം',
  'Choose how things are going.': 'കാര്യങ്ങൾ എങ്ങനെ പോകുന്നു എന്ന് തിരഞ്ഞെടുക്കുക.',
  'Write at least the work done or the issues.': 'ചെയ്ത പ്രവർത്തനങ്ങളോ പ്രശ്നങ്ങളോ എങ്കിലും എഴുതുക.',
  'All meetings': 'എല്ലാ യോഗങ്ങളും',
  'No report from this committee in this period.': 'ഈ കാലയളവിൽ ഈ കമ്മിറ്റിയുടെ റിപ്പോർട്ടില്ല.',
  'There are no committees below this one.': 'ഇതിന് താഴെ കമ്മിറ്റികളില്ല.',
  'What the reports are about': 'റിപ്പോർട്ടുകളിലെ വിഷയങ്ങൾ',
  'Needs your attention': 'ശ്രദ്ധ വേണ്ടവ',
  'Committees below': 'താഴെയുള്ള കമ്മിറ്റികൾ',
  'Tap one to see the committees under it.': 'അതിന് താഴെയുള്ള കമ്മിറ്റികൾ കാണാൻ ഒന്നിൽ അമർത്തുക.',
  'Tap one to read its report.': 'റിപ്പോർട്ട് വായിക്കാൻ ഒന്നിൽ അമർത്തുക.',
  'Latest reports': 'പുതിയ റിപ്പോർട്ടുകൾ',
  'OVERALL': 'ആകെ',
  'Meetings held': 'നടന്ന യോഗങ്ങൾ',
  'Asking for help': 'സഹായം ചോദിക്കുന്നവ',
  'No report from the committee itself': 'ഈ കമ്മിറ്റിയുടെ സ്വന്തം റിപ്പോർട്ടില്ല',
  'needs help': 'സഹായം വേണം',
  'Help needed': 'സഹായം വേണം',
  'To write': 'എഴുതാനുണ്ട്',
  'Only the committee\'s secretary writes its report.': 'കമ്മിറ്റിയുടെ സെക്രട്ടറി മാത്രമാണ് റിപ്പോർട്ട് എഴുതുന്നത്.',
  'Write the report once the meeting has started.': 'യോഗം തുടങ്ങിയ ശേഷം റിപ്പോർട്ട് എഴുതുക.',
  'You can see reports only for your own committees.': 'നിങ്ങളുടെ കമ്മിറ്റികളുടെ റിപ്പോർട്ടുകൾ മാത്രമേ കാണാനാകൂ.',
  'How every committee below is doing': 'താഴെയുള്ള ഓരോ കമ്മിറ്റിയുടെയും സ്ഥിതി',
  'A short overview of how things are going, the work done and the issues.': 'കാര്യങ്ങളുടെ സ്ഥിതി, ചെയ്ത പ്രവർത്തനങ്ങൾ, പ്രശ്നങ്ങൾ എന്നിവയുടെ ചുരുക്കം.',
  'Loading': 'ലോഡ് ചെയ്യുന്നു',
  'Could not refresh. Check your connection.': 'പുതുക്കാനായില്ല. കണക്ഷൻ പരിശോധിക്കുക.',
  'Needs minutes': 'മിനിറ്റ്സ് വേണം',
  'List': 'പട്ടിക',
  'Calendar': 'കലണ്ടർ',
  'Waiting for minutes': 'മിനിറ്റ്സ് കാത്തിരിക്കുന്നു',
  'My tasks this week': 'ഈ ആഴ്ചത്തെ എന്റെ ചുമതലകൾ',
  'Every meeting has its minutes.': 'എല്ലാ യോഗങ്ങൾക്കും മിനിറ്റ്സ് ഉണ്ട്.',
  'Nothing on this day.': 'ഈ ദിവസം ഒന്നുമില്ല.',
  'Schedule on this day': 'ഈ ദിവസം യോഗം നിശ്ചയിക്കുക',
  'Meeting or GB': 'യോഗം / ജനറൽ ബോഡി',
  'Meeting': 'യോഗം',
  'My task': 'എന്റെ ചുമതല',
  'You are coming': 'നിങ്ങൾ വരുന്നു',
  'Previous month': 'മുൻ മാസം',
  'Next month': 'അടുത്ത മാസം',
  'January': 'ജനുവരി',
  'February': 'ഫെബ്രുവരി',
  'March': 'മാർച്ച്',
  'April': 'ഏപ്രിൽ',
  'June': 'ജൂൺ',
  'July': 'ജൂലൈ',
  'August': 'ഓഗസ്റ്റ്',
  'September': 'സെപ്റ്റംബർ',
  'October': 'ഒക്ടോബർ',
  'November': 'നവംബർ',
  'December': 'ഡിസംബർ',
  'Edit profile': 'പ്രൊഫൈൽ മാറ്റുക',
  'About me': 'എന്നെക്കുറിച്ച്',
  'Phone': 'ഫോൺ',
  'Blood group': 'രക്തഗ്രൂപ്പ്',
  'Education': 'വിദ്യാഭ്യാസം',
  'Change photo': 'ഫോട്ടോ മാറ്റുക',
  'Phone (your login)': 'ഫോൺ (നിങ്ങളുടെ ലോഗിൻ)',
  'To change your name or phone number, ask your branch secretary.': 'പേരോ ഫോൺ നമ്പറോ മാറ്റാൻ ബ്രാഞ്ച് സെക്രട്ടറിയോട് ആവശ്യപ്പെടുക.',
  'Choose': 'തിരഞ്ഞെടുക്കുക',
  'e.g. B.Com, ITI, SSLC': 'ഉദാ. ബി.കോം, ഐ.ടി.ഐ, എസ്.എസ്.എൽ.സി',
  'House name, place, PIN': 'വീട്ടുപേര്, സ്ഥലം, പിൻ',
  'Only you and your secretaries see your email, address, blood group and education.': 'നിങ്ങളുടെ ഇമെയിൽ, വിലാസം, രക്തഗ്രൂപ്പ്, വിദ്യാഭ്യാസം എന്നിവ നിങ്ങൾക്കും നിങ്ങളുടെ സെക്രട്ടറിമാർക്കും മാത്രമേ കാണാനാവൂ.',
  'Profile saved.': 'പ്രൊഫൈൽ സേവ് ചെയ്തു.',
  'Check the email address.': 'ഇമെയിൽ വിലാസം പരിശോധിക്കുക.',
  'Choose a blood group from the list.': 'പട്ടികയിൽ നിന്ന് രക്തഗ്രൂപ്പ് തിരഞ്ഞെടുക്കുക.',
  'Check the date of birth.': 'ജനനത്തീയതി പരിശോധിക്കുക.',
  'Profile photo': 'പ്രൊഫൈൽ ഫോട്ടോ',
  'Add a profile photo': 'പ്രൊഫൈൽ ഫോട്ടോ ചേർക്കുക',
  'Seen by party members who can see this profile.': 'ഈ പ്രൊഫൈൽ കാണാനാവുന്ന പാർട്ടി അംഗങ്ങൾക്ക് കാണാം.',
  'Take a photo': 'ഫോട്ടോ എടുക്കുക',
  'Choose from gallery': 'ഗാലറിയിൽ നിന്ന് തിരഞ്ഞെടുക്കുക',
  'View photo': 'ഫോട്ടോ കാണുക',
  'Saving your photo…': 'ഫോട്ടോ സേവ് ചെയ്യുന്നു…',
  'Photo saved.': 'ഫോട്ടോ സേവ് ചെയ്തു.',
  'Photo removed.': 'ഫോട്ടോ നീക്കി.',
  'Could not save the photo. Check your connection.': 'ഫോട്ടോ സേവ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിക്കുക.',
  'Could not remove the photo. Check your connection.': 'ഫോട്ടോ നീക്കാനായില്ല. കണക്ഷൻ പരിശോധിക്കുക.',
  'Could not open the camera or photos. Allow access in your phone settings.': 'ക്യാമറയോ ഫോട്ടോകളോ തുറക്കാനായില്ല. ഫോൺ സെറ്റിംഗ്സിൽ അനുമതി നൽകുക.',
  'Only the member and their secretaries change this photo.': 'അംഗത്തിനും അവരുടെ സെക്രട്ടറിമാർക്കും മാത്രമേ ഈ ഫോട്ടോ മാറ്റാനാവൂ.',
  'Cancel this meeting?': 'ഈ യോഗം റദ്ദാക്കണോ?',
  'Everyone called will get a notice that it is cancelled.': 'വിളിച്ച എല്ലാവർക്കും റദ്ദാക്കിയ അറിയിപ്പ് ലഭിക്കും.',
  'Keep it': 'നിലനിർത്തുക',
  'Cancel meeting': 'യോഗം റദ്ദാക്കുക',
  'Meeting cancelled. Everyone called has been told.': 'യോഗം റദ്ദാക്കി. വിളിച്ച എല്ലാവരെയും അറിയിച്ചു.',
  'Choose a time that has not passed.': 'കഴിയാത്ത ഒരു സമയം തിരഞ്ഞെടുക്കുക.',
  'Write where it will be held.': 'എവിടെയാണ് നടക്കുന്നതെന്ന് എഴുതുക.',
  'Meeting changed. Everyone called has been told.': 'യോഗം മാറ്റി. വിളിച്ച എല്ലാവരെയും അറിയിച്ചു.',
  'Change time or place': 'സമയമോ സ്ഥലമോ മാറ്റുക',
  'Change or cancel': 'മാറ്റുക അല്ലെങ്കിൽ റദ്ദാക്കുക',
  'Everyone called will get a notice with the new time and place.': 'വിളിച്ച എല്ലാവർക്കും പുതിയ സമയവും സ്ഥലവും അറിയിപ്പായി ലഭിക്കും.',
  'Save and tell everyone': 'സേവ് ചെയ്ത് എല്ലാവരെയും അറിയിക്കുക',
  'Only the committee secretary can change this meeting.': 'കമ്മിറ്റി സെക്രട്ടറിക്ക് മാത്രമേ ഈ യോഗം മാറ്റാനാവൂ.',
  'Only the committee secretary can cancel this meeting.': 'കമ്മിറ്റി സെക്രട്ടറിക്ക് മാത്രമേ ഈ യോഗം റദ്ദാക്കാനാവൂ.',
  'Could not cancel. Check your connection.': 'റദ്ദാക്കാനായില്ല. കണക്ഷൻ പരിശോധിക്കുക.',
  'Remove this from the journey?': 'ഇത് യാത്രയിൽ നിന്ന് നീക്കണോ?',
  'Add history from before the app': 'ആപ്പിന് മുമ്പുള്ള ചരിത്രം ചേർക്കുക',
  'Year by year': 'വർഷം തോറും',
  'Built from what happens in the app. Positions stay here after they end.': 'ആപ്പിൽ നടക്കുന്നതിൽ നിന്ന് സ്വയം രൂപപ്പെടുന്നു. സ്ഥാനങ്ങൾ അവസാനിച്ചാലും ഇവിടെ നിലനിൽക്കും.',
  'now': 'ഇപ്പോൾ',
  'Membership lapsed': 'അംഗത്വം ഒഴിവായി',
  'Passed away': 'അന്തരിച്ചു',
  'Removed from membership': 'അംഗത്വത്തിൽ നിന്ന് നീക്കി',
  'Membership restored': 'അംഗത്വം പുനഃസ്ഥാപിച്ചു',
  'Before the app': 'ആപ്പിന് മുമ്പ്',
  'Add from before the app': 'ആപ്പിന് മുമ്പുള്ളത് ചേർക്കുക',
  'Positions, responsibilities and events from earlier years.': 'മുൻ വർഷങ്ങളിലെ സ്ഥാനങ്ങൾ, ചുമതലകൾ, സംഭവങ്ങൾ.',
  'Position': 'സ്ഥാനം',
  'Event': 'സംഭവം',
  'What it was': 'എന്തായിരുന്നു',
  'e.g. Branch secretary, Kololamb': 'ഉദാ. ബ്രാഞ്ച് സെക്രട്ടറി, കോലൊളമ്പ്',
  'e.g. Branch media in-charge': 'ഉദാ. ബ്രാഞ്ച് മീഡിയ ചുമതല',
  'e.g. Delegate to the district conference': 'ഉദാ. ജില്ലാ സമ്മേളന പ്രതിനിധി',
  'From year': 'തുടങ്ങിയ വർഷം',
  'Year': 'വർഷം',
  'To year': 'അവസാനിച്ച വർഷം',
  'Blank if it continues': 'തുടരുന്നെങ്കിൽ ഒഴിച്ചിടുക',
  'Write what it was.': 'എന്തായിരുന്നു എന്ന് എഴുതുക.',
  'Give the year it started.': 'തുടങ്ങിയ വർഷം നൽകുക.',
  'The end year must be after the start year.': 'അവസാന വർഷം തുടക്ക വർഷത്തിന് ശേഷമായിരിക്കണം.',
  'Add to the journey': 'യാത്രയിൽ ചേർക്കുക',
  'Community make-up': 'സമുദായ ഘടന',
  'Totals only, recorded with each member’s consent. No names are shown.': 'എണ്ണം മാത്രം, ഓരോ അംഗത്തിന്റെയും സമ്മതത്തോടെ രേഖപ്പെടുത്തിയത്. പേരുകൾ കാണിക്കില്ല.',
  'Active members': 'സജീവ അംഗങ്ങൾ',
  'Community recorded': 'സമുദായം രേഖപ്പെടുത്തിയവർ',
  'Other communities': 'മറ്റ് സമുദായങ്ങൾ',
  'not recorded': 'രേഖപ്പെടുത്തിയിട്ടില്ല',
  'Only the member\'s secretaries add to the party journey.': 'അംഗത്തിന്റെ സെക്രട്ടറിമാർക്ക് മാത്രമേ പാർട്ടി യാത്രയിൽ ചേർക്കാനാവൂ.',
  'Only history added by hand can be removed.': 'കൈകൊണ്ട് ചേർത്ത ചരിത്രം മാത്രമേ നീക്കാനാവൂ.',
  'This member is the branch secretary. Record the new secretary for the branch first.': 'ഈ അംഗം ബ്രാഞ്ച് സെക്രട്ടറിയാണ്. ആദ്യം ബ്രാഞ്ചിന്റെ പുതിയ സെക്രട്ടറിയെ രേഖപ്പെടുത്തുക.',
  'This meeting has attendance or minutes, so it stays in the record.': 'ഈ യോഗത്തിന് ഹാജറോ മിനിറ്റ്സോ ഉള്ളതിനാൽ ഇത് രേഖയിൽ നിലനിൽക്കും.',
  'Only the secretaries of this committee and those above see these totals.': 'ഈ കമ്മിറ്റിയുടെയും മുകളിലുള്ളവരുടെയും സെക്രട്ടറിമാർക്ക് മാത്രമേ ഈ എണ്ണം കാണാനാവൂ.',
  'Together for a Progressive Kerala': 'പുരോഗമന കേരളത്തിനായി ഒരുമിച്ച്',
  'Meetings, members, reports': 'യോഗങ്ങൾ, അംഗങ്ങൾ, റിപ്പോർട്ടുകൾ',
  'News, posters and videos': 'വാർത്ത, പോസ്റ്ററുകൾ, വീഡിയോകൾ',
  'in this branch': 'ഈ ബ്രാഞ്ചിൽ',
  'on the committee': 'കമ്മിറ്റിയിൽ',
  'Your work': 'നിങ്ങളുടെ പ്രവർത്തനം',
  'Voters': 'വോട്ടർമാർ',
  'Study': 'പഠനം',
  'Media': 'മീഡിയ',
  'Meetings, tasks, circulars, members': 'യോഗങ്ങൾ, ചുമതലകൾ, സർക്കുലറുകൾ, അംഗങ്ങൾ',
  'Meetings, tasks, circulars, members, reports': 'യോഗങ്ങൾ, ചുമതലകൾ, സർക്കുലറുകൾ, അംഗങ്ങൾ, റിപ്പോർട്ടുകൾ',
  'Booths, houses and families': 'ബൂത്തുകൾ, വീടുകൾ, കുടുംബങ്ങൾ',
  'News, posters and videos to share': 'വാർത്ത, ഷെയർ ചെയ്യാൻ പോസ്റ്ററുകളും വീഡിയോകളും',
  'From the party': 'പാർട്ടിയിൽ നിന്ന്',
  'Next programme': 'അടുത്ത പരിപാടി',
  'task due this week': 'ചുമതല ഈ ആഴ്ച',
  'tasks due this week': 'ചുമതലകൾ ഈ ആഴ്ച',
  'more due this week': 'കൂടി ഈ ആഴ്ച',
  'Tap to update how it is going': 'പുരോഗതി അറിയിക്കാൻ അമർത്തുക',
  'Given to you': 'നിങ്ങൾക്ക് ലഭിച്ചവ',
  'circular to act on': 'സർക്കുലർ നടപ്പാക്കാൻ',
  'circulars to act on': 'സർക്കുലറുകൾ നടപ്പാക്കാൻ',
  'Nothing waiting for you today.': 'ഇന്ന് നിങ്ങൾക്കായി ഒന്നും കാത്തിരിക്കുന്നില്ല.',
  'News, programmes and posters to share': 'വാർത്ത, പരിപാടികൾ, ഷെയർ ചെയ്യാൻ പോസ്റ്ററുകൾ',
  'Read, and post for your area': 'വായിക്കുക, നിങ്ങളുടെ പ്രദേശത്തിനായി പോസ്റ്റ് ചെയ്യുക',
  'Public events': 'പൊതു പരിപാടികൾ',
  'coming up': 'വരുന്നു',
  'Speeches and party channels': 'പ്രസംഗങ്ങളും പാർട്ടി ചാനലുകളും',
  'Gallery of programmes': 'പരിപാടികളുടെ ഗാലറി',
  'Posters & videos to share': 'ഷെയർ ചെയ്യാൻ പോസ്റ്ററുകളും വീഡിയോകളും',
  'Ready for WhatsApp, Facebook and Instagram': 'വാട്സ്ആപ്പ്, ഫേസ്ബുക്ക്, ഇൻസ്റ്റഗ്രാം എന്നിവയ്ക്ക് തയ്യാർ',
  'Your committee and everything below it': 'നിങ്ങളുടെ കമ്മിറ്റിയും താഴെയുള്ള എല്ലാം',
  'Meetings & work': 'യോഗങ്ങളും പ്രവർത്തനവും',
  'Calendar and minutes': 'കലണ്ടറും മിനിറ്റ്സും',
  'open': 'ബാക്കി',
  'Write and follow up': 'എഴുതുക, തുടർനടപടി',
  'to act on': 'നടപ്പാക്കാൻ',
  'To every secretary, or a chosen group': 'എല്ലാ സെക്രട്ടറിമാർക്കും, അല്ലെങ്കിൽ തിരഞ്ഞെടുത്ത കൂട്ടത്തിന്',
  'People': 'ആളുകൾ',
  'to contact': 'ബന്ധപ്പെടാൻ',
  'Committee and branch groups': 'കമ്മിറ്റി, ബ്രാഞ്ച് ഗ്രൂപ്പുകൾ',
  'unread': 'വായിക്കാത്തവ',
  'Members’ voice': 'അംഗങ്ങളുടെ ശബ്ദം',
  'open from members': 'അംഗങ്ങളിൽ നിന്ന് ബാക്കി',
  'waiting for your vote': 'നിങ്ങളുടെ വോട്ട് കാത്തിരിക്കുന്നു',
  'open to follow up': 'തുടർനടപടിക്ക് ബാക്കി',
  'Open committee': 'കമ്മിറ്റി തുറക്കുക',
  'Further down': 'കൂടുതൽ താഴേക്ക്',
  'On the rolls': 'പട്ടികയിൽ',
  'Branch meetings and general body': 'ബ്രാഞ്ച് യോഗങ്ങളും ജനറൽ ബോഡിയും',
  'Nothing given to you': 'നിങ്ങൾക്ക് ഒന്നും നൽകിയിട്ടില്ല',
  'Your branch group': 'നിങ്ങളുടെ ബ്രാഞ്ച് ഗ്രൂപ്പ്',
  'Next': 'അടുത്തത്',
  // Party Organisation, phase 1
  'decision': 'തീരുമാനം',
  'meeting without a report': 'യോഗത്തിന് റിപ്പോർട്ടില്ല',
  'End this responsibility?': 'ഈ ചുമതല അവസാനിപ്പിക്കണോ?',
  'End': 'അവസാനിപ്പിക്കുക',
  'Responsibility ended.': 'ചുമതല അവസാനിപ്പിച്ചു.',
  'Could not load the party record. Try again': 'പാർട്ടി രേഖ ലോഡ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കുക',
  'Caste / community': 'ജാതി / സമുദായം',
  'Job through the party': 'പാർട്ടി വഴി ലഭിച്ച തൊഴിൽ',
  'Yes': 'ഉണ്ട്',
  'No': 'ഇല്ല',
  'Recorded with the member’s consent. Only secretaries above see it.': 'അംഗത്തിന്റെ സമ്മതത്തോടെ രേഖപ്പെടുത്തിയത്. മുകളിലുള്ള സെക്രട്ടറിമാർക്ക് മാത്രം കാണാം.',
  'Party work': 'പാർട്ടി പ്രവർത്തനം',
  'Tasks given': 'ലഭിച്ച ചുമതലകൾ',
  'Meeting attendance': 'യോഗ ഹാജർ',
  'Responsibilities': 'ചുമതലകൾ',
  'Give': 'നൽകുക',
  'No standing responsibility.': 'സ്ഥിരം ചുമതലകളില്ല.',
  'since': 'മുതൽ',
  'Party journey': 'പാർട്ടി യാത്ര',
  'Branch media': 'ബ്രാഞ്ച് മീഡിയ',
  'Membership drive': 'അംഗത്വ പ്രചാരണം',
  'Voter list': 'വോട്ടർ പട്ടിക',
  'Youth and students': 'യുവജന, വിദ്യാർത്ഥി',
  'Women': 'വനിത',
  'Fund': 'ഫണ്ട്',
  'Give responsibility': 'ചുമതല നൽകുക',
  'Give a responsibility': 'ചുമതല നൽകുക',
  'Responsibility': 'ചുമതല',
  'Since': 'മുതൽ',
  'In': 'ഘടകം',
  'Write the responsibility': 'ചുമതല എഴുതുക',
  'Responsibility given.': 'ചുമതല നൽകി.',
  'e.g. Branch media': 'ഉദാ: ബ്രാഞ്ച് മീഡിയ',
  'Not given': 'നൽകിയിട്ടില്ല',
  'Secretaries only': 'സെക്രട്ടറിമാർക്ക് മാത്രം',
  'Only the secretaries above this member see these. Other members never do.': 'ഈ അംഗത്തിന് മുകളിലുള്ള സെക്രട്ടറിമാർക്ക് മാത്രം കാണാം. മറ്റ് അംഗങ്ങൾക്ക് ഒരിക്കലും കാണാനാവില്ല.',
  'Leave empty if not given': 'നൽകിയില്ലെങ്കിൽ ഒഴിച്ചിടുക',
  'Not recorded': 'രേഖപ്പെടുത്തിയില്ല',
  'Where': 'എവിടെ',
  'e.g. Co-operative bank, Edappal': 'ഉദാ: സഹകരണ ബാങ്ക്, എടപ്പാൾ',
  'The member agreed to record these details': 'ഈ വിവരങ്ങൾ രേഖപ്പെടുത്താൻ അംഗം സമ്മതിച്ചു',
  'Tick this, or leave caste and party job empty': 'ഇത് ടിക്ക് ചെയ്യുക, അല്ലെങ്കിൽ ജാതിയും പാർട്ടി തൊഴിലും ഒഴിച്ചിടുക',
  'Tasks done': 'തീർത്ത ചുമതലകൾ',
  'Attendance': 'ഹാജർ',
  'Built from what happens in the app: meetings, tasks, positions and responsibilities. History from before the app can be added later by the secretary.': 'ആപ്പിലെ പ്രവർത്തനങ്ങളിൽ നിന്ന് സ്വയം രൂപപ്പെടുന്നു: യോഗങ്ങൾ, ചുമതലകൾ, സ്ഥാനങ്ങൾ. ആപ്പിന് മുമ്പുള്ള ചരിത്രം സെക്രട്ടറിക്ക് പിന്നീട് ചേർക്കാം.',
  'Nothing recorded yet.': 'ഇതുവരെ ഒന്നും രേഖപ്പെടുത്തിയില്ല.',
  'Party membership': 'പാർട്ടി അംഗത്വം',
  'Responsibility given': 'ചുമതല ലഭിച്ചു',
  'Task done': 'ചുമതല പൂർത്തിയാക്കി',
  'Present in': 'ഹാജർ:',
  'meetings': 'യോഗങ്ങൾ',
  'Thank you. See you at the meeting.': 'നന്ദി. യോഗത്തിൽ കാണാം.',
  'Your secretary will see you as on leave.': 'സെക്രട്ടറിക്ക് നിങ്ങളെ \'അവധി\' ആയി കാണാം.',
  'Not sent': 'അയച്ചില്ല',
  'Will you come?': 'നിങ്ങൾ വരുമോ?',
  'Coming': 'വരും',
  'Can’t attend': 'വരാനാവില്ല',
  'Reminders come the evening before (6 pm) and that morning (7 am).': 'തലേന്ന് വൈകിട്ട് 6-നും അന്ന് രാവിലെ 7-നും ഓർമ്മപ്പെടുത്തൽ വരും.',
  'Can’t attend: why?': 'വരാനാവില്ല — കാരണം',
  'Work': 'ജോലി',
  'Travel': 'യാത്ര',
  'Family': 'കുടുംബം',
  'Choose a reason': 'കാരണം തിരഞ്ഞെടുക്കുക',
  'Only the secretary sees this': 'സെക്രട്ടറിക്ക് മാത്രം കാണാം',
  'You will be marked as on leave in the attendance list.': 'ഹാജർ പട്ടികയിൽ നിങ്ങളുടെ പേരിന് നേരെ \'അവധി\' എന്ന് സ്വയം വരും.',
  'Let them know': 'അറിയിക്കുക',
  'of': '/',
  'present': 'ഹാജർ',
  'You can mark attendance once the meeting starts.': 'യോഗം തുടങ്ങിയാൽ ഹാജർ രേഖപ്പെടുത്താം.',
  'Not marked yet. Everyone starts as present: tap only those who did not come.': 'ഇതുവരെ രേഖപ്പെടുത്തിയില്ല. എല്ലാവരും \'ഹാജർ\' ആയി തുടങ്ങുന്നു — വരാത്തവരുടെ പേരിൽ മാത്രം അമർത്തുക.',
  'Change attendance': 'ഹാജർ മാറ്റുക',
  'Mark attendance': 'ഹാജർ രേഖപ്പെടുത്തുക',
  'General body attendance': 'ജനറൽ ബോഡി ഹാജർ',
  'Each branch secretary marks their own branch.': 'ഓരോ ബ്രാഞ്ച് സെക്രട്ടറിയും സ്വന്തം ബ്രാഞ്ച് രേഖപ്പെടുത്തുന്നു.',
  'branches so far': 'ബ്രാഞ്ചുകൾ ഇതുവരെ',
  'Each branch secretary marks their own branch once the meeting starts.': 'യോഗം തുടങ്ങിയാൽ ഓരോ ബ്രാഞ്ച് സെക്രട്ടറിയും സ്വന്തം ബ്രാഞ്ചിലെ ഹാജർ രേഖപ്പെടുത്തും.',
  'Marked by': 'രേഖപ്പെടുത്തിയത്:',
  'the secretary': 'സെക്രട്ടറി',
  'Waiting': 'കാത്തിരിക്കുന്നു',
  'Mark': 'രേഖപ്പെടുത്തുക',
  'Attendance saved.': 'ഹാജർ സേവ് ചെയ്തു.',
  'called': 'ക്ഷണിച്ചവർ',
  'Save attendance': 'ഹാജർ സേവ് ചെയ്യുക',
  'Present': 'ഹാജർ',
  'Leave': 'അവധി',
  'Absent': 'ഹാജരില്ല',
  'Everyone starts as present. Tap only those who did not come: once for absent, twice for leave.': 'എല്ലാവരും \'ഹാജർ\' ആയാണ് തുടങ്ങുന്നത്. വരാത്തവരുടെ പേരിൽ മാത്രം അമർത്തുക: ഒരിക്കൽ \'ഹാജരില്ല\', രണ്ടുതവണ \'അവധി\'.',
  'Nobody is called to this meeting.': 'ഈ യോഗത്തിന് ആരെയും ക്ഷണിച്ചിട്ടില്ല.',
  'Said they will come': 'വരുമെന്ന് അറിയിച്ചു',
  'Said they can’t attend': 'വരാനാവില്ലെന്ന് അറിയിച്ചു',
  'Task updated.': 'ചുമതല പുതുക്കി.',
  'Given to': 'നൽകിയത്',
  'Together with': 'ഒപ്പം',
  'Due': 'അവസാന തീയതി',
  'Decided at': 'തീരുമാനിച്ചത്',
  'Progress': 'പുരോഗതി',
  'e.g. 42 houses done; 6 new voters': 'ഉദാ: 42 വീടുകൾ കഴിഞ്ഞു; 6 പുതിയ വോട്ടർമാർ',
  'Not started': 'തുടങ്ങിയില്ല',
  'Committee meeting': 'കമ്മിറ്റി യോഗം',
  'General body': 'ജനറൽ ബോഡി',
  'Voter list update': 'വോട്ടർ പട്ടിക പുതുക്കൽ',
  'Putting up posters': 'പോസ്റ്റർ പതിക്കൽ',
  'Fund collection': 'ഫണ്ട് ശേഖരണം',
  'New meeting': 'പുതിയ യോഗം',
  'Type of meeting': 'യോഗത്തിന്റെ തരം',
  'First point': 'ഒന്നാം പോയിന്റ്',
  'Add a point': 'പോയിന്റ് ചേർക്കുക',
  'Invitations (automatic)': 'ക്ഷണം (സ്വയം)',
  'members of every branch below': 'താഴെയുള്ള എല്ലാ ബ്രാഞ്ചുകളിലെയും അംഗങ്ങൾ',
  'committee members': 'കമ്മിറ്റി അംഗങ്ങൾ',
  'reminders the evening before (6 pm) and that morning (7 am)': 'ഓർമ്മപ്പെടുത്തൽ: തലേന്ന് വൈകിട്ട് 6, അന്ന് രാവിലെ 7',
  'Type of work': 'ചുമതലയുടെ തരം',
  'Details': 'വിവരം',
  'e.g. Booth 185: add new voters, mark those who died': 'ഉദാ: ബൂത്ത് 185 — പുതിയ വോട്ടർമാരെ ചേർക്കുക, മരിച്ചവരെ രേഖപ്പെടുത്തുക',
  'Who will do it': 'ആർക്ക്',
  'chosen': 'പേർ തിരഞ്ഞെടുത്തു',
  'Choose who will do it.': 'ചുമതല ആർക്കെന്ന് തിരഞ്ഞെടുക്കുക.',
  'A reminder goes out the evening before the due date.': 'അവസാന തീയതിയുടെ തലേന്ന് വൈകിട്ട് ഓർമ്മപ്പെടുത്തൽ പോകും.',
  'Give to': 'നൽകുക:',
  'people': 'പേർ',
  'Give task': 'ചുമതല നൽകുക',
  'Give party work': 'പാർട്ടി ചുമതല നൽകുക',
  'Summary of discussion': 'ചർച്ചയുടെ ചുരുക്കം',
  'Make it a task': 'ചുമതലയാക്കുക',
  'The report and attendance reach every committee above, up to the State.': 'റിപ്പോർട്ടും ഹാജറും മുകളിലെ എല്ലാ കമ്മിറ്റികളിലേക്കും — സംസ്ഥാനം വരെ — എത്തും.',
  'Follow up': 'തുടർനടപടി',
  'Schedule a meeting or general body': 'യോഗമോ ജനറൽ ബോഡിയോ നിശ്ചയിക്കുക',
  'My task deadlines': 'എന്റെ ചുമതലകളുടെ അവസാന തീയതി',
  'Things to watch': 'ശ്രദ്ധിക്കേണ്ടവ',
  'Next meeting': 'അടുത്ത യോഗം',
  'task past its date': 'ചുമതല സമയം കഴിഞ്ഞു',
  'tasks past their date': 'ചുമതലകൾ സമയം കഴിഞ്ഞു',
  'Late tasks': 'സമയം കഴിഞ്ഞ ചുമതലകൾ',
  'and below': 'താഴെയുള്ളവയും',
  'Last meeting': 'കഴിഞ്ഞ യോഗം',
  'attendance': 'ഹാജർ',
  'Reports': 'റിപ്പോർട്ടുകൾ',
  'Analysis': 'വിശകലനം',
  'Meetings and attendance below': 'താഴെയുള്ള യോഗങ്ങളും ഹാജറും',
  'What needs attention': 'ശ്രദ്ധ വേണ്ടവ',
  'Complaints': 'പരാതികൾ',
  'From members of the district': 'ജില്ലയിലെ അംഗങ്ങളിൽ നിന്ന്',
  'Complaint': 'പരാതി',
  'Straight to the district secretary': 'ജില്ലാ സെക്രട്ടറിക്ക് നേരിട്ട്',
  'Straight to the district secretary. Nobody in between sees it.': 'ജില്ലാ സെക്രട്ടറിക്ക് നേരിട്ട്. ഇടയിലുള്ള ആർക്കും കാണാനാവില്ല.',
  'Straight to the secretary of': 'നേരിട്ട് സെക്രട്ടറിക്ക്:',
  'New complaint': 'പുതിയ പരാതി',
  'Branch, local and area secretaries cannot see your complaint. Only the district secretary sees it, with your name.': 'ബ്രാഞ്ച്, ലോക്കൽ, ഏരിയ സെക്രട്ടറിമാർക്ക് നിങ്ങളുടെ പരാതി കാണാനാവില്ല. ജില്ലാ സെക്രട്ടറിക്ക് മാത്രം — നിങ്ങളുടെ പേരോടെ.',
  'In review': 'പരിശോധനയിൽ',
  'No complaints here.': 'ഇവിടെ പരാതികളില്ല.',
  'You have not sent any complaint.': 'നിങ്ങൾ പരാതിയൊന്നും അയച്ചിട്ടില്ല.',
  'Organisational matter': 'സംഘടനാ കാര്യം',
  'Reply from the district secretary': 'ജില്ലാ സെക്രട്ടറിയുടെ മറുപടി',
  'Saved. The member sees your reply.': 'സേവ് ചെയ്തു. അംഗത്തിന് മറുപടി കാണാം.',
  'Reply (the member sees it)': 'മറുപടി (അംഗത്തിന് കാണാം)',
  'Save reply': 'മറുപടി സേവ് ചെയ്യുക',
  'Write the complaint (a few words at least).': 'പരാതി എഴുതുക (കുറച്ച് വാക്കുകളെങ്കിലും).',
  'Sent to the district secretary.': 'ജില്ലാ സെക്രട്ടറിക്ക് അയച്ചു.',
  'Sending…': 'അയയ്ക്കുന്നു…',
  'To': 'വരെ',
  'District secretary': 'ജില്ലാ സെക്രട്ടറി',
  'secretary': 'സെക്രട്ടറി',
  'Branch, local and area secretaries cannot see this. Your name is shown only to the district secretary.': 'ബ്രാഞ്ച്, ലോക്കൽ, ഏരിയ സെക്രട്ടറിമാർക്ക് ഇത് കാണാനാവില്ല. നിങ്ങളുടെ പേര് ജില്ലാ സെക്രട്ടറിക്ക് മാത്രം.',
  'What happened? Where, and since when?': 'എന്ത് സംഭവിച്ചു? എവിടെ, എന്ന് മുതൽ?',
  'This month': 'ഈ മാസം',
  'Last 30 days': 'കഴിഞ്ഞ 30 ദിവസം',
  'Last 3 months': 'കഴിഞ്ഞ 3 മാസം',
  'Meeting reports': 'യോഗ റിപ്പോർട്ടുകൾ',
  'Average attendance': 'ശരാശരി ഹാജർ',
  'No report': 'റിപ്പോർട്ട് ഇല്ല',
  'No meetings in this period.': 'ഈ കാലയളവിൽ യോഗങ്ങളില്ല.',
  'decisions': 'തീരുമാനങ്ങൾ',
  'No report yet': 'റിപ്പോർട്ട് നൽകിയിട്ടില്ല',
  'committees below gave no report in this period': 'താഴെയുള്ള കമ്മിറ്റികൾ ഈ കാലയളവിൽ റിപ്പോർട്ട് നൽകിയില്ല',
  'Low attendance': 'ഹാജർ കുറവ്',
  'No committee meeting recorded yet': 'ഇതുവരെ കമ്മിറ്റി യോഗം രേഖപ്പെടുത്തിയില്ല',
  'No committee meeting for': 'കമ്മിറ്റി യോഗമില്ലാതെ',
  'days': 'ദിവസം',
  'meetings without a report': 'യോഗങ്ങൾക്ക് റിപ്പോർട്ടില്ല',
  'General body attendance not marked': 'ജനറൽ ബോഡി ഹാജർ രേഖപ്പെടുത്തിയില്ല',
  'Found by the app from meetings, reports and tasks.': 'യോഗങ്ങൾ, റിപ്പോർട്ടുകൾ, ചുമതലകൾ എന്നിവയിൽ നിന്ന് ആപ്പ് സ്വയം കണ്ടെത്തിയത്.',
  'more': 'കൂടി',
  'Late': 'വൈകി',
  'Tap a branch to open it.': 'ബ്രാഞ്ചിൽ അമർത്തിയാൽ തുറക്കും.',
  'Tap a row to see the committees under it.': 'വരിയിൽ അമർത്തിയാൽ അതിന് താഴെയുള്ള കമ്മിറ്റികൾ കാണാം.',
  'All committee secretaries': 'എല്ലാ കമ്മിറ്റി സെക്രട്ടറിമാർക്കും',
  'State committee members only': 'സംസ്ഥാന കമ്മിറ്റി അംഗങ്ങൾക്ക് മാത്രം',
  'State committee + district secretaries': 'സംസ്ഥാന കമ്മിറ്റി + ജില്ലാ സെക്രട്ടറിമാർ',
  'State and district committee members': 'സംസ്ഥാന + ജില്ലാ കമ്മിറ്റി അംഗങ്ങൾ',
  'Default': 'സ്ഥിരം',
  'districts': 'ജില്ലകൾ',
  'Custom group': 'ഇഷ്ടാനുസരണം',
  'Choose at least one group.': 'ഒരു കൂട്ടമെങ്കിലും തിരഞ്ഞെടുക്കുക.',
  'Give the group a name to save it.': 'സേവ് ചെയ്യാൻ ഈ കൂട്ടത്തിന് ഒരു പേര് നൽകുക.',
  'Could not save the group.': 'കൂട്ടം സേവ് ചെയ്യാനായില്ല.',
  'Level × position, and which districts': 'തലം × സ്ഥാനം, ഏതെല്ലാം ജില്ലകൾ',
  'Everyone': 'എല്ലാവരും',
  '“Committee” means members of the committee who are not secretary or secretariat; for a branch, its members.': '‘കമ്മിറ്റി’ എന്നാൽ സെക്രട്ടറിയോ സെക്രട്ടേറിയറ്റോ അല്ലാത്ത കമ്മിറ്റി അംഗങ്ങൾ; ബ്രാഞ്ചിന് അതിലെ അംഗങ്ങൾ.',
  'Counting…': 'എണ്ണുന്നു…',
  'Reaches': 'എത്തുന്നത്:',
  'Save this group: one tap next time': 'ഈ രീതി സേവ് ചെയ്യുക — അടുത്ത തവണ ഒറ്റ ടാപ്പ്',
  'Name of the group': 'കൂട്ടത്തിന്റെ പേര്',
  'e.g. State + all area secretaries': 'ഉദാ: സംസ്ഥാനം + എല്ലാ ഏരിയ സെക്രട്ടറിമാരും',
  'Use this group': 'ഈ കൂട്ടം ഉപയോഗിക്കുക',
  'Choose a group. Before sending you see how many it reaches.': 'ഒരു കൂട്ടം തിരഞ്ഞെടുക്കുക. അയയ്ക്കും മുമ്പ് എത്ര പേർക്ക് എന്ന് കാണാം.',
  'Custom': 'ഇഷ്ടാനുസരണം',
  'Custom group…': 'ഇഷ്ടാനുസരണം…',
  'Secretaries of': 'സെക്രട്ടറിമാർ:',
  // Adding members: any committee secretary, and numbers already in the app
  'New person': 'പുതിയ ആൾ',
  'Not in the app yet: add them and put them on this committee':
      'ആപ്പിൽ ഇതുവരെ ഇല്ല: ചേർത്ത് ഈ കമ്മിറ്റിയിൽ ഉൾപ്പെടുത്തുക',
  'Someone not in the app yet. Choose their own branch too.':
      'ആപ്പിൽ ഇതുവരെ ഇല്ലാത്തയാൾ. അവരുടെ സ്വന്തം ബ്രാഞ്ചും തിരഞ്ഞെടുക്കുക.',
  'This number is already in the app': 'ഈ നമ്പർ ആപ്പിൽ ഇതിനകം ഉണ്ട്',
  'another branch': 'മറ്റൊരു ബ്രാഞ്ച്',
  'Another member already has this number.': 'ഈ നമ്പർ മറ്റൊരു അംഗത്തിന്റേതാണ്.',
  'Their membership is not active. Open their profile to change their status.':
      'അംഗത്വം സജീവമല്ല. സ്ഥിതി മാറ്റാൻ അവരുടെ പ്രൊഫൈൽ തുറക്കുക.',
  'Their branch is outside your area. Ask their secretary, or the committee above both, to transfer them.':
      'അവരുടെ ബ്രാഞ്ച് നിങ്ങളുടെ പ്രദേശത്തിന് പുറത്താണ്. മാറ്റാൻ അവരുടെ സെക്രട്ടറിയോടോ ഇരുവർക്കും മുകളിലുള്ള കമ്മിറ്റിയോടോ ആവശ്യപ്പെടുക.',
  'Already on this committee.': 'ഇതിനകം ഈ കമ്മിറ്റിയിൽ ഉണ്ട്.',
  'No need to add them again.': 'വീണ്ടും ചേർക്കേണ്ടതില്ല.',
  'Choose the branch below to move them there, or close this form.':
      'അങ്ങോട്ട് മാറ്റാൻ താഴെ ബ്രാഞ്ച് തിരഞ്ഞെടുക്കുക, അല്ലെങ്കിൽ ഈ ഫോം അടയ്ക്കുക.',
  'Already in this branch.': 'ഇതിനകം ഈ ബ്രാഞ്ചിൽ ഉണ്ട്.',
  // Quick polls & birthdays
  'Quick polls': 'അഭിപ്രായ വോട്ട്',
  'New poll': 'പുതിയ അഭിപ്രായ വോട്ട്',
  'No polls yet.': 'ഇതുവരെ അഭിപ്രായ വോട്ടുകളില്ല.',
  'Tap New poll to ask the members of your committee a quick question.': 'നിങ്ങളുടെ കമ്മിറ്റിയിലെ അംഗങ്ങളോട് ഒരു ചോദ്യം ചോദിക്കാൻ \'പുതിയ അഭിപ്രായ വോട്ട്\' അമർത്തുക.',
  'When your committee asks a question, it appears here.': 'നിങ്ങളുടെ കമ്മിറ്റി ഒരു ചോദ്യം ചോദിക്കുമ്പോൾ അത് ഇവിടെ കാണാം.',
  'Questions from your committee. Your vote is secret; only the totals are shown.': 'നിങ്ങളുടെ കമ്മിറ്റിയിൽ നിന്നുള്ള ചോദ്യങ്ങൾ. നിങ്ങളുടെ വോട്ട് രഹസ്യമാണ്; ആകെ എണ്ണം മാത്രമേ കാണിക്കൂ.',
  'Your vote is counted.': 'നിങ്ങളുടെ വോട്ട് രേഖപ്പെടുത്തി.',
  'Voted': 'വോട്ട് ചെയ്തു',
  'Could not vote': 'വോട്ട് ചെയ്യാനായില്ല',
  'Close this poll now?': 'ഈ അഭിപ്രായ വോട്ട് ഇപ്പോൾ അവസാനിപ്പിക്കണോ?',
  'Members can no longer vote, and everyone sees the result.': 'ഇനി അംഗങ്ങൾക്ക് വോട്ട് ചെയ്യാനാവില്ല; ഫലം എല്ലാവർക്കും കാണാം.',
  'Close poll': 'അവസാനിപ്പിക്കുക',
  'Poll closed.': 'അഭിപ്രായ വോട്ട് അവസാനിപ്പിച്ചു.',
  'Tap another answer to change your vote': 'വോട്ട് മാറ്റാൻ മറ്റൊരു ഉത്തരം അമർത്തുക',
  'Vote to see the result': 'ഫലം കാണാൻ വോട്ട് ചെയ്യുക',
  'A poll is waiting for your vote': 'ഒരു അഭിപ്രായ വോട്ട് നിങ്ങളെ കാത്തിരിക്കുന്നു',
  'Write the question.': 'ചോദ്യം എഴുതുക.',
  'Give at least two answers.': 'കുറഞ്ഞത് രണ്ട് ഉത്തരങ്ങൾ നൽകുക.',
  'Members can vote now.': 'അംഗങ്ങൾക്ക് ഇപ്പോൾ വോട്ട് ചെയ്യാം.',
  'Poll started': 'അഭിപ്രായ വോട്ട് തുടങ്ങി',
  'Question': 'ചോദ്യം',
  'Answers': 'ഉത്തരങ്ങൾ',
  'Add an answer': 'ഒരു ഉത്തരം കൂടി ചേർക്കുക',
  'Open for': 'എത്ര ദിവസം തുറന്നിരിക്കും',
  '1 day': '1 ദിവസം',
  'Start the poll': 'അഭിപ്രായ വോട്ട് തുടങ്ങുക',
  'Votes are secret. You will see only the totals.': 'വോട്ടുകൾ രഹസ്യമാണ്. ആകെ എണ്ണം മാത്രമേ നിങ്ങൾക്ക് കാണാനാകൂ.',
  'Ask your members': 'അംഗങ്ങളോട് ചോദിക്കുക',
  'Vote on questions': 'ചോദ്യങ്ങളിൽ വോട്ട് ചെയ്യുക',
  'Vote on your committee\'s questions': 'കമ്മിറ്റിയുടെ ചോദ്യങ്ങളിൽ വോട്ട് ചെയ്യുക',
  'Birthdays this week': 'ഈ ആഴ്ച ജന്മദിനം',
  'Birthdays': 'ജന്മദിനങ്ങൾ',
  'Birthday': 'ജന്മദിനം',
  'Birthday saved.': 'ജന്മദിനം സേവ് ചെയ്തു.',
  'Send wishes on WhatsApp': 'വാട്സ്ആപ്പിൽ ആശംസ അയയ്ക്കുക',
  'Happy birthday, comrade! Red salute.': 'ജന്മദിനാശംസകൾ, സഖാവേ! ലാൽ സലാം.',
  'Next 30 days, in your branch and the committees you are part of.': 'അടുത്ത 30 ദിവസം — നിങ്ങളുടെ ബ്രാഞ്ചിലും നിങ്ങൾ അംഗമായ കമ്മിറ്റികളിലും.',
  'No birthdays in the next 30 days.': 'അടുത്ത 30 ദിവസത്തിൽ ജന്മദിനങ്ങളില്ല.',
  'Members add their own date of birth in Profile. Only the day and month are shown.': 'അംഗങ്ങൾ പ്രൊഫൈലിൽ സ്വന്തം ജനനത്തീയതി ചേർക്കുന്നു. ദിവസവും മാസവും മാത്രമേ കാണിക്കൂ.',
  // Party study library
  'Party study': 'പാർട്ടി പഠനം',
  'Classes, documents, books': 'ക്ലാസ്, രേഖ, പുസ്തകം',
  'Party class notes, documents and books for members.': 'അംഗങ്ങൾക്കുള്ള പാർട്ടി ക്ലാസ് കുറിപ്പുകൾ, രേഖകൾ, പുസ്തകങ്ങൾ.',
  'Party classes': 'പാർട്ടി ക്ലാസുകൾ',
  'Documents': 'രേഖകൾ',
  'Books': 'പുസ്തകങ്ങൾ',
  'Periodicals': 'ആനുകാലികങ്ങൾ',
  'Search the library': 'ലൈബ്രറിയിൽ തിരയുക',
  'Nothing matches the search.': 'തിരച്ചിലിന് ചേരുന്നതൊന്നുമില്ല.',
  'Tap Add to put class notes, documents or books here.': 'ക്ലാസ് കുറിപ്പുകളോ രേഖകളോ പുസ്തകങ്ങളോ ചേർക്കാൻ "ചേർക്കുക" അമർത്തുക.',
  'Party documents on cpimkerala.org': 'cpimkerala.org-ലെ പാർട്ടി രേഖകൾ',
  'Web link': 'വെബ് ലിങ്ക്',
  'Remove this from the library?': 'ഇത് ലൈബ്രറിയിൽ നിന്ന് നീക്കണോ?',
  'Add to the library': 'ലൈബ്രറിയിൽ ചേർക്കുക',
  'Added to the library.': 'ലൈബ്രറിയിൽ ചേർത്തു.',
  'Author or source (optional)': 'രചയിതാവ് / ഉറവിടം (നിർബന്ധമില്ല)',
  'Short note (optional)': 'ചെറുകുറിപ്പ് (നിർബന്ധമില്ല)',
  'What it covers, for which class': 'എന്തിനെക്കുറിച്ച്, ഏത് ക്ലാസിന്',
  'PDF file': 'PDF ഫയൽ',
  'Choose the PDF (up to 25 MB)': 'PDF തിരഞ്ഞെടുക്കുക (25 MB വരെ)',
  'Choose the PDF.': 'PDF തിരഞ്ഞെടുക്കുക.',
  'Paste the link.': 'ലിങ്ക് ചേർക്കുക.',
  'That file is larger than 25 MB.': 'ഫയൽ 25 MB-യിൽ കൂടുതലാണ്.',
  'Could not open': 'തുറക്കാനായില്ല',
  // Crowded houses
  'Crowded houses': 'ആളേറെയുള്ള വീടുകൾ',
  'Many voters on one house number': 'ഒരേ വീട്ടുനമ്പറിൽ നിരവധി വോട്ടർമാർ',
  'House numbers with many voters': 'നിരവധി വോട്ടർമാരുള്ള വീട്ടുനമ്പറുകൾ',
  'A big joint family is normal. Many voters under different house names on one number is worth a visit: the number may be wrong, or some may not live there.': 'വലിയ കൂട്ടുകുടുംബം സാധാരണമാണ്. ഒരേ നമ്പറിൽ വ്യത്യസ്ത വീട്ടുപേരുകളിൽ നിരവധി വോട്ടർമാരുണ്ടെങ്കിൽ നേരിട്ട് പോയി നോക്കണം: നമ്പർ തെറ്റാകാം, ചിലർ അവിടെ താമസിക്കുന്നില്ലായിരിക്കാം.',
  'Voters without a house number (0/ or blank) are not counted here.': 'വീട്ടുനമ്പർ ഇല്ലാത്തവരെ (0/ അല്ലെങ്കിൽ ശൂന്യം) ഇവിടെ എണ്ണുന്നില്ല.',
  'At least': 'കുറഞ്ഞത്',
  'No house number has this many voters.': 'ഇത്രയും വോട്ടർമാരുള്ള വീട്ടുനമ്പർ ഇല്ല.',
  'house numbers': 'വീട്ടുനമ്പറുകൾ',
  'with different house names': 'വ്യത്യസ്ത വീട്ടുപേരുകളോടെ',
  // Possible duplicate voters
  'Possible duplicates': 'ഇരട്ടിപ്പ് സാധ്യത',
  'Same name, relative and age listed twice': 'ഒരേ പേര്, ബന്ധു, പ്രായം രണ്ടിടത്ത്',
  'How they are found': 'എങ്ങനെ കണ്ടെത്തുന്നു',
  'Same voter ID (EPIC) listed twice: almost surely a duplicate.': 'ഒരേ വോട്ടർ ഐഡി (EPIC) രണ്ടുതവണ: മിക്കവാറും ഇരട്ടിപ്പ് തന്നെ.',
  'Same name, same relative, same gender, age a year apart or less.': 'ഒരേ പേര്, ഒരേ ബന്ധു, ഒരേ ലിംഗം, പ്രായവ്യത്യാസം ഒരു വർഷമോ അതിൽ കുറവോ.',
  'Two people can share a name. Check each one on the ground before filing an objection (Form 7).': 'രണ്ടുപേർക്ക് ഒരേ പേര് ഉണ്ടാകാം. ആക്ഷേപം (ഫോം 7) നൽകുന്നതിന് മുമ്പ് ഓരോരുത്തരെയും നേരിട്ട് പരിശോധിക്കുക.',
  'No possible duplicates found in this roll.': 'ഈ പട്ടികയിൽ ഇരട്ടിപ്പ് സാധ്യത കണ്ടെത്തിയില്ല.',
  'to check': 'പരിശോധിക്കാൻ',
  'same voter ID': 'ഒരേ വോട്ടർ ഐഡി',
  'Same voter ID': 'ഒരേ വോട്ടർ ഐഡി',
  'Same name, same house': 'ഒരേ പേര്, ഒരേ വീട്',
  'Same name, different place': 'ഒരേ പേര്, വേറെ സ്ഥലം',
  'Same booth': 'ഒരേ ബൂത്ത്',
  // Local issues (members)
  'Report a problem': 'പ്രശ്നം അറിയിക്കുക',
  'Local issues': 'പ്രാദേശിക പ്രശ്നങ്ങൾ',
  'Report a problem in your area': 'നിങ്ങളുടെ പ്രദേശത്തെ പ്രശ്നം അറിയിക്കുക',
  'Tell the party about a problem in your area. The committee follows it up and replies here.': 'നിങ്ങളുടെ പ്രദേശത്തെ പ്രശ്നം പാർട്ടിയെ അറിയിക്കുക. കമ്മിറ്റി ഇടപെട്ട് ഇവിടെ മറുപടി നൽകും.',
  'Reported to us': 'ഞങ്ങൾക്ക് ലഭിച്ചവ',
  'My reports': 'എന്റെ പരാതികൾ',
  'No issues reported to your committee yet.': 'നിങ്ങളുടെ കമ്മിറ്റിക്ക് ഇതുവരെ പ്രശ്നങ്ങളൊന്നും ലഭിച്ചിട്ടില്ല.',
  'When members report a problem in their area, it appears here.': 'അംഗങ്ങൾ അവരുടെ പ്രദേശത്തെ പ്രശ്നങ്ങൾ അറിയിക്കുമ്പോൾ അത് ഇവിടെ കാണാം.',
  'You have not reported any issue yet.': 'നിങ്ങൾ ഇതുവരെ ഒരു പ്രശ്നവും അറിയിച്ചിട്ടില്ല.',
  'Tap "Report an issue" to tell the committee about a problem in your area.': 'പ്രദേശത്തെ പ്രശ്നം കമ്മിറ്റിയെ അറിയിക്കാൻ "പ്രശ്നം അറിയിക്കുക" അമർത്തുക.',
  'Reply from the committee': 'കമ്മിറ്റിയുടെ മറുപടി',
  'Reply to the member': 'അംഗത്തിന് മറുപടി',
  'What is being done?': 'എന്ത് നടപടിയാണ് എടുക്കുന്നത്?',
  'Send reply': 'മറുപടി അയയ്ക്കുക',
  'Reply sent.': 'മറുപടി അയച്ചു.',
  'Edit reply': 'മറുപടി തിരുത്തുക',
  'Welfare & pension': 'ക്ഷേമം, പെൻഷൻ',
  'Where? (optional)': 'എവിടെ? (നിർബന്ധമില്ല)',
  'Ward, road, landmark': 'വാർഡ്, റോഡ്, അടയാളം',
  'What is the problem?': 'എന്താണ് പ്രശ്നം?',
  'Who is affected, since when': 'ആരെയാണ് ബാധിക്കുന്നത്, എന്നുമുതൽ',
  'Describe the problem in a few words.': 'പ്രശ്നം കുറച്ച് വാക്കുകളിൽ എഴുതുക.',
  'Send to the committee': 'കമ്മിറ്റിക്ക് അയയ്ക്കുക',
  'The committee will follow it up.': 'കമ്മിറ്റി തുടർനടപടി സ്വീകരിക്കും.',
  'Could not send. Check your connection and try again.': 'അയയ്ക്കാനായില്ല. കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  // Posters & videos (share kit)
  'Posters & videos': 'പോസ്റ്ററുകളും വീഡിയോകളും',
  'Share on social media': 'സോഷ്യൽ മീഡിയയിൽ ഷെയർ ചെയ്യാം',
  'Share the party’s posters and videos on WhatsApp, Facebook and Instagram.': 'പാർട്ടിയുടെ പോസ്റ്ററുകളും വീഡിയോകളും WhatsApp, Facebook, Instagram എന്നിവയിൽ ഷെയർ ചെയ്യുക.',
  'Poster': 'പോസ്റ്റർ',
  'Posters': 'പോസ്റ്ററുകൾ',
  'Video': 'വീഡിയോ',
  'Watch': 'കാണുക',
  'Add for sharing': 'ഷെയർ ചെയ്യാൻ ചേർക്കുക',
  'Choose the poster': 'പോസ്റ്റർ തിരഞ്ഞെടുക്കുക',
  'Choose the poster picture.': 'പോസ്റ്റർ ചിത്രം തിരഞ്ഞെടുക്കുക.',
  'Cover picture (optional)': 'കവർ ചിത്രം (നിർബന്ധമില്ല)',
  'Without one, the YouTube picture is used.': 'ഇല്ലെങ്കിൽ YouTube ചിത്രം ഉപയോഗിക്കും.',
  'Video link': 'വീഡിയോ ലിങ്ക്',
  'Paste the video link.': 'വീഡിയോ ലിങ്ക് ചേർക്കുക.',
  'Write a title.': 'തലക്കെട്ട് എഴുതുക.',
  'Text to send with it (optional)': 'ഒപ്പം അയയ്ക്കേണ്ട വാചകം (നിർബന്ധമില്ല)',
  'Message, hashtags…': 'സന്ദേശം, ഹാഷ്ടാഗുകൾ…',
  'Show to members': 'അംഗങ്ങൾക്ക് കാണിക്കുക',
  'Hide from members': 'അംഗങ്ങളിൽ നിന്ന് മറയ്ക്കുക',
  'Hidden from members.': 'അംഗങ്ങളിൽ നിന്ന് മറച്ചു.',
  'Now shown to members.': 'ഇപ്പോൾ അംഗങ്ങൾക്ക് കാണാം.',
  'Post for members': 'അംഗങ്ങൾക്കായി പോസ്റ്റ് ചെയ്യുക',
  'Posted for members.': 'അംഗങ്ങൾക്കായി പോസ്റ്റ് ചെയ്തു.',
  'Nothing to share yet.': 'ഷെയർ ചെയ്യാൻ ഇതുവരെ ഒന്നുമില്ല.',
  'Posters and videos from the party will appear here.': 'പാർട്ടിയുടെ പോസ്റ്ററുകളും വീഡിയോകളും ഇവിടെ വരും.',
  'Tap Add to post a poster or a video for members to share.': 'അംഗങ്ങൾക്ക് ഷെയർ ചെയ്യാൻ പോസ്റ്ററോ വീഡിയോയോ ചേർക്കാൻ "ചേർക്കുക" അമർത്തുക.',
  'Remove this poster?': 'ഈ പോസ്റ്റർ നീക്കണോ?',
  'Remove this video?': 'ഈ വീഡിയോ നീക്കണോ?',
  'Removed.': 'നീക്കി.',
  'Text copied': 'വാചകം പകർത്തി',
  'Text copied.': 'വാചകം പകർത്തി.',
  'Paste it into your post if it does not appear.': 'പോസ്റ്റിൽ വന്നില്ലെങ്കിൽ പേസ്റ്റ് ചെയ്യുക.',
  'Could not load.': 'ലോഡ് ചെയ്യാനായില്ല.',
  'Could not save': 'സേവ് ചെയ്യാനായില്ല',
  'Could not share': 'ഷെയർ ചെയ്യാനായില്ല',
  // Videos (YouTube)
  'Videos': 'വീഡിയോകൾ',
  'Latest videos from the party’s YouTube channels.': 'പാർട്ടിയുടെ YouTube ചാനലുകളിലെ പുതിയ വീഡിയോകൾ.',
  'Open channel': 'ചാനൽ തുറക്കുക',
  'Open YouTube': 'YouTube തുറക്കുക',
  'No videos yet.': 'വീഡിയോകൾ ഇതുവരെ ഇല്ല.',
  'Could not load the videos.': 'വീഡിയോകൾ ലോഡ് ചെയ്യാനായില്ല.',
  'Check the internet connection and try again.': 'ഇന്റർനെറ്റ് കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  // Circular addressee lists
  'District, Area and Local': 'ജില്ലാ, ഏരിയ, ലോക്കൽ',
  'District and Area': 'ജില്ലാ, ഏരിയ',
  'Area and Local': 'ഏരിയ, ലോക്കൽ',
  'District and Local': 'ജില്ലാ, ലോക്കൽ',
  ...geoExact,
  // ---- Brand
  'Visit Fort Kochi branches about the house-visit campaign': 'ഭവന സന്ദർശന ക്യാമ്പയിനെക്കുറിച്ച് ഫോർട്ട് കൊച്ചി ബ്രാഞ്ചുകൾ സന്ദർശിക്കുക',
  'Collect membership renewal figures from Palluruthy': 'പള്ളുരുത്തിയിൽ നിന്ന് അംഗത്വം പുതുക്കൽ കണക്കുകൾ ശേഖരിക്കുക',
  'Committee member': 'കമ്മിറ്റി അംഗം',
  'View only': 'കാണാൻ മാത്രം',
  'The committee secretary replies to circulars on behalf of the committee.': 'കമ്മിറ്റിക്കു വേണ്ടി സർക്കുലറുകൾക്ക് കമ്മിറ്റി സെക്രട്ടറി മറുപടി നൽകും.',
  'Each secretary sees their own committee and every unit below it, and nothing above. A committee member sees the same but only follows it. A branch member sees only their own branch.': 'ഓരോ സെക്രട്ടറിക്കും സ്വന്തം കമ്മിറ്റിയും താഴെയുള്ള എല്ലാ ഘടകങ്ങളും കാണാം; മുകളിലുള്ളവ കാണാനാവില്ല. കമ്മിറ്റി അംഗത്തിന് ഇവയെല്ലാം കാണാം, മാറ്റം വരുത്താനാവില്ല. ബ്രാഞ്ച് അംഗത്തിന് സ്വന്തം ബ്രാഞ്ച് മാത്രം.',
  'Demo numbers: 9000000001 to 9000000005 (secretaries, State down to branch), 9000000006 (branch member) and 9000000007 (Kochi Area Committee member).': 'ഡെമോ നമ്പറുകൾ: 9000000001 മുതൽ 9000000005 വരെ (സംസ്ഥാനം മുതൽ ബ്രാഞ്ച് വരെയുള്ള സെക്രട്ടറിമാർ), 9000000006 (ബ്രാഞ്ച് അംഗം), 9000000007 (കൊച്ചി ഏരിയ കമ്മിറ്റി അംഗം).',
  'Today': 'ഇന്ന്',
  'Tomorrow': 'നാളെ',
  'Yesterday': 'ഇന്നലെ',
  'health': 'സ്കോർ',
  'Language · ഭാഷ': 'ഭാഷ · Language',
  'CPI(M) Kerala': 'സി.പി.ഐ(എം) കേരളം',
  'CPI(M)': 'സി.പി.ഐ(എം)',
  'COMMUNIST PARTY OF INDIA\n(MARXIST)': 'കമ്മ്യൂണിസ്റ്റ് പാർട്ടി ഓഫ് ഇന്ത്യ\n(മാർക്സിസ്റ്റ്)',
  'COMMUNIST PARTY\nOF INDIA (MARXIST)': 'കമ്മ്യൂണിസ്റ്റ് പാർട്ടി\nഓഫ് ഇന്ത്യ (മാർക്സിസ്റ്റ്)',
  'CPI(M) MEMBERSHIP': 'സി.പി.ഐ(എം) അംഗത്വം',

  // ---- Home
  'Latest News': 'പുതിയ വാർത്തകൾ',
  'View All': 'എല്ലാം',
  'Upcoming Events': 'വരുന്ന പരിപാടികൾ',
  'View Calendar': 'കലണ്ടർ',
  'What We Stand For': 'ഞങ്ങളുടെ നിലപാടുകൾ',
  'What we stand for': 'ഞങ്ങളുടെ നിലപാടുകൾ',
  'Read': 'വായിക്കുക',
  'Photo Gallery': 'ഫോട്ടോ ഗാലറി',
  'Together\nfor a Democratic,\nSocialist Kerala': 'ഒരു ജനാധിപത്യ,\nസോഷ്യലിസ്റ്റ്\nകേരളത്തിനായി',
  'People • Progress • Equality': 'ജനങ്ങൾ • പുരോഗതി • സമത്വം',
  'Updates': 'വാർത്തകൾ',
  'News & Media': 'മാധ്യമങ്ങൾ',
  'Events': 'പരിപാടികൾ',
  'Programmes': 'പരിപാടികൾ',
  'Public\nServices': 'പൊതു\nസേവനങ്ങൾ',
  'Report an Issue': 'പരാതി നൽകുക',
  'Membership': 'അംഗത്വം',
  'Join / Renew': 'ചേരുക / പുതുക്കുക',
  'Sign in': 'ലോഗിൻ',
  'Circulars': 'സർക്കുലറുകൾ',
  'Donate': 'സംഭാവന',
  'Know More': 'കൂടുതൽ അറിയാം',
  'View': 'കാണുക',
  'No meetings scheduled yet': 'യോഗങ്ങൾ നിശ്ചയിച്ചിട്ടില്ല',
  'Schedule': 'നിശ്ചയിക്കുക',
  'Home': 'ഹോം',
  'News': 'വാർത്ത',
  'Join': 'ചേരൂ',
  'Voter': 'വോട്ടർ',
  'Party': 'പാർട്ടി',
  'Meetings': 'യോഗങ്ങൾ',
  'Tasks': 'ചുമതലകൾ',

  // ---- Donate
  'Party fund': 'പാർട്ടി ഫണ്ട്',
  'Relief fund': 'ദുരിതാശ്വാസ ഫണ്ട്',
  'Election fund': 'തിരഞ്ഞെടുപ്പ് ഫണ്ട്',
  'Card': 'കാർഡ്',
  'Net banking': 'നെറ്റ് ബാങ്കിങ്',
  'Enter an amount of ₹10 or more': 'കുറഞ്ഞത് ₹10 നൽകുക',
  'Enter your name': 'പേര് നൽകുക',
  'Enter a 10-digit mobile number': '10 അക്ക മൊബൈൽ നമ്പർ നൽകുക',
  'PAN looks like ABCDE1234F': 'PAN ഈ രൂപത്തിലാണ്: ABCDE1234F',
  'Please confirm to continue': 'തുടരാൻ ദയവായി സ്ഥിരീകരിക്കുക',
  'Please complete the highlighted fields.': 'അടയാളപ്പെടുത്തിയ ഭാഗങ്ങൾ പൂരിപ്പിക്കുക.',
  'Payment not connected yet': 'പണമടയ്ക്കൽ ഇതുവരെ ബന്ധിപ്പിച്ചിട്ടില്ല',
  'OK': 'ശരി',
  'Back': 'തിരികെ',
  'Support the Party’s work among the people of Kerala.':
      'കേരളത്തിലെ ജനങ്ങൾക്കിടയിലുള്ള പാർട്ടി പ്രവർത്തനങ്ങളെ പിന്തുണയ്ക്കൂ.',
  'Contribute to': 'സംഭാവന ഏതിലേക്ക്',
  'Amount': 'തുക',
  'Other': 'മറ്റുള്ളവ',
  'Amount in ₹': 'തുക (₹)',
  'Your details': 'നിങ്ങളുടെ വിവരങ്ങൾ',
  'Full name': 'മുഴുവൻ പേര്',
  'Mobile number': 'മൊബൈൽ നമ്പർ',
  'Email for receipt (optional)': 'രസീതിനുള്ള ഇമെയിൽ (നിർബന്ധമില്ല)',
  'PAN (optional)': 'PAN (നിർബന്ധമില്ല)',
  'Needed for a tax-deduction receipt': 'നികുതിയിളവ് രസീതിന് ആവശ്യമാണ്',
  'Pay with': 'പണമടയ്ക്കുന്ന രീതി',
  'I am a citizen of India and this contribution is from my own funds.':
      'ഞാൻ ഇന്ത്യൻ പൗരനാണ്; ഈ സംഭാവന എന്റെ സ്വന്തം പണത്തിൽ നിന്നാണ്.',

  // ---- News & public pages
  'Party News': 'പാർട്ടി വാർത്ത',
  'State Committee': 'സംസ്ഥാന കമ്മിറ്റി',
  'Statement': 'പ്രസ്താവന',
  'People’s welfare remains our commitment: CPI(M)':
      'ജനക്ഷേമം തന്നെയാണ് ഞങ്ങളുടെ പ്രതിബദ്ധത: സി.പി.ഐ(എം)',
  'Public outreach campaign expands across all 14 districts':
      'ജനസമ്പർക്ക പ്രചാരണം 14 ജില്ലകളിലേക്കും വ്യാപിക്കുന്നു',
  'Strengthening local self-governance and cooperative sector':
      'തദ്ദേശ സ്വയംഭരണവും സഹകരണ മേഖലയും ശക്തിപ്പെടുത്തുന്നു',
  'Public meeting on local development': 'പ്രാദേശിക വികസനത്തെക്കുറിച്ച് പൊതുയോഗം',
  'Town Hall, Ernakulam': 'ടൗൺ ഹാൾ, എറണാകുളം',
  'An open meeting on local body development plans. Everyone is welcome to attend and raise questions.':
      'തദ്ദേശ സ്ഥാപനങ്ങളുടെ വികസന പദ്ധതികളെക്കുറിച്ചുള്ള തുറന്ന യോഗം. എല്ലാവർക്കും പങ്കെടുക്കാം, ചോദ്യങ്ങൾ ഉന്നയിക്കാം.',
  'Blood donation camp': 'രക്തദാന ക്യാമ്പ്',
  'Voluntary blood donation camp with the district blood bank. Donors should be 18 or older and in good health.':
      'ജില്ലാ ബ്ലഡ് ബാങ്കുമായി ചേർന്ന് സന്നദ്ധ രക്തദാന ക്യാമ്പ്. ദാതാക്കൾക്ക് 18 വയസ്സ് പൂർത്തിയായിരിക്കണം, നല്ല ആരോഗ്യവും വേണം.',
  'Study class: The Constitution of India': 'പഠന ക്ലാസ്: ഇന്ത്യൻ ഭരണഘടന',
  'An introductory study class on the Constitution of India, open to students and the public.':
      'ഇന്ത്യൻ ഭരണഘടനയെക്കുറിച്ചുള്ള ആമുഖ പഠന ക്ലാസ്. വിദ്യാർത്ഥികൾക്കും പൊതുജനങ്ങൾക്കും പങ്കെടുക്കാം.',
  'Describe the issue in a sentence or two': 'പ്രശ്നം ഒന്നോ രണ്ടോ വാചകത്തിൽ വിവരിക്കുക',
  'Choose the branch for your area': 'നിങ്ങളുടെ പ്രദേശത്തെ ബ്രാഞ്ച് തിരഞ്ഞെടുക്കുക',
  'Report an issue': 'പരാതി അറിയിക്കുക',
  'Tell the local branch about a problem in your area: roads, water, ration, pensions or anything else. A party worker will follow up.':
      'റോഡ്, കുടിവെള്ളം, റേഷൻ, പെൻഷൻ തുടങ്ങി നിങ്ങളുടെ പ്രദേശത്തെ ഏത് പ്രശ്നവും പ്രാദേശിക ബ്രാഞ്ചിനെ അറിയിക്കൂ. ഒരു പാർട്ടി പ്രവർത്തകൻ തുടർനടപടി സ്വീകരിക്കും.',
  'What is the issue?': 'എന്താണ് പ്രശ്നം?',
  'Describe it and where it is': 'പ്രശ്നവും സ്ഥലവും വിവരിക്കുക',
  'Your area (branch)': 'നിങ്ങളുടെ പ്രദേശം (ബ്രാഞ്ച്)',
  'Choose the branch near you': 'അടുത്തുള്ള ബ്രാഞ്ച് തിരഞ്ഞെടുക്കുക',
  'Your name': 'നിങ്ങളുടെ പേര്',
  'Your name and number are shared only with the branch, to follow up on this issue.':
      'ഈ പ്രശ്നത്തിൽ തുടർനടപടിക്കായി മാത്രം നിങ്ങളുടെ പേരും നമ്പറും ബ്രാഞ്ചുമായി പങ്കിടും.',
  'Send to branch': 'ബ്രാഞ്ചിലേക്ക് അയയ്ക്കുക',
  'The full story will appear here once the app is connected to the party news feed.':
      'ആപ്പ് പാർട്ടി വാർത്താ ഫീഡുമായി ബന്ധിപ്പിച്ചാൽ മുഴുവൻ വാർത്തയും ഇവിടെ കാണാം.',
  'Organised by': 'സംഘാടകർ',
  'About': 'വിവരം',
  'Venue': 'സ്ഥലം',

  // ---- Login
  'Enter your 10-digit mobile number': 'നിങ്ങളുടെ 10 അക്ക മൊബൈൽ നമ്പർ നൽകുക',
  'That code is not right. Try again.': 'കോഡ് തെറ്റാണ്. വീണ്ടും ശ്രമിക്കുക.',
  'Number not registered': 'നമ്പർ രജിസ്റ്റർ ചെയ്തിട്ടില്ല',
  'Only party members registered with a branch can log in. You can explore the app as a visitor.':
      'ബ്രാഞ്ചിൽ രജിസ്റ്റർ ചെയ്ത പാർട്ടി അംഗങ്ങൾക്ക് മാത്രമേ ലോഗിൻ ചെയ്യാനാകൂ. സന്ദർശകനായി ആപ്പ് കണ്ടുനോക്കാം.',
  'Demo numbers: 9000000001 to 9000000005 (secretaries, State down to branch) and 9000000006 (branch member).':
      'ഡെമോ നമ്പറുകൾ: 9000000001 മുതൽ 9000000005 വരെ (സംസ്ഥാനം മുതൽ ബ്രാഞ്ച് വരെയുള്ള സെക്രട്ടറിമാർ), 9000000006 (ബ്രാഞ്ച് അംഗം).',
  'Apply for membership': 'അംഗത്വത്തിന് അപേക്ഷിക്കുക',
  'Close': 'അടയ്ക്കുക',
  'Welcome Back': 'വീണ്ടും സ്വാഗതം',
  'Login to continue your journey\nwith CPI(M)': 'സി.പി.ഐ(എം)-നൊപ്പമുള്ള യാത്ര\nതുടരാൻ ലോഗിൻ ചെയ്യുക',
  'Mobile Number': 'മൊബൈൽ നമ്പർ',
  'Sent': 'അയച്ചു',
  'Get OTP': 'OTP നേടുക',
  'Enter OTP': 'OTP നൽകുക',
  'Hide code': 'കോഡ് മറയ്ക്കുക',
  'Show code': 'കോഡ് കാണിക്കുക',
  'We will send a 6-digit code': '6 അക്ക കോഡ് അയയ്ക്കും',
  'Resend OTP': 'OTP വീണ്ടും അയയ്ക്കുക',
  'Skip for now': 'ഇപ്പോൾ ഒഴിവാക്കുക',
  'Not a member yet?': 'ഇതുവരെ അംഗമല്ലേ?',
  'Apply Now': 'അപേക്ഷിക്കൂ',
  'Login': 'ലോഗിൻ',
  'For party members': 'പാർട്ടി അംഗങ്ങൾക്ക്',
  'Sign in with your registered mobile number to see your committee, meetings and tasks.':
      'കമ്മിറ്റിയും യോഗങ്ങളും ചുമതലകളും കാണാൻ രജിസ്റ്റർ ചെയ്ത മൊബൈൽ നമ്പർ ഉപയോഗിച്ച് ലോഗിൻ ചെയ്യുക.',
  'Not a member yet? Apply': 'ഇതുവരെ അംഗമല്ലേ? അപേക്ഷിക്കൂ',

  // ---- Join tab
  'Get involved': 'പങ്കാളിയാകൂ',
  'Be part of the\nmovement': 'ഈ പ്രസ്ഥാനത്തിന്റെ\nഭാഗമാകൂ',
  'Join the party, give your time in your area, or support our work.':
      'പാർട്ടിയിൽ ചേരൂ, നിങ്ങളുടെ പ്രദേശത്ത് സമയം നൽകൂ, അല്ലെങ്കിൽ ഞങ്ങളുടെ പ്രവർത്തനങ്ങളെ പിന്തുണയ്ക്കൂ.',
  'Choose how you’d like to help': 'എങ്ങനെ സഹായിക്കാമെന്ന് തിരഞ്ഞെടുക്കൂ',
  'Become a member': 'അംഗമാകൂ',
  'Apply online. Your local branch will contact you.': 'ഓൺലൈനായി അപേക്ഷിക്കൂ. പ്രാദേശിക ബ്രാഞ്ച് നിങ്ങളെ ബന്ധപ്പെടും.',
  'Apply now': 'അപേക്ഷിക്കൂ',
  'Volunteer': 'സന്നദ്ധസേവനം',
  'Relief work, blood camps, campaigns — give an hour or a weekend.':
      'ദുരിതാശ്വാസം, രക്തദാന ക്യാമ്പ്, പ്രചാരണം — ഒരു മണിക്കൂറോ ഒരു വാരാന്ത്യമോ നൽകൂ.',
  'Sign up': 'പേര് നൽകൂ',
  'Party, relief or election fund': 'പാർട്ടി, ദുരിതാശ്വാസ, തിരഞ്ഞെടുപ്പ് ഫണ്ട്',
  'Roads, water, ration — tell your branch': 'റോഡ്, വെള്ളം, റേഷൻ — ബ്രാഞ്ചിനെ അറിയിക്കൂ',
  'What happens after you apply': 'അപേക്ഷിച്ച ശേഷം',
  'You apply': 'നിങ്ങൾ അപേക്ഷിക്കുന്നു',
  'Fill a short form with your branch and contact.': 'ബ്രാഞ്ചും ഫോൺ നമ്പറും ചേർത്ത് ചെറിയ ഫോം പൂരിപ്പിക്കൂ.',
  'Your branch calls you': 'ബ്രാഞ്ച് നിങ്ങളെ വിളിക്കും',
  'The branch secretary gets in touch.': 'ബ്രാഞ്ച് സെക്രട്ടറി ബന്ധപ്പെടും.',
  'Meet the branch': 'ബ്രാഞ്ചുമായി കൂടിക്കാഴ്ച',
  'Attend a branch meeting in your area.': 'നിങ്ങളുടെ പ്രദേശത്തെ ബ്രാഞ്ച് യോഗത്തിൽ പങ്കെടുക്കൂ.',
  'Decision': 'തീരുമാനം',
  'The branch shares its decision with you.': 'ബ്രാഞ്ച് തീരുമാനം നിങ്ങളെ അറിയിക്കും.',
  'Already a member?': 'ഇതിനകം അംഗമാണോ?',
  'Log in with your registered mobile number.': 'രജിസ്റ്റർ ചെയ്ത മൊബൈൽ നമ്പർ ഉപയോഗിച്ച് ലോഗിൻ ചെയ്യൂ.',

  // ---- News tab
  'Central Committee': 'കേന്ദ്ര കമ്മിറ്റി',
  'Central Committee Meeting 16 – 18 Jan 2026': 'കേന്ദ്ര കമ്മിറ്റി യോഗം, 2026 ജനുവരി 16 – 18',
  'National': 'ദേശീയം',
  'Statements': 'പ്രസ്താവനകൾ',
  'CPI(M) begins massive 50,000-strong march from Charoti to Palghar in Maharashtra':
      'മഹാരാഷ്ട്രയിൽ ചാരോട്ടി മുതൽ പാൽഘർ വരെ 50,000 പേരുടെ ബഹുജന മാർച്ചിന് സി.പി.ഐ(എം) തുടക്കമിട്ടു',
  'Solidarity': 'ഐക്യദാർഢ്യം',
  'Left parties observe June 17 as National Day of Solidarity with Palestine':
      'ജൂൺ 17 പലസ്തീൻ ഐക്യദാർഢ്യ ദേശീയ ദിനമായി ഇടതുപാർട്ടികൾ ആചരിച്ചു',
  'Thousands voice opposition to the implementation of the Citizenship Amendment Act in Kollam':
      'പൗരത്വ ഭേദഗതി നിയമം നടപ്പാക്കുന്നതിനെതിരെ കൊല്ലത്ത് ആയിരങ്ങളുടെ പ്രതിഷേധം',
  'All': 'എല്ലാം',
  'News & updates': 'വാർത്തകൾ',
  'What’s happening': 'പുതിയ വിശേഷങ്ങൾ',
  'Party news from Kerala and across India, in one place.':
      'കേരളത്തിലെയും രാജ്യത്തെയും പാർട്ടി വാർത്തകൾ ഒരിടത്ത്.',
  'Top story': 'പ്രധാന വാർത്ത',
  'Latest': 'ഏറ്റവും പുതിയത്',
  'Programmes you can attend': 'പങ്കെടുക്കാവുന്ന പരിപാടികൾ',
  'See all': 'എല്ലാം',
  'More updates on cpim.org': 'cpim.org-ൽ കൂടുതൽ വാർത്തകൾ',
  'Visit': 'തുറക്കുക',

  // ---- Voter tab
  'Voter help': 'വോട്ടർ സഹായം',
  'Every vote counts.\nMake sure yours does.': 'ഓരോ വോട്ടും വിലപ്പെട്ടത്.\nനിങ്ങളുടേത് ഉറപ്പാക്കൂ.',
  'Check your name, register or fix your details using the Election Commission’s official services.':
      'തിരഞ്ഞെടുപ്പ് കമ്മീഷന്റെ ഔദ്യോഗിക സേവനങ്ങളിലൂടെ പേര് പരിശോധിക്കാം, രജിസ്റ്റർ ചെയ്യാം, വിവരങ്ങൾ തിരുത്താം.',
  'Can I register?': 'എനിക്ക് രജിസ്റ്റർ ചെയ്യാമോ?',
  'What do you need to do?': 'നിങ്ങൾക്ക് എന്താണ് ചെയ്യേണ്ടത്?',
  'New voter': 'പുതിയ വോട്ടർ',
  'First time on the roll': 'ആദ്യമായി പട്ടികയിൽ ചേരാൻ',
  'Moved or need a correction': 'താമസം മാറിയോ തിരുത്തലോ',
  'Address, name, photo, replacement card': 'വിലാസം, പേര്, ഫോട്ടോ, പുതിയ കാർഡ്',
  'Download e-EPIC': 'e-EPIC ഡൗൺലോഡ്',
  'Digital voter ID': 'ഡിജിറ്റൽ വോട്ടർ ഐഡി',
  'Save your card as a PDF': 'കാർഡ് PDF ആയി സേവ് ചെയ്യാം',
  'Living abroad': 'വിദേശത്ത് താമസം',
  'Overseas Indian voters': 'പ്രവാസി ഇന്ത്യൻ വോട്ടർമാർ',
  'Add Aadhaar': 'ആധാർ ചേർക്കുക',
  'For existing voters': 'നിലവിലുള്ള വോട്ടർമാർക്ക്',
  'Remove a name': 'പേര് നീക്കം ചെയ്യാൻ',
  'Death, shifted out or an objection': 'മരണം, താമസം മാറൽ, അല്ലെങ്കിൽ ആക്ഷേപം',
  'Panchayat & municipality elections': 'പഞ്ചായത്ത്, നഗരസഭ തിരഞ്ഞെടുപ്പുകൾ',
  'A separate voter list': 'പ്രത്യേക വോട്ടർ പട്ടിക',
  'Local body elections in Kerala use a roll kept by the State Election Commission. Check and register for it separately at sec.kerala.gov.in.':
      'കേരളത്തിലെ തദ്ദേശ തിരഞ്ഞെടുപ്പുകൾക്ക് സംസ്ഥാന തിരഞ്ഞെടുപ്പ് കമ്മീഷൻ തയ്യാറാക്കുന്ന പ്രത്യേക പട്ടികയാണ്. sec.kerala.gov.in-ൽ പ്രത്യേകം പരിശോധിച്ച് രജിസ്റ്റർ ചെയ്യുക.',
  'Need help?': 'സഹായം വേണോ?',
  'Call 1950': '1950-ൽ വിളിക്കുക',
  'National voter helpline of the Election Commission': 'തിരഞ്ഞെടുപ്പ് കമ്മീഷന്റെ ദേശീയ വോട്ടർ ഹെൽപ്‌ലൈൻ',
  'Talk to your BLO': 'BLO-യുമായി സംസാരിക്കൂ',
  'Book a call with your Booth Level Officer on the voters portal':
      'വോട്ടേഴ്സ് പോർട്ടലിൽ ബൂത്ത് ലെവൽ ഓഫീസറുമായി കോൾ ബുക്ക് ചെയ്യാം',
  'Voter Helpline app': 'വോട്ടർ ഹെൽപ്‌ലൈൻ ആപ്പ്',
  'The Election Commission’s official app — search the app store':
      'തിരഞ്ഞെടുപ്പ് കമ്മീഷന്റെ ഔദ്യോഗിക ആപ്പ് — ആപ്പ് സ്റ്റോറിൽ തിരയുക',
  'Search “Voter Helpline” in the Play Store or App Store.':
      'Play Store-ലോ App Store-ലോ “Voter Helpline” എന്ന് തിരയുക.',
  'Chief Electoral Officer, Kerala': 'മുഖ്യ തിരഞ്ഞെടുപ്പ് ഓഫീസർ, കേരളം',
  'Schedules, roll revisions and notices for Kerala': 'കേരളത്തിലെ സമയക്രമം, പട്ടിക പുതുക്കൽ, അറിയിപ്പുകൾ',
  'For information only. Applications are made on the official Election Commission portals; the party does not collect or submit them.':
      'വിവരത്തിനു മാത്രം. അപേക്ഷകൾ തിരഞ്ഞെടുപ്പ് കമ്മീഷന്റെ ഔദ്യോഗിക പോർട്ടലുകളിലാണ് നൽകേണ്ടത്; പാർട്ടി അവ ശേഖരിക്കുകയോ സമർപ്പിക്കുകയോ ചെയ്യുന്നില്ല.',
  'Is your name on the voter list?': 'നിങ്ങളുടെ പേര് വോട്ടർ പട്ടികയിലുണ്ടോ?',
  'Search by your details, EPIC number or mobile.': 'വിവരങ്ങൾ, EPIC നമ്പർ, മൊബൈൽ എന്നിവ ഉപയോഗിച്ച് തിരയാം.',
  'Search the electoral roll': 'വോട്ടർ പട്ടികയിൽ തിരയുക',
  'Your date of birth': 'നിങ്ങളുടെ ജനനത്തീയതി',
  'You can register now': 'ഇപ്പോൾ രജിസ്റ്റർ ചെയ്യാം',
  'You are 18 or older. If your name is not on the roll yet, apply with Form 6.':
      'നിങ്ങൾക്ക് 18 വയസ്സ് പൂർത്തിയായി. പട്ടികയിൽ പേരില്ലെങ്കിൽ ഫോം 6 വഴി അപേക്ഷിക്കുക.',
  'You can apply in advance': 'മുൻകൂട്ടി അപേക്ഷിക്കാം',
  'Not yet': 'ഇപ്പോൾ ആയിട്ടില്ല',
  'Indian citizens can register from 18. There are four qualifying dates a year — 1 Jan, 1 Apr, 1 Jul and 1 Oct — and you can apply in advance from 17.':
      '18 വയസ്സ് മുതൽ ഇന്ത്യൻ പൗരന്മാർക്ക് രജിസ്റ്റർ ചെയ്യാം. വർഷത്തിൽ നാല് യോഗ്യതാ തീയതികളുണ്ട് — ജനുവരി 1, ഏപ്രിൽ 1, ജൂലൈ 1, ഒക്ടോബർ 1. 17 വയസ്സ് മുതൽ മുൻകൂട്ടി അപേക്ഷിക്കാം.',
  'Date of birth': 'ജനനത്തീയതി',
  'Choose your date of birth': 'ജനനത്തീയതി തിരഞ്ഞെടുക്കുക',

  // ---- Volunteer
  'House visits': 'ഭവന സന്ദർശനം',
  'Campaigns': 'ക്യാമ്പയിനുകൾ',
  'Relief work': 'ദുരിതാശ്വാസം',
  'Blood donation': 'രക്തദാനം',
  'Social media': 'സോഷ്യൽ മീഡിയ',
  'Office & data': 'ഓഫീസ് & ഡാറ്റ',
  'Cultural events': 'സാംസ്കാരിക പരിപാടികൾ',
  'Study classes': 'പഠന ക്ലാസുകൾ',
  'Weekends': 'വാരാന്ത്യങ്ങൾ',
  'Weekday evenings': 'പ്രവൃത്തിദിന വൈകുന്നേരങ്ങൾ',
  'During emergencies': 'അടിയന്തര സാഹചര്യങ്ങളിൽ',
  'Flexible': 'എപ്പോഴും',
  'Enter your age': 'പ്രായം നൽകുക',
  'Volunteers must be 16 or older': 'സന്നദ്ധ പ്രവർത്തകർക്ക് 16 വയസ്സ് പൂർത്തിയായിരിക്കണം',
  'Pick at least one way to help': 'കുറഞ്ഞത് ഒന്ന് തിരഞ്ഞെടുക്കുക',
  'Give your time to your community. You don’t need to be a party member to volunteer.':
      'നിങ്ങളുടെ സമൂഹത്തിനായി സമയം നൽകൂ. സന്നദ്ധസേവനത്തിന് പാർട്ടി അംഗമാകേണ്ടതില്ല.',
  'About you': 'നിങ്ങളെക്കുറിച്ച്',
  'Mobile': 'മൊബൈൽ',
  'Age': 'പ്രായം',
  'Nearest branch': 'അടുത്തുള്ള ബ്രാഞ്ച്',
  'Choose your branch': 'ബ്രാഞ്ച് തിരഞ്ഞെടുക്കുക',
  'How would you like to help?': 'എങ്ങനെ സഹായിക്കാം?',
  'When are you free?': 'എപ്പോഴാണ് സമയം?',
  'Anything else? (optional)': 'മറ്റെന്തെങ്കിലും? (നിർബന്ധമില്ല)',
  'Languages, a vehicle, first-aid training…': 'ഭാഷകൾ, വാഹനം, പ്രഥമശുശ്രൂഷ പരിശീലനം…',
  'I agree that the branch may call or message me about volunteering. My details are used only for this.':
      'സന്നദ്ധസേവനത്തെക്കുറിച്ച് ബ്രാഞ്ച് എന്നെ വിളിക്കുന്നതിനോ സന്ദേശം അയയ്ക്കുന്നതിനോ ഞാൻ സമ്മതിക്കുന്നു. എന്റെ വിവരങ്ങൾ ഇതിന് മാത്രം ഉപയോഗിക്കും.',
  'Send to my branch': 'എന്റെ ബ്രാഞ്ചിലേക്ക് അയയ്ക്കുക',

  // ---- What we stand for
  'Our goal': 'ഞങ്ങളുടെ ലക്ഷ്യം',
  'People’s Democracy and socialist transformation, through the unity of all patriotic and democratic forces with the worker–peasant alliance at its core.':
      'തൊഴിലാളി–കർഷക സഖ്യത്തെ കാതലാക്കി, എല്ലാ ദേശാഭിമാന ജനാധിപത്യ ശക്തികളുടെയും ഐക്യത്തിലൂടെ ജനകീയ ജനാധിപത്യവും സോഷ്യലിസ്റ്റ് പരിവർത്തനവും.',
  'Work, food & welfare': 'തൊഴിൽ, ഭക്ഷണം, ക്ഷേമം',
  'Right to work and freedom from hunger; a comprehensive public distribution system; free, high-quality education and health; a living wage; workers’ right to bargain and strike; full civil liberties.':
      'തൊഴിലിനുള്ള അവകാശവും പട്ടിണിയിൽ നിന്നുള്ള മോചനവും; സമഗ്ര പൊതുവിതരണ സംവിധാനം; സൗജന്യവും ഉന്നത നിലവാരമുള്ളതുമായ വിദ്യാഭ്യാസവും ആരോഗ്യവും; ജീവിക്കാനാവശ്യമായ വേതനം; കൂട്ടായ വിലപേശലിനും പണിമുടക്കിനുമുള്ള തൊഴിലാളികളുടെ അവകാശം; പൂർണ്ണ പൗരാവകാശങ്ങൾ.',
  'Land & economy': 'ഭൂമിയും സമ്പദ്‌വ്യവസ്ഥയും',
  'Radical land reform and modern agriculture; public ownership of key sectors; ending corporate monopolies; foreign investment only in selected sectors for technology; highly progressive taxation.':
      'സമൂലമായ ഭൂപരിഷ്കരണവും ആധുനിക കൃഷിയും; പ്രധാന മേഖലകളിൽ പൊതു ഉടമസ്ഥത; കോർപ്പറേറ്റ് കുത്തകകൾ അവസാനിപ്പിക്കൽ; സാങ്കേതികവിദ്യയ്ക്കായി തിരഞ്ഞെടുത്ത മേഖലകളിൽ മാത്രം വിദേശ നിക്ഷേപം; ഉയർന്ന പുരോഗമന നികുതി സമ്പ്രദായം.',
  'Equality & dignity': 'സമത്വവും അന്തസ്സും',
  'Annihilation of caste; equality for women and for all religions, sexualities, languages and nationalities; dignity for the disabled; a secular state and an ecological civilisation.':
      'ജാതി ഉന്മൂലനം; സ്ത്രീകൾക്കും എല്ലാ മതങ്ങൾക്കും ലൈംഗികതകൾക്കും ഭാഷകൾക്കും ദേശീയതകൾക്കും തുല്യത; ഭിന്നശേഷിക്കാർക്ക് അന്തസ്സ്; മതനിരപേക്ഷ രാഷ്ട്രവും പാരിസ്ഥിതിക നാഗരികതയും.',
  'Peace & solidarity': 'സമാധാനവും ഐക്യദാർഢ്യവും',
  'Struggle against US-led imperialism; proletarian internationalism; South–South cooperation; friendly relations with neighbours; universal nuclear disarmament.':
      'അമേരിക്കൻ നേതൃത്വത്തിലുള്ള സാമ്രാജ്യത്വത്തിനെതിരായ പോരാട്ടം; തൊഴിലാളിവർഗ അന്താരാഷ്ട്രീയത; ദക്ഷിണ–ദക്ഷിണ സഹകരണം; അയൽരാജ്യങ്ങളുമായി സൗഹൃദം; സാർവത്രിക ആണവ നിരായുധീകരണം.',

  // ---- Organisation: levels, roles, statuses
  'State': 'സംസ്ഥാനം',
  'District': 'ജില്ല',
  'District Committee': 'ജില്ലാ കമ്മിറ്റി',
  'District Committees': 'ജില്ലാ കമ്മിറ്റികൾ',
  'Area': 'ഏരിയ',
  'Area Committee': 'ഏരിയ കമ്മിറ്റി',
  'Area Committees': 'ഏരിയ കമ്മിറ്റികൾ',
  'Local': 'ലോക്കൽ',
  'Local Committee': 'ലോക്കൽ കമ്മിറ്റി',
  'Local Committees': 'ലോക്കൽ കമ്മിറ്റികൾ',
  'Local committee': 'ലോക്കൽ കമ്മിറ്റി',
  'Branch': 'ബ്രാഞ്ച്',
  'Branches': 'ബ്രാഞ്ചുകൾ',
  'Secretary': 'സെക്രട്ടറി',
  'Branch Secretary': 'ബ്രാഞ്ച് സെക്രട്ടറി',
  'Secretariat': 'സെക്രട്ടേറിയറ്റ്',
  'Secretariat Member': 'സെക്രട്ടേറിയറ്റ് അംഗം',
  'Branch Member': 'ബ്രാഞ്ച് അംഗം',
  'Committee Member': 'കമ്മിറ്റി അംഗം',
  'Open': 'തുറക്കുക',
  'In progress': 'നടന്നുവരുന്നു',
  'Done': 'പൂർത്തിയായി',
  'Pending': 'ബാക്കി',
  'Acknowledged': 'കൈപ്പറ്റി',
  'Acted on': 'നടപടിയെടുത്തു',
  'New membership': 'പുതിയ അംഗത്വം',
  'Renewal': 'പുതുക്കൽ',
  'Waiting for review': 'പരിശോധന കാത്തിരിക്കുന്നു',
  'Approved': 'അംഗീകരിച്ചു',
  'Not approved': 'അംഗീകരിച്ചില്ല',
  'Healthy': 'മികച്ചത്',
  'Needs attention': 'ശ്രദ്ധ വേണം',
  'Lagging': 'പിന്നിൽ',
  'AKG Centre, Thiruvananthapuram': 'എ.കെ.ജി സെന്റർ, തിരുവനന്തപുരം',
  'To be announced': 'പിന്നീട് അറിയിക്കും',
  'Agenda to be circulated': 'അജണ്ട പിന്നീട് നൽകും',

  // ---- Organisation: tiles
  'Minutes recorded': 'മിനിറ്റ്സ് രേഖപ്പെടുത്തി',
  'Decision done': 'തീരുമാനം നടപ്പാക്കി',
  'Decision not done yet': 'തീരുമാനം ഇതുവരെ നടപ്പാക്കിയില്ല',
  'Awaiting minutes': 'മിനിറ്റ്സ് ബാക്കി',
  'Urgent': 'അടിയന്തരം',
  'Your reply: ': 'നിങ്ങളുടെ മറുപടി: ',

  // ---- Organisation: forms
  'Give the meeting a title.': 'യോഗത്തിന് ഒരു പേര് നൽകുക.',
  'Schedule a meeting': 'യോഗം നിശ്ചയിക്കുക',
  'Title': 'തലക്കെട്ട്',
  'Date': 'തീയതി',
  'Time': 'സമയം',
  'Agenda': 'അജണ്ട',
  'One item per line': 'ഓരോ വരിയിലും ഒരു വിഷയം',
  'Schedule meeting': 'യോഗം നിശ്ചയിക്കുക',
  'Describe the task.': 'ചുമതല വിവരിക്കുക.',
  'Record a decision': 'തീരുമാനം രേഖപ്പെടുത്തുക',
  'Add a task': 'ചുമതല ചേർക്കുക',
  'What needs to be done?': 'എന്താണ് ചെയ്യേണ്ടത്?',
  'Responsible': 'ചുമതല ആർക്ക്',
  'Due date': 'അവസാന തീയതി',
  'Save decision': 'തീരുമാനം സേവ് ചെയ്യുക',
  'Add task': 'ചുമതല ചേർക്കുക',
  'Add a subject and a message.': 'വിഷയവും സന്ദേശവും ചേർക്കുക.',
  'Issue a circular': 'സർക്കുലർ അയയ്ക്കുക',
  'Subject': 'വിഷയം',
  'Message': 'സന്ദേശം',
  'What should the committees do?': 'കമ്മിറ്റികൾ എന്ത് ചെയ്യണം?',
  'Normal': 'സാധാരണ',
  'Reply by': 'മറുപടി നൽകേണ്ട തീയതി',
  'Send circular': 'സർക്കുലർ അയയ്ക്കുക',
  'Note': 'കുറിപ്പ്',
  'Cancel': 'റദ്ദാക്കുക',
  'Save': 'സേവ് ചെയ്യുക',

  // ---- Organisation: search, lists
  'Nothing here.': 'ഇവിടെ ഒന്നുമില്ല.',
  'Search committees or members': 'കമ്മിറ്റികളോ അംഗങ്ങളെയോ തിരയുക',
  'Clear': 'മായ്ക്കുക',
  'Type at least 2 letters, for example "Kochi" or "Anil".':
      'കുറഞ്ഞത് 2 അക്ഷരങ്ങൾ ടൈപ്പ് ചെയ്യുക, ഉദാ: "Kochi", "Anil".',
  'No matches.': 'ഒന്നും കണ്ടെത്തിയില്ല.',
  'Committees': 'കമ്മിറ്റികൾ',
  'Members': 'അംഗങ്ങൾ',
  'Filter by name': 'പേര് ഉപയോഗിച്ച് തിരയുക',
  'No committees match.': 'ഇതുമായി യോജിക്കുന്ന കമ്മിറ്റികളില്ല.',

  // ---- Membership
  'Join the Party or renew your membership through your local branch.':
      'പ്രാദേശിക ബ്രാഞ്ച് വഴി പാർട്ടിയിൽ ചേരാം, അംഗത്വം പുതുക്കാം.',
  'Send an application to the branch where you live or work.':
      'താമസിക്കുന്നതോ ജോലി ചെയ്യുന്നതോ ആയ സ്ഥലത്തെ ബ്രാഞ്ചിലേക്ക് അപേക്ഷ അയയ്ക്കൂ.',
  'Renew membership': 'അംഗത്വം പുതുക്കുക',
  'Existing members: renew for this year with your membership number.':
      'നിലവിലെ അംഗങ്ങൾ: അംഗത്വ നമ്പർ ഉപയോഗിച്ച് ഈ വർഷത്തേക്ക് പുതുക്കൂ.',
  'Applications to review': 'പരിശോധിക്കേണ്ട അപേക്ഷകൾ',
  'Volunteer offers': 'സന്നദ്ധസേവന താൽപര്യങ്ങൾ',
  'How it works': 'എങ്ങനെ',
  'Apply through a branch': 'ബ്രാഞ്ച് വഴി അപേക്ഷിക്കുക',
  'Choose the branch nearest to where you live or work.':
      'താമസസ്ഥലത്തിനോ ജോലിസ്ഥലത്തിനോ അടുത്തുള്ള ബ്രാഞ്ച് തിരഞ്ഞെടുക്കുക.',
  'The branch reviews it': 'ബ്രാഞ്ച് പരിശോധിക്കും',
  'The branch secretary contacts you and the branch decides.':
      'ബ്രാഞ്ച് സെക്രട്ടറി ബന്ധപ്പെടും; ബ്രാഞ്ച് തീരുമാനമെടുക്കും.',
  'Candidate membership': 'കാൻഡിഡേറ്റ് അംഗത്വം',
  'Approved applicants first become candidate members, then full members.':
      'അംഗീകരിക്കപ്പെടുന്നവർ ആദ്യം കാൻഡിഡേറ്റ് അംഗങ്ങളും പിന്നീട് പൂർണ്ണ അംഗങ്ങളുമാകും.',
  'Enter your full name': 'മുഴുവൻ പേര് നൽകുക',
  'You must be 18 or older': '18 വയസ്സ് പൂർത്തിയായിരിക്കണം',
  'Enter your locality or ward': 'സ്ഥലമോ വാർഡോ നൽകുക',
  'Choose a branch': 'ബ്രാഞ്ച് തിരഞ്ഞെടുക്കുക',
  'Enter your membership number': 'അംഗത്വ നമ്പർ നൽകുക',
  'Occupation': 'തൊഴിൽ',
  'Locality / ward': 'സ്ഥലം / വാർഡ്',
  'Recommended by (optional)': 'ശുപാർശ ചെയ്തത് (നിർബന്ധമില്ല)',
  'Party members who know you': 'നിങ്ങളെ അറിയുന്ന പാർട്ടി അംഗങ്ങൾ',
  'Membership number': 'അംഗത്വ നമ്പർ',
  'I accept the Party Programme and Constitution and will work in a Party unit.':
      'പാർട്ടി പരിപാടിയും ഭരണഘടനയും ഞാൻ അംഗീകരിക്കുന്നു; ഒരു പാർട്ടി ഘടകത്തിൽ പ്രവർത്തിക്കും.',
  'I agree that my details are shared with the branch and the committees above it, only to process this application.':
      'ഈ അപേക്ഷ പരിഗണിക്കാൻ മാത്രമായി എന്റെ വിവരങ്ങൾ ബ്രാഞ്ചുമായും മേൽകമ്മിറ്റികളുമായും പങ്കിടുന്നതിന് ഞാൻ സമ്മതിക്കുന്നു.',
  'Send application': 'അപേക്ഷ അയയ്ക്കുക',
  'Send renewal': 'പുതുക്കൽ അയയ്ക്കുക',
  'Search by branch, local committee or area': 'ബ്രാഞ്ച്, ലോക്കൽ കമ്മിറ്റി, ഏരിയ എന്നിവ ഉപയോഗിച്ച് തിരയുക',
  'Search': 'തിരയുക',
  'No branch found.': 'ബ്രാഞ്ച് കണ്ടെത്തിയില്ല.',
  'Application sent': 'അപേക്ഷ അയച്ചു',
  'Renewal sent': 'പുതുക്കൽ അപേക്ഷ അയച്ചു',
  'They will be added as a candidate member of the branch.': 'ബ്രാഞ്ചിൽ കാൻഡിഡേറ്റ് അംഗമായി ചേർക്കും.',
  'Their membership will be renewed for this year.': 'ഈ വർഷത്തേക്ക് അംഗത്വം പുതുക്കും.',
  'The application will be marked as not approved.': 'അപേക്ഷ അംഗീകരിച്ചില്ല എന്ന് രേഖപ്പെടുത്തും.',
  'Approve': 'അംഗീകരിക്കുക',
  'Decline': 'നിരസിക്കുക',
  'Membership applications': 'അംഗത്വ അപേക്ഷകൾ',
  'To review': 'പരിശോധിക്കാൻ',
  'Decided': 'തീരുമാനിച്ചവ',
  'No decisions yet.': 'തീരുമാനങ്ങൾ ഒന്നുമില്ല.',
  'No volunteer offers yet. They appear here when someone signs up from the app.':
      'സന്നദ്ധസേവന താൽപര്യങ്ങൾ ഇതുവരെയില്ല. ആപ്പിൽ ആരെങ്കിലും പേര് നൽകുമ്പോൾ ഇവിടെ കാണാം.',
  'Contacted': 'ബന്ധപ്പെട്ടു',
  'Undo': 'പഴയപടി',
  'Mark contacted': 'ബന്ധപ്പെട്ടു',

  // ---- Profile
  'Meetings attended': 'പങ്കെടുത്ത യോഗങ്ങൾ',
  'Tasks on you': 'നിങ്ങളുടെ ചുമതലകൾ',
  'Circulars answered': 'മറുപടി നൽകിയ സർക്കുലറുകൾ',
  'Switch role': 'റോൾ മാറുക',
  'See the app as a secretary at another level (demo)': 'മറ്റൊരു തലത്തിലെ സെക്രട്ടറിയായി ആപ്പ് കാണുക (ഡെമോ)',
  'Positions held': 'വഹിക്കുന്ന സ്ഥാനങ്ങൾ',
  'Settings': 'ക്രമീകരണങ്ങൾ',
  'Language': 'ഭാഷ',
  'Notifications': 'അറിയിപ്പുകൾ',
  'Circulars, meetings': 'സർക്കുലറുകൾ, യോഗങ്ങൾ',
  'Meetings, tasks': 'യോഗങ്ങൾ, ചുമതലകൾ',
  'Privacy': 'സ്വകാര്യത',
  'Phone numbers hidden': 'ഫോൺ നമ്പർ കാണിക്കില്ല',
  'Signing out is turned off in the demo.': 'ഡെമോയിൽ സൈൻ ഔട്ട് ലഭ്യമല്ല.',
  'Sign out': 'സൈൻ ഔട്ട്',
  'Sample data for demonstration. All names are fictional.': 'പ്രദർശനത്തിനുള്ള മാതൃകാ വിവരങ്ങൾ. എല്ലാ പേരുകളും സാങ്കൽപ്പികം.',

  // ---- Meetings
  'Minutes saved.': 'മിനിറ്റ്സ് സേവ് ചെയ്തു.',
  'The secretary records the minutes after the meeting. Decisions will appear here.':
      'യോഗത്തിനു ശേഷം സെക്രട്ടറി മിനിറ്റ്സ് രേഖപ്പെടുത്തും. തീരുമാനങ്ങൾ ഇവിടെ കാണാം.',
  'Summary': 'സംഗ്രഹം',
  'Decisions & follow-up': 'തീരുമാനങ്ങളും തുടർനടപടിയും',
  'Add': 'ചേർക്കുക',
  'No decisions recorded for this meeting.': 'ഈ യോഗത്തിൽ തീരുമാനങ്ങൾ രേഖപ്പെടുത്തിയിട്ടില്ല.',
  'Each decision is listed under its agenda item above.': 'ഓരോ തീരുമാനവും മുകളിൽ അതത് അജണ്ടയ്ക്ക് കീഴിൽ കാണാം.',
  'Other decisions are listed under their agenda items above.': 'മറ്റ് തീരുമാനങ്ങൾ മുകളിൽ അതത് അജണ്ടകൾക്ക് കീഴിൽ കാണാം.',
  'Scheduled': 'നിശ്ചയിച്ചു',
  'Minutes': 'മിനിറ്റ്സ്',
  'Recorded': 'രേഖപ്പെടുത്തി',
  'Decisions': 'തീരുമാനങ്ങൾ',
  'Follow-up': 'തുടർനടപടി',
  'Record what was discussed and the decisions taken. Each decision goes to the member responsible as a task.':
      'ചർച്ച ചെയ്തതും എടുത്ത തീരുമാനങ്ങളും രേഖപ്പെടുത്തുക. ഓരോ തീരുമാനവും ചുമതലയായി ബന്ധപ്പെട്ട അംഗത്തിന് പോകും.',
  'After the meeting, record the minutes here. Decisions become tasks for the members responsible.':
      'യോഗത്തിനു ശേഷം മിനിറ്റ്സ് ഇവിടെ രേഖപ്പെടുത്തുക. തീരുമാനങ്ങൾ ബന്ധപ്പെട്ട അംഗങ്ങളുടെ ചുമതലകളാകും.',
  'Record minutes & decisions': 'മിനിട്സും തീരുമാനങ്ങളും രേഖപ്പെടുത്തുക',
  'Record minutes': 'മിനിറ്റ്സ് രേഖപ്പെടുത്തുക',
  'This week': 'ഈ ആഴ്ച',
  'Later': 'പിന്നീട്',
  'Upcoming': 'വരാനിരിക്കുന്നവ',
  'Held': 'നടന്നവ',
  'Schedule a branch meeting': 'ബ്രാഞ്ച് യോഗം നിശ്ചയിക്കുക',
  'Schedule a committee meeting': 'കമ്മിറ്റി യോഗം നിശ്ചയിക്കുക',
  'Show all': 'എല്ലാം കാണിക്കുക',
  'No meetings held yet.': 'യോഗങ്ങൾ ഒന്നും നടന്നിട്ടില്ല.',
  'No meetings coming up.': 'വരാനിരിക്കുന്ന യോഗങ്ങളില്ല.',
  'No meetings on this day.': 'ഈ ദിവസം യോഗങ്ങളില്ല.',
  'No meetings scheduled.': 'യോഗങ്ങൾ നിശ്ചയിച്ചിട്ടില്ല.',
  'Describe each decision, or remove the empty ones.': 'ഓരോ തീരുമാനവും വിവരിക്കുക, അല്ലെങ്കിൽ ശൂന്യമായവ നീക്കുക.',
  'Meeting held. Minutes to be added.': 'യോഗം നടന്നു. മിനിറ്റ്സ് ചേർക്കാനുണ്ട്.',
  'Discard these minutes?': 'ഈ മിനിറ്റ്സ് ഉപേക്ഷിക്കണോ?',
  'What you have written will not be saved.': 'എഴുതിയത് സേവ് ചെയ്യപ്പെടില്ല.',
  'Keep writing': 'എഴുത്ത് തുടരുക',
  'Discard': 'ഉപേക്ഷിക്കുക',
  'Note what was discussed under each agenda item and the decisions taken. Each decision goes to the person responsible as a task.':
      'ഓരോ അജണ്ടയിലും ചർച്ച ചെയ്തതും എടുത്ത തീരുമാനങ്ങളും രേഖപ്പെടുത്തുക. ഓരോ തീരുമാനവും ചുമതലയായി ബന്ധപ്പെട്ടയാൾക്ക് പോകും.',
  'Other decisions': 'മറ്റ് തീരുമാനങ്ങൾ',
  'Anything decided outside the agenda.': 'അജണ്ടയ്ക്ക് പുറത്ത് തീരുമാനിച്ചവ.',
  'Add decision': 'തീരുമാനം ചേർക്കുക',
  'Summary (optional)': 'സംഗ്രഹം (നിർബന്ധമില്ല)',
  'Anything else to record about the meeting': 'യോഗത്തെക്കുറിച്ച് രേഖപ്പെടുത്താൻ മറ്റെന്തെങ്കിലും',
  'Save minutes': 'മിനിറ്റ്സ് സേവ് ചെയ്യുക',
  'Remove decision': 'തീരുമാനം നീക്കുക',
  'What was decided?': 'എന്താണ് തീരുമാനിച്ചത്?',
  'Describe the decision': 'തീരുമാനം വിവരിക്കുക',
  'Discussion': 'ചർച്ച',
  'What was discussed?': 'എന്താണ് ചർച്ച ചെയ്തത്?',

  // ---- Circulars
  'From State': 'സംസ്ഥാനത്ത് നിന്ന്',
  'Awaiting replies': 'മറുപടി കാത്തിരിക്കുന്നവ',
  'Nothing in this list.': 'ഈ പട്ടികയിൽ ഒന്നുമില്ല.',
  'Your committee’s reply': 'നിങ്ങളുടെ കമ്മിറ്റിയുടെ മറുപടി',
  'URGENT': 'അടിയന്തരം',
  'Mark as acted on': 'നടപടിയെടുത്തതായി രേഖപ്പെടുത്തുക',
  'What was done? (optional)': 'എന്ത് ചെയ്തു? (നിർബന്ധമില്ല)',
  'Your branch secretary replies to circulars on behalf of the branch.':
      'ബ്രാഞ്ചിനു വേണ്ടി സർക്കുലറുകൾക്ക് ബ്രാഞ്ച് സെക്രട്ടറി മറുപടി നൽകും.',
  'Acknowledged.': 'കൈപ്പറ്റി.',
  'Acknowledge': 'കൈപ്പറ്റി',
  'Passed on': 'കൈമാറി',
  'No reply yet': 'മറുപടി ഇതുവരെയില്ല',
  'Received': 'ലഭിച്ചവ',
  'No circulars received.': 'സർക്കുലറുകൾ ലഭിച്ചിട്ടില്ല.',
  'No circulars sent yet.': 'സർക്കുലറുകൾ അയച്ചിട്ടില്ല.',
  'Passed on to the units below.': 'താഴെയുള്ള ഘടകങ്ങളിലേക്ക് കൈമാറി.',
  'committee': 'കമ്മിറ്റി',
  'committees': 'കമ്മിറ്റികൾ',

  // ---- Member home & committee
  'Your branch': 'നിങ്ങളുടെ ബ്രാഞ്ച്',
  'No branch meetings yet.': 'ബ്രാഞ്ച് യോഗങ്ങൾ ഇതുവരെ ഇല്ല.',
  'LATEST MINUTES': 'പുതിയ മിനിറ്റ്സ്',
  'My tasks': 'എന്റെ ചുമതലകൾ',
  'Nothing assigned to you right now.': 'ഇപ്പോൾ നിങ്ങൾക്ക് ചുമതലകളൊന്നുമില്ല.',
  'Circulars to your branch': 'ബ്രാഞ്ചിനുള്ള സർക്കുലറുകൾ',
  'Branch members': 'ബ്രാഞ്ച് അംഗങ്ങൾ',
  'Members see their own branch only. Secretaries run meetings, tasks and circulars.':
      'അംഗങ്ങൾക്ക് സ്വന്തം ബ്രാഞ്ച് മാത്രമേ കാണാനാകൂ. യോഗങ്ങളും ചുമതലകളും സർക്കുലറുകളും സെക്രട്ടറിമാരാണ് കൈകാര്യം ചെയ്യുന്നത്.',
  'Hello,': 'നമസ്കാരം,',
  'Switch': 'മാറുക',
  'Member since': 'അംഗമായത്',
  'Structure': 'ഘടന',
  'YOUR COMMITTEE': 'നിങ്ങളുടെ കമ്മിറ്റി',
  'In committee': 'കമ്മിറ്റിയിൽ',
  'Open tasks': 'ബാക്കി ചുമതലകൾ',
  'Units under this committee will appear here once they are added.':
      'ഈ കമ്മിറ്റിക്ക് കീഴിലെ ഘടകങ്ങൾ ചേർത്താൽ ഇവിടെ കാണാം.',
  'Branch secretary': 'ബ്രാഞ്ച് സെക്രട്ടറി',
  'Committee members': 'കമ്മിറ്റി അംഗങ്ങൾ',
  'Task added.': 'ചുമതല ചേർത്തു.',
  'Tap the circle on a task to move it to the next status.': 'അടുത്ത ഘട്ടത്തിലേക്ക് മാറ്റാൻ ചുമതലയിലെ വൃത്തത്തിൽ അമർത്തുക.',

  // ---- Organisation hub
  'Replies awaited': 'മറുപടി കാത്തിരിക്കുന്നു',
  'Circulars to answer': 'മറുപടി ബാക്കി',
  'Overdue tasks': 'വൈകിയ ചുമതലകൾ',
  'Overdue below you': 'താഴെ വൈകിയവ',
  'Apply': 'അപേക്ഷിക്കുക',
  'renew': 'പുതുക്കുക',
  'Your committee': 'നിങ്ങളുടെ കമ്മിറ്റി',
  'Weakest first': 'ദുർബലമായവ ആദ്യം',
  'Health combines meeting decisions carried out, replies to circulars and tasks done on time.':
      'നടപ്പാക്കിയ യോഗതീരുമാനങ്ങൾ, സർക്കുലറുകൾക്കുള്ള മറുപടി, സമയത്ത് പൂർത്തിയാക്കിയ ചുമതലകൾ എന്നിവ ചേർന്നതാണ് ആരോഗ്യ സൂചിക.',
  'View all': 'എല്ലാം കാണുക',
  'Tap a level to see every unit at that level.': 'ആ തലത്തിലെ എല്ലാ ഘടകങ്ങളും കാണാൻ ഒരു തലത്തിൽ അമർത്തുക.',
  'Coming up': 'വരാനിരിക്കുന്നത്',
  'Good morning': 'സുപ്രഭാതം',
  'Good afternoon': 'നമസ്കാരം',
  'Good evening': 'ശുഭസായാഹ്നം',
  'Good morning,': 'സുപ്രഭാതം,',
  'Good afternoon,': 'നമസ്കാരം,',
  'Good evening,': 'ശുഭസായാഹ്നം,',
  'Search the organisation': 'സംഘടനയിൽ തിരയുക',
  'Organisation health': 'സംഘടനാ ആരോഗ്യം',
  'Branch health': 'ബ്രാഞ്ച് ആരോഗ്യം',
  'Replies': 'മറുപടികൾ',
  'Tasks on time': 'സമയത്ത്',
  'NEXT MEETING': 'അടുത്ത യോഗം',
  'Highest body in the state': 'സംസ്ഥാനത്തെ ഉന്നത ഘടകം',
  'One for each district': 'ഓരോ ജില്ലയ്ക്കും ഒന്ന്',
  'Guide the local committees': 'ലോക്കൽ കമ്മിറ്റികളെ നയിക്കുന്നു',
  'Guide the branches': 'ബ്രാഞ്ചുകളെ നയിക്കുന്നു',
  'Primary units of the party': 'പാർട്ടിയുടെ പ്രാഥമിക ഘടകങ്ങൾ',

  // ---- Tasks
  'Mine': 'എന്റേത്',
  'Committee': 'കമ്മിറ്റി',
  'Add a task for your branch': 'ബ്രാഞ്ചിന് ചുമതല ചേർക്കുക',
  'Add a task for your committee': 'കമ്മിറ്റിക്ക് ചുമതല ചേർക്കുക',
  'Your committee has no open tasks.': 'കമ്മിറ്റിക്ക് ബാക്കി ചുമതലകളില്ല.',
  'Nothing overdue. Well done.': 'വൈകിയതൊന്നുമില്ല. നന്നായി!',
  'No completed tasks yet.': 'പൂർത്തിയായ ചുമതലകൾ ഇതുവരെയില്ല.',
  'Tap the circle on your own task to update it.': 'സ്വന്തം ചുമതല പുതുക്കാൻ അതിലെ വൃത്തത്തിൽ അമർത്തുക.',
  'Contact members': 'അംഗങ്ങളെ ബന്ധപ്പെടുക',
  'Search by name, committee or occupation': 'പേര്, കമ്മിറ്റി, തൊഴിൽ എന്നിവ ഉപയോഗിച്ച് തിരയുക',
  'No one matches your search.': 'തിരഞ്ഞതുമായി യോജിക്കുന്ന ആരുമില്ല.',

  // ---- Contact sheet & role switcher
  'Call': 'വിളിക്കുക',
  'View the app as…': 'ആപ്പ് ഇങ്ങനെ കാണുക…',
  'Each secretary sees their own committee and every unit below it, and nothing above. A branch member sees only their own branch.':
      'ഓരോ സെക്രട്ടറിക്കും സ്വന്തം കമ്മിറ്റിയും താഴെയുള്ള എല്ലാ ഘടകങ്ങളും കാണാം; മുകളിലുള്ളവ കാണാനാവില്ല. ബ്രാഞ്ച് അംഗത്തിന് സ്വന്തം ബ്രാഞ്ച് മാത്രം.',
  'Not signed in': 'ലോഗിൻ ചെയ്തിട്ടില്ല',
  'Secretaries': 'സെക്രട്ടറിമാർ',
  'Party member': 'പാർട്ടി അംഗം',
  'Member view': 'അംഗത്തിന്റെ കാഴ്ച',
  'Signed out. Now viewing as a public visitor.': 'സൈൻ ഔട്ട് ചെയ്തു. ഇപ്പോൾ സന്ദർശകനായി കാണുന്നു.',
  'Public visitor': 'സന്ദർശകൻ',
  'News, programmes, donate and apply for membership': 'വാർത്ത, പരിപാടികൾ, സംഭാവന, അംഗത്വ അപേക്ഷ',

  // ---- Level names in lower case (inside sentences)
  'district committee': 'ജില്ലാ കമ്മിറ്റി',
  'area committee': 'ഏരിയ കമ്മിറ്റി',
  'local committee': 'ലോക്കൽ കമ്മിറ്റി',
  'branch': 'ബ്രാഞ്ച്',

  // ---- Sample organisation content
  'Collect membership fees from houses in Ward 2': 'വാർഡ് 2-ലെ വീടുകളിൽ നിന്ന് അംഗത്വ ഫീസ് പിരിക്കുക',
  'Local committee member': 'ലോക്കൽ കമ്മിറ്റി അംഗം',
  'Membership renewal: send district reports': 'അംഗത്വം പുതുക്കൽ: ജില്ലാ റിപ്പോർട്ടുകൾ അയയ്ക്കുക',
  'All district committees should complete membership renewal in their areas and send a consolidated report with area-wise figures, new members enrolled, and members not renewed with reasons.':
      'എല്ലാ ജില്ലാ കമ്മിറ്റികളും അവരുടെ പ്രദേശങ്ങളിലെ അംഗത്വം പുതുക്കൽ പൂർത്തിയാക്കി, ഏരിയ തിരിച്ചുള്ള കണക്കുകളും പുതുതായി ചേർന്ന അംഗങ്ങളും പുതുക്കാത്തവരും കാരണങ്ങളും ഉൾപ്പെടുത്തിയ ഏകീകൃത റിപ്പോർട്ട് അയയ്ക്കണം.',
  'Area-wise figures compiled and sent.': 'ഏരിയ തിരിച്ചുള്ള കണക്കുകൾ തയ്യാറാക്കി അയച്ചു.',
  'Passed on to area committees.': 'ഏരിയ കമ്മിറ്റികളിലേക്ക് കൈമാറി.',
  'Passed on to local committees.': 'ലോക്കൽ കമ്മിറ്റികളിലേക്ക് കൈമാറി.',
  'Membership registers verified.': 'അംഗത്വ രജിസ്റ്ററുകൾ പരിശോധിച്ചു.',
  'Local body elections: form ward-level booth committees': 'തദ്ദേശ തിരഞ്ഞെടുപ്പ്: വാർഡ് തല ബൂത്ത് കമ്മിറ്റികൾ രൂപീകരിക്കുക',
  'Booth committees must be formed in every ward before the end of the month. District committees should confirm the schedule for each area and report any ward where a committee cannot be formed.':
      'മാസാവസാനത്തിന് മുമ്പ് എല്ലാ വാർഡുകളിലും ബൂത്ത് കമ്മിറ്റികൾ രൂപീകരിക്കണം. ജില്ലാ കമ്മിറ്റികൾ ഓരോ ഏരിയയുടെയും സമയക്രമം ഉറപ്പാക്കുകയും കമ്മിറ്റി രൂപീകരിക്കാനാകാത്ത വാർഡുകൾ അറിയിക്കുകയും വേണം.',
  'Monsoon relief: coordinate volunteer teams': 'മഴക്കാല ദുരിതാശ്വാസം: സന്നദ്ധ സംഘങ്ങളെ ഏകോപിപ്പിക്കുക',
  'Districts should set up volunteer teams for relief camps, work with local bodies, and report the number of volunteers deployed.':
      'ജില്ലകൾ ദുരിതാശ്വാസ ക്യാമ്പുകൾക്കായി സന്നദ്ധ സംഘങ്ങൾ രൂപീകരിക്കുകയും തദ്ദേശ സ്ഥാപനങ്ങളുമായി സഹകരിക്കുകയും നിയോഗിച്ച സന്നദ്ധ പ്രവർത്തകരുടെ എണ്ണം അറിയിക്കുകയും വേണം.',
  'Volunteer teams deployed.': 'സന്നദ്ധ സംഘങ്ങളെ നിയോഗിച്ചു.',
  'District cadre convention: confirm delegates': 'ജില്ലാ കേഡർ കൺവെൻഷൻ: പ്രതിനിധികളെ ഉറപ്പാക്കുക',
  'Each area committee should confirm the names of its delegates for the district cadre convention.':
      'ജില്ലാ കേഡർ കൺവെൻഷനിലേക്കുള്ള പ്രതിനിധികളുടെ പേരുകൾ ഓരോ ഏരിയ കമ്മിറ്റിയും ഉറപ്പാക്കണം.',
  'Delegate list sent.': 'പ്രതിനിധി പട്ടിക അയച്ചു.',
  'The secretary presented the report. Members discussed each agenda item and the committee agreed on the follow-up tasks listed below.':
      'സെക്രട്ടറി റിപ്പോർട്ട് അവതരിപ്പിച്ചു. ഓരോ അജണ്ടയും അംഗങ്ങൾ ചർച്ച ചെയ്തു; താഴെ ചേർത്ത തുടർചുമതലകൾ കമ്മിറ്റി അംഗീകരിച്ചു.',
  'Report on the political situation': 'രാഷ്ട്രീയ സ്ഥിതിയെക്കുറിച്ചുള്ള റിപ്പോർട്ട്',
  'Review of district committee reports': 'ജില്ലാ കമ്മിറ്റി റിപ്പോർട്ടുകളുടെ അവലോകനം',
  'Membership renewal progress': 'അംഗത്വം പുതുക്കലിന്റെ പുരോഗതി',
  'Preparations for local body elections': 'തദ്ദേശ തിരഞ്ഞെടുപ്പ് ഒരുക്കങ്ങൾ',
  'Campaign and outreach plan for the quarter': 'ഈ പാദത്തിലെ പ്രചാരണ, ജനസമ്പർക്ക പദ്ധതി',
  'Report from the State Committee meeting': 'സംസ്ഥാന കമ്മിറ്റി യോഗ റിപ്പോർട്ട്',
  'Area-wise membership renewal review': 'ഏരിയ തിരിച്ചുള്ള അംഗത്വം പുതുക്കൽ അവലോകനം',
  'Organising the district cadre convention': 'ജില്ലാ കേഡർ കൺവെൻഷൻ സംഘാടനം',
  'Review of elected representatives’ work': 'ജനപ്രതിനിധികളുടെ പ്രവർത്തന അവലോകനം',
  'Fund collection status': 'ഫണ്ട് പിരിവിന്റെ സ്ഥിതി',
  'Report from the District Committee': 'ജില്ലാ കമ്മിറ്റി റിപ്പോർട്ട്',
  'Local committee reports': 'ലോക്കൽ കമ്മിറ്റി റിപ്പോർട്ടുകൾ',
  'House-visit campaign schedule': 'ഭവന സന്ദർശന ക്യാമ്പയിൻ സമയക്രമം',
  'Issues raised by the public': 'പൊതുജനങ്ങൾ ഉന്നയിച്ച പ്രശ്നങ്ങൾ',
  'Mass organisation activities': 'ബഹുജന സംഘടനാ പ്രവർത്തനങ്ങൾ',
  'Report from the Area Committee': 'ഏരിയ കമ്മിറ്റി റിപ്പോർട്ട്',
  'Branch meeting reports': 'ബ്രാഞ്ച് യോഗ റിപ്പോർട്ടുകൾ',
  'Ward-level public issues': 'വാർഡ് തല പൊതുപ്രശ്നങ്ങൾ',
  'Membership fee collection': 'അംഗത്വ ഫീസ് പിരിവ്',
  'Upcoming programmes': 'വരാനിരിക്കുന്ന പരിപാടികൾ',
  'Report from the Local Committee': 'ലോക്കൽ കമ്മിറ്റി റിപ്പോർട്ട്',
  'House visits in the ward': 'വാർഡിലെ ഭവന സന്ദർശനം',
  'Local issues to take up': 'ഏറ്റെടുക്കേണ്ട പ്രാദേശിക പ്രശ്നങ്ങൾ',
  'Study class': 'പഠന ക്ലാസ്',
  'Consolidate district-wise membership renewal report': 'ജില്ല തിരിച്ചുള്ള അംഗത്വം പുതുക്കൽ റിപ്പോർട്ട് ഏകീകരിക്കുക',
  'Circulate campaign guidelines to district committees': 'പ്രചാരണ മാർഗനിർദേശങ്ങൾ ജില്ലാ കമ്മിറ്റികൾക്ക് നൽകുക',
  'Finalise the state convention schedule': 'സംസ്ഥാന കൺവെൻഷൻ സമയക്രമം അന്തിമമാക്കുക',
  'Collect area-wise membership renewal figures': 'ഏരിയ തിരിച്ചുള്ള അംഗത്വം പുതുക്കൽ കണക്കുകൾ ശേഖരിക്കുക',
  'Organise the district cadre convention': 'ജില്ലാ കേഡർ കൺവെൻഷൻ സംഘടിപ്പിക്കുക',
  'Send the monthly report to the State Committee': 'പ്രതിമാസ റിപ്പോർട്ട് സംസ്ഥാന കമ്മിറ്റിക്ക് അയയ്ക്കുക',
  'Verify local committee membership registers': 'ലോക്കൽ കമ്മിറ്റി അംഗത്വ രജിസ്റ്ററുകൾ പരിശോധിക്കുക',
  'Prepare the house-visit campaign schedule': 'ഭവന സന്ദർശന ക്യാമ്പയിൻ സമയക്രമം തയ്യാറാക്കുക',
  'Send the monthly report to the District Committee': 'പ്രതിമാസ റിപ്പോർട്ട് ജില്ലാ കമ്മിറ്റിക്ക് അയയ്ക്കുക',
  'Collect branch reports for the Area Committee': 'ഏരിയ കമ്മിറ്റിക്കായി ബ്രാഞ്ച് റിപ്പോർട്ടുകൾ ശേഖരിക്കുക',
  'Book a venue for the general body meeting': 'ജനറൽ ബോഡി യോഗത്തിന് സ്ഥലം ബുക്ക് ചെയ്യുക',
  'Follow up on ward-level public complaints': 'വാർഡ് തല പൊതു പരാതികളിൽ തുടർനടപടി',
  'Collect membership fees': 'അംഗത്വ ഫീസ് പിരിക്കുക',
  'Complete house visits in the ward': 'വാർഡിലെ ഭവന സന്ദർശനം പൂർത്തിയാക്കുക',
  'Distribute party publications': 'പാർട്ടി പ്രസിദ്ധീകരണങ്ങൾ വിതരണം ചെയ്യുക',

  // ---- Occupations
  'Farmer': 'കർഷകൻ',
  'Advocate': 'അഭിഭാഷകൻ',
  'Trade union worker': 'ട്രേഡ് യൂണിയൻ പ്രവർത്തകൻ',
  'Coir worker': 'കയർ തൊഴിലാളി',
  'Engineer': 'എഞ്ചിനീയർ',
  'Shop owner': 'കടയുടമ',
  'Retired government employee': 'വിരമിച്ച സർക്കാർ ജീവനക്കാരൻ',
  'Cashew worker': 'കശുവണ്ടി തൊഴിലാളി',
  'Auto-rickshaw driver': 'ഓട്ടോറിക്ഷ ഡ്രൈവർ',
  'Doctor': 'ഡോക്ടർ',
  'Journalist': 'മാധ്യമപ്രവർത്തകൻ',
  'Cooperative bank employee': 'സഹകരണ ബാങ്ക് ജീവനക്കാരൻ',
  'Nurse': 'നഴ്സ്',
  'Fish worker': 'മത്സ്യത്തൊഴിലാളി',
  'Teacher': 'അധ്യാപിക',
  'Student': 'വിദ്യാർത്ഥി',
  // Server connection, login and sign out
  'Connecting…': 'ബന്ധിപ്പിക്കുന്നു…',
  'Communist Party of India (Marxist)': 'കമ്മ്യൂണിസ്റ്റ് പാർട്ടി ഓഫ് ഇന്ത്യ (മാർക്സിസ്റ്റ്)',
  'Could not connect. Check your internet connection and try again.':
      'ബന്ധിപ്പിക്കാനായില്ല. ഇന്റർനെറ്റ് കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  'Try again': 'വീണ്ടും ശ്രമിക്കുക',
  'Profile': 'പ്രൊഫൈൽ',
  'Sign out?': 'സൈൻ ഔട്ട് ചെയ്യണോ?',
  'You will need your mobile number and a new code to log in again.':
      'വീണ്ടും ലോഗിൻ ചെയ്യാൻ മൊബൈൽ നമ്പറും പുതിയ കോഡും വേണം.',
  'Signed out.': 'സൈൻ ഔട്ട് ചെയ്തു.',
  'Code sent by SMS. Test numbers use 123456.':
      'കോഡ് SMS ആയി അയച്ചു. ടെസ്റ്റ് നമ്പറുകൾക്ക് 123456.',
  'Enter the 6-digit code': '6 അക്ക കോഡ് നൽകുക',
  'Phone login is not switched on yet. Please try again later.':
      'ഫോൺ ലോഗിൻ ഇതുവരെ ഓണാക്കിയിട്ടില്ല. പിന്നീട് ശ്രമിക്കുക.',
  'Too many tries. Wait a minute and try again.':
      'ഒരുപാട് ശ്രമങ്ങൾ. ഒരു മിനിറ്റ് കഴിഞ്ഞ് വീണ്ടും ശ്രമിക്കുക.',
  'Could not send a code to this number. Check the number and try again.':
      'ഈ നമ്പറിലേക്ക് കോഡ് അയയ്ക്കാനായില്ല. നമ്പർ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  'No internet connection. Check your connection and try again.':
      'ഇന്റർനെറ്റ് കണക്ഷനില്ല. കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  'You cannot make this change. Showing the saved version.':
      'ഈ മാറ്റം വരുത്താൻ നിങ്ങൾക്ക് അനുവാദമില്ല. സേവ് ചെയ്ത പതിപ്പ് കാണിക്കുന്നു.',
  'Could not save. Check your connection; showing the saved version.':
      'സേവ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിക്കുക; സേവ് ചെയ്ത പതിപ്പ് കാണിക്കുന്നു.',
  // Issues from the public
  'Issues from the public': 'പൊതുജന പരാതികൾ',
  'No issues reported yet. They appear here when someone uses "Report an issue" in the app.':
      'ഇതുവരെ പരാതികളില്ല. ആപ്പിലെ "പരാതി അറിയിക്കുക" വഴി ആരെങ്കിലും അയയ്ക്കുമ്പോൾ ഇവിടെ കാണാം.',
  'New': 'പുതിയത്',
  'Resolved': 'പരിഹരിച്ചു',
  'Start work': 'നടപടി തുടങ്ങുക',
  'Mark resolved': 'പരിഹരിച്ചതായി അടയാളപ്പെടുത്തുക',
  'Reopen': 'വീണ്ടും തുറക്കുക',
  // Chat
  'Chats': 'ചാറ്റുകൾ',
  'Your committee groups and messages': 'നിങ്ങളുടെ കമ്മിറ്റി ഗ്രൂപ്പുകളും സന്ദേശങ്ങളും',
  'Search chats': 'ചാറ്റുകൾ തിരയുക',
  'No chats yet. Tap + to message someone.': 'ഇതുവരെ ചാറ്റുകളില്ല. സന്ദേശം അയയ്ക്കാൻ + അമർത്തുക.',
  'No chats match your search.': 'തിരഞ്ഞതുമായി പൊരുത്തപ്പെടുന്ന ചാറ്റുകളില്ല.',
  'New chat': 'പുതിയ ചാറ്റ്',
  'No messages yet': 'ഇതുവരെ സന്ദേശങ്ങളില്ല',
  'Say hello': 'ഹലോ പറയൂ',
  'This message was deleted': 'ഈ സന്ദേശം നീക്കം ചെയ്തു',
  'Photo': 'ഫോട്ടോ',
  'You': 'നിങ്ങൾ',
  'Search by name or committee': 'പേരോ കമ്മിറ്റിയോ ഉപയോഗിച്ച് തിരയുക',
  'Could not open the chat. Check your connection and try again.': 'ചാറ്റ് തുറക്കാനായില്ല. കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  'Send a photo': 'ഫോട്ടോ അയയ്ക്കുക',
  'Photo library': 'ഫോട്ടോ ലൈബ്രറി',
  'Camera': 'ക്യാമറ',
  'Could not open the photos. Allow access in Settings.': 'ഫോട്ടോകൾ തുറക്കാനായില്ല. സെറ്റിംഗ്സിൽ അനുമതി നൽകുക.',
  'Try sending again': 'വീണ്ടും അയയ്ക്കാൻ ശ്രമിക്കുക',
  'Reply': 'മറുപടി',
  'Copy text': 'വാചകം പകർത്തുക',
  'Delete for everyone': 'എല്ലാവർക്കുമായി നീക്കം ചെയ്യുക',
  'Copied.': 'പകർത്തി.',
  'Could not delete. Check your connection.': 'നീക്കം ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിക്കുക.',
  'No messages yet. Say hello to the committee.': 'ഇതുവരെ സന്ദേശങ്ങളില്ല. കമ്മിറ്റിക്ക് ഹലോ പറയൂ.',
  'No messages yet. Say hello.': 'ഇതുവരെ സന്ദേശങ്ങളില്ല. ഹലോ പറയൂ.',
  'You deleted this message': 'നിങ്ങൾ ഈ സന്ദേശം നീക്കം ചെയ്തു',
  'Earlier message': 'മുമ്പത്തെ സന്ദേശം',
  'Cancel reply': 'മറുപടി റദ്ദാക്കുക',
  'Send': 'അയയ്ക്കുക',
  'Add a caption': 'അടിക്കുറിപ്പ് ചേർക്കുക',
  'Group': 'ഗ്രൂപ്പ്',

  // ---- Public news, programmes & photos (posted by secretaries)
  'Photos': 'ഫോട്ടോകൾ',
  'Post news': 'വാർത്ത നൽകുക',
  'Add programme': 'പരിപാടി ചേർക്കുക',
  'Add photos': 'ഫോട്ടോകൾ ചേർക്കുക',
  'Hidden': 'മറച്ചത്',
  'No news yet.': 'ഇതുവരെ വാർത്തകളില്ല.',
  'Nothing here yet.': 'ഇവിടെ ഇതുവരെ ഒന്നുമില്ല.',
  'No programmes coming up.': 'വരാനിരിക്കുന്ന പരിപാടികളില്ല.',
  'No photos yet.': 'ഇതുവരെ ഫോട്ടോകളില്ല.',
  'Could not load. Check your connection.': 'ലോഡ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിക്കുക.',
  'Could not load the news.': 'വാർത്തകൾ ലോഡ് ചെയ്യാനായില്ല.',
  'Held recently': 'അടുത്തിടെ നടന്നവ',
  'This story has been removed.': 'ഈ വാർത്ത നീക്കം ചെയ്തു.',
  'This programme has been removed.': 'ഈ പരിപാടി നീക്കം ചെയ്തു.',
  'Hidden: only your committee’s secretary can see this.':
      'മറച്ചത്: നിങ്ങളുടെ കമ്മിറ്റി സെക്രട്ടറിക്ക് മാത്രമേ ഇത് കാണാനാകൂ.',
  'More': 'കൂടുതൽ',
  'Remove photo': 'ഫോട്ടോ നീക്കുക',
  'Remove this photo from the gallery?': 'ഈ ഫോട്ടോ ഗാലറിയിൽ നിന്ന് നീക്കണോ?',
  'This cannot be undone.': 'ഇത് തിരിച്ചെടുക്കാനാവില്ല.',
  'Remove': 'നീക്കുക',
  'News post': 'വാർത്ത',
  'Edit': 'തിരുത്തുക',
  'Hide from the public': 'പൊതുജനങ്ങളിൽ നിന്ന് മറയ്ക്കുക',
  'Show to the public': 'പൊതുജനങ്ങൾക്ക് കാണിക്കുക',
  'Hidden from the public.': 'പൊതുജനങ്ങളിൽ നിന്ന് മറച്ചു.',
  'Now shown to the public.': 'ഇപ്പോൾ പൊതുജനങ്ങൾക്ക് കാണാം.',
  'Remove this news post?': 'ഈ വാർത്ത നീക്കണോ?',
  'Programme': 'പരിപാടി',
  'Remove this programme?': 'ഈ പരിപാടി നീക്കണോ?',
  'Add a photo': 'ഫോട്ടോ ചേർക്കുക',
  'Add a photo (optional)': 'ഫോട്ടോ ചേർക്കുക (നിർബന്ധമില്ല)',
  'Edit news': 'വാർത്ത തിരുത്തുക',
  'Post': 'പ്രസിദ്ധീകരിക്കുക',
  'Save as hidden': 'മറച്ച് സേവ് ചെയ്യുക',
  'Section': 'വിഭാഗം',
  'Label': 'ലേബൽ',
  'Campaign': 'ക്യാമ്പയിൻ',
  'Announcement': 'അറിയിപ്പ്',
  'Local News': 'പ്രാദേശിക വാർത്ത',
  'Headline': 'തലക്കെട്ട്',
  'Story': 'വാർത്ത',
  'Leave a blank line between paragraphs': 'ഖണ്ഡികകൾക്കിടയിൽ ഒരു വരി ഒഴിച്ചിടുക',
  'Headline in Malayalam (optional)': 'മലയാളത്തിൽ തലക്കെട്ട് (നിർബന്ധമില്ല)',
  'Story in Malayalam (optional)': 'മലയാളത്തിൽ വാർത്ത (നിർബന്ധമില്ല)',
  'If left empty, the English story is shown': 'ഒഴിച്ചിട്ടാൽ ഇംഗ്ലീഷ് വാർത്ത കാണിക്കും',
  'Link (optional)': 'ലിങ്ക് (നിർബന്ധമില്ല)',
  'Turn off to save it without publishing': 'പ്രസിദ്ധീകരിക്കാതെ സേവ് ചെയ്യാൻ ഓഫ് ചെയ്യുക',
  'Write a headline in English.': 'ഇംഗ്ലീഷിൽ തലക്കെട്ട് എഴുതുക.',
  'This does not look like a web address.': 'ഇത് ശരിയായ വെബ് വിലാസമല്ലെന്ന് തോന്നുന്നു.',
  'Write the story, or add a link to it.': 'വാർത്ത എഴുതുക, അല്ലെങ്കിൽ അതിന്റെ ലിങ്ക് ചേർക്കുക.',
  'Posted.': 'പ്രസിദ്ധീകരിച്ചു.',
  'Saved as hidden.': 'മറച്ച് സേവ് ചെയ്തു.',
  'Saved.': 'സേവ് ചെയ്തു.',
  'Could not upload the photo. Check your connection and try again.':
      'ഫോട്ടോ അപ്‌ലോഡ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  'Could not upload the photos. Check your connection and try again.':
      'ഫോട്ടോകൾ അപ്‌ലോഡ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  'Add a programme': 'പരിപാടി ചേർക്കുക',
  'Edit programme': 'പരിപാടി തിരുത്തുക',
  'Name of the programme': 'പരിപാടിയുടെ പേര്',
  'Who it is for, what will happen': 'ആർക്കുവേണ്ടി, എന്തൊക്കെ നടക്കും',
  'Name in Malayalam (optional)': 'മലയാളത്തിൽ പേര് (നിർബന്ധമില്ല)',
  'Venue in Malayalam (optional)': 'മലയാളത്തിൽ സ്ഥലം (നിർബന്ധമില്ല)',
  'About, in Malayalam (optional)': 'വിവരണം മലയാളത്തിൽ (നിർബന്ധമില്ല)',
  'Give the programme a name in English.': 'പരിപാടിക്ക് ഇംഗ്ലീഷിൽ ഒരു പേര് നൽകുക.',
  'Where will it be held?': 'എവിടെ വെച്ചാണ് നടക്കുക?',
  'Programme added.': 'പരിപാടി ചേർത്തു.',
  'Caption (optional)': 'അടിക്കുറിപ്പ് (നിർബന്ധമില്ല)',
  'Caption in Malayalam (optional)': 'മലയാളത്തിൽ അടിക്കുറിപ്പ് (നിർബന്ധമില്ല)',
  'Add 1 photo': '1 ഫോട്ടോ ചേർക്കുക',
  'Added to the gallery.': 'ഗാലറിയിൽ ചേർത്തു.',

  // ---- Visitor entry & welcome
  'Explore as a visitor': 'സന്ദർശകനായി കാണുക',
  'News, programmes and voter help. No login needed.':
      'വാർത്തകൾ, പരിപാടികൾ, വോട്ടർ സഹായം. ലോഗിൻ വേണ്ട.',
  'Welcome': 'സ്വാഗതം',
  'See what the party is doing across Kerala, find programmes near you, and get involved.':
      'കേരളമാകെ പാർട്ടി എന്തു ചെയ്യുന്നുവെന്ന് അറിയാം, അടുത്തുള്ള പരിപാടികൾ കണ്ടെത്താം, ഒപ്പം ചേരാം.',
  'Latest news': 'പുതിയ വാർത്തകൾ',
  'Events & programmes': 'പരിപാടികൾ',
  'Tap to continue': 'തുടരാൻ അമർത്തുക',
  // ---- Login polish
  'We will send a 6-digit code. No password needed.':
      '6 അക്ക കോഡ് അയയ്ക്കും. പാസ്‌വേഡ് വേണ്ട.',
  'Change': 'മാറ്റുക',
  'News, programmes and voter help as a visitor': 'സന്ദർശകനായി വാർത്തകൾ, പരിപാടികൾ, വോട്ടർ സഹായം',
  'Apply to join through your local branch': 'നിങ്ങളുടെ ബ്രാഞ്ച് വഴി അംഗത്വത്തിന് അപേക്ഷിക്കാം',
  'Explore': 'കണ്ടുനോക്കാം',
  'Latest news and public programmes, no login': 'പുതിയ വാർത്തകളും പൊതുപരിപാടികളും, ലോഗിൻ വേണ്ട',
  // ---- Explore the party (visitors)
  'Our organisation':
      'ഞങ്ങളുടെ സംഘടന',
  'Explore the party':
      'പാർട്ടിയെ അറിയാം',
  'How the CPI(M) is organised, from the Party Congress to your local branch.':
      'പാർട്ടി കോൺഗ്രസ് മുതൽ നിങ്ങളുടെ ബ്രാഞ്ച് വരെ സി.പി.ഐ(എം) എങ്ങനെ സംഘടിപ്പിച്ചിരിക്കുന്നു.',
  'Founded':
      'രൂപീകരണം',
  'Members in India':
      'ഇന്ത്യയിലെ അംഗങ്ങൾ',
  'District committees in Kerala':
      'കേരളത്തിലെ ജില്ലാ കമ്മിറ്റികൾ',
  'Find your committee or branch':
      'നിങ്ങളുടെ കമ്മിറ്റിയോ ബ്രാഞ്ചോ കണ്ടെത്തുക',
  'Place, committee or branch':
      'സ്ഥലം, കമ്മിറ്റി അല്ലെങ്കിൽ ബ്രാഞ്ച്',
  'Type a place, such as Kochi or Kannur, to find its committee.':
      'കമ്മിറ്റി കണ്ടെത്താൻ കൊച്ചി, കണ്ണൂർ പോലെ ഒരു സ്ഥലപ്പേര് ടൈപ്പ് ചെയ്യുക.',
  'Nothing found.':
      'ഒന്നും കണ്ടെത്തിയില്ല.',
  'Committees in Kerala':
      'കേരളത്തിലെ കമ്മിറ്റികൾ',
  'How the party is organised':
      'പാർട്ടിയുടെ സംഘടനാ ഘടന',
  'Leadership':
      'നേതൃത്വം',
  'Full list':
      'പൂർണ്ണ പട്ടിക',
  'Party offices':
      'പാർട്ടി ഓഫീസുകൾ',
  'Central Committee, New Delhi':
      'കേന്ദ്ര കമ്മിറ്റി, ന്യൂഡൽഹി',
  'A. K. Gopalan Bhawan':
      'എ.കെ. ഗോപാലൻ ഭവൻ',
  'AKG Centre':
      'എ.കെ.ജി സെന്റർ',
  'Our journey':
      'ഞങ്ങളുടെ യാത്ര',
  'Read more':
      'കൂടുതൽ വായിക്കാം',
  '1 area committee':
      '1 ഏരിയ കമ്മിറ്റി',
  'Office':
      'ഓഫീസ്',
  'Office details will appear here once the committee adds them.':
      'കമ്മിറ്റി ചേർത്തുകഴിഞ്ഞാൽ ഓഫീസ് വിവരങ്ങൾ ഇവിടെ കാണാം.',
  'Under this committee':
      'ഈ കമ്മിറ്റിക്ക് കീഴിൽ',
  'Get involved here':
      'ഇവിടെ പങ്കാളിയാകൂ',
  'Every level is elected from below; decisions flow from above.':
      'എല്ലാ തലവും താഴെനിന്ന് തിരഞ്ഞെടുക്കപ്പെടുന്നു; തീരുമാനങ്ങൾ മുകളിൽനിന്ന് താഴേക്ക്.',
  'Democratic centralism':
      'ജനാധിപത്യ കേന്ദ്രീകരണം',
  'Committees are elected from below and decide together. The minority carries out the majority decision.':
      'കമ്മിറ്റികൾ താഴെനിന്ന് തിരഞ്ഞെടുക്കപ്പെടുകയും കൂട്ടായി തീരുമാനിക്കുകയും ചെയ്യുന്നു. ഭൂരിപക്ഷ തീരുമാനം ന്യൂനപക്ഷവും നടപ്പാക്കുന്നു.',
  'Who can join':
      'ആർക്കൊക്കെ ചേരാം',
  'Anyone in India aged 18 or over who accepts the Programme, recommended by two members. New members serve a year as candidates.':
      'പരിപാടി അംഗീകരിക്കുന്ന, 18 വയസ്സ് തികഞ്ഞ ഇന്ത്യയിലെ ആർക്കും രണ്ട് അംഗങ്ങളുടെ ശുപാർശയോടെ ചേരാം. പുതിയ അംഗങ്ങൾ ഒരു വർഷം കാൻഡിഡേറ്റ് അംഗങ്ങളായിരിക്കും.',
  'Party Congress':
      'പാർട്ടി കോൺഗ്രസ്',
  'Supreme body · every 3 years':
      'പരമോന്നത ഘടകം · മൂന്ന് വർഷത്തിലൊരിക്കൽ',
  'Delegates from every state meet, ordinarily every three years. The Congress reviews the work done, sets the party’s political line, can revise the Programme and Constitution, and elects the Central Committee by secret ballot.':
      'എല്ലാ സംസ്ഥാനങ്ങളിൽനിന്നുമുള്ള പ്രതിനിധികൾ സാധാരണ മൂന്ന് വർഷത്തിലൊരിക്കൽ ചേരുന്നു. പ്രവർത്തനം അവലോകനം ചെയ്യുന്നു, രാഷ്ട്രീയ നിലപാട് തീരുമാനിക്കുന്നു, പരിപാടിയും ഭരണഘടനയും ഭേദഗതി ചെയ്യാം, രഹസ്യ ബാലറ്റിലൂടെ കേന്ദ്ര കമ്മിറ്റിയെ തിരഞ്ഞെടുക്കുന്നു.',
  'Highest body between Congresses':
      'കോൺഗ്രസുകൾക്കിടയിലെ ഉന്നത ഘടകം',
  'Elected by the Party Congress, it leads the party between Congresses and normally meets at least once every three months.':
      'പാർട്ടി കോൺഗ്രസ് തിരഞ്ഞെടുക്കുന്ന കേന്ദ്ര കമ്മിറ്റി രണ്ട് കോൺഗ്രസുകൾക്കിടയിൽ പാർട്ടിയെ നയിക്കുന്നു; സാധാരണ മൂന്ന് മാസത്തിലൊരിക്കലെങ്കിലും ചേരുന്നു.',
  'Polit Bureau & General Secretary':
      'പോളിറ്റ് ബ്യൂറോയും ജനറൽ സെക്രട്ടറിയും',
  'Leads day to day nationally':
      'ദേശീയതലത്തിൽ ദൈനംദിന നേതൃത്വം',
  'The Central Committee elects the Polit Bureau, headed by the General Secretary, from among its members. It carries on the party’s work between Central Committee meetings, with a Secretariat for daily work.':
      'ജനറൽ സെക്രട്ടറി നയിക്കുന്ന പോളിറ്റ് ബ്യൂറോയെ കേന്ദ്ര കമ്മിറ്റി അതിലെ അംഗങ്ങളിൽനിന്ന് തിരഞ്ഞെടുക്കുന്നു. കേന്ദ്ര കമ്മിറ്റി യോഗങ്ങൾക്കിടയിൽ പാർട്ടി പ്രവർത്തനം നടത്തുന്നു; ദൈനംദിന കാര്യങ്ങൾക്ക് സെക്രട്ടേറിയറ്റുണ്ട്.',
  'Kerala · AKG Centre':
      'കേരളം · എ.കെ.ജി സെന്റർ',
  'Elected by the State Conference, which also sends delegates to the Party Congress. The State Committee and its Secretariat lead the party across Kerala.':
      'സംസ്ഥാന സമ്മേളനം തിരഞ്ഞെടുക്കുന്നു; പാർട്ടി കോൺഗ്രസിലേക്കുള്ള പ്രതിനിധികളെയും സമ്മേളനം തിരഞ്ഞെടുക്കുന്നു. സംസ്ഥാന കമ്മിറ്റിയും സെക്രട്ടേറിയറ്റും കേരളമാകെ പാർട്ടിയെ നയിക്കുന്നു.',
  '14 in Kerala':
      'കേരളത്തിൽ 14',
  'Each district elects its committee at a District Conference, the highest body at district level.':
      'ജില്ലാതലത്തിലെ ഉന്നത ഘടകമായ ജില്ലാ സമ്മേളനത്തിൽ ഓരോ ജില്ലയും കമ്മിറ്റിയെ തിരഞ്ഞെടുക്കുന്നു.',
  'Area & Local Committees':
      'ഏരിയ, ലോക്കൽ കമ്മിറ്റികൾ',
  'Elected by delegate conferences':
      'പ്രതിനിധി സമ്മേളനങ്ങൾ തിരഞ്ഞെടുക്കുന്നു',
  'Set up by the State Committee where needed, these committees connect the districts with the branches and are elected by conferences of delegates.':
      'ആവശ്യമുള്ളിടത്ത് സംസ്ഥാന കമ്മിറ്റി രൂപീകരിക്കുന്ന ഈ കമ്മിറ്റികൾ ജില്ലകളെ ബ്രാഞ്ചുകളുമായി ബന്ധിപ്പിക്കുന്നു; പ്രതിനിധി സമ്മേളനങ്ങൾ ഇവയെ തിരഞ്ഞെടുക്കുന്നു.',
  'Primary unit · up to 15 members':
      'പ്രാഥമിക ഘടകം · പരമാവധി 15 അംഗങ്ങൾ',
  'The base of the party, organised by locality or workplace. A branch has no more than 15 members and elects its own secretary.':
      'പ്രദേശം അല്ലെങ്കിൽ തൊഴിലിടം അടിസ്ഥാനമാക്കി സംഘടിപ്പിക്കുന്ന പാർട്ടിയുടെ അടിത്തറ. ഒരു ബ്രാഞ്ചിൽ 15-ൽ കൂടുതൽ അംഗങ്ങളില്ല; സ്വന്തം സെക്രട്ടറിയെ തിരഞ്ഞെടുക്കുന്നു.',
  'The State Committee leads the party in Kerala between State Conferences. It is elected by the State Conference, which also chooses delegates to the Party Congress.':
      'സംസ്ഥാന സമ്മേളനങ്ങൾക്കിടയിൽ കേരളത്തിൽ പാർട്ടിയെ നയിക്കുന്നത് സംസ്ഥാന കമ്മിറ്റിയാണ്. സംസ്ഥാന സമ്മേളനം ഇതിനെ തിരഞ്ഞെടുക്കുന്നു; പാർട്ടി കോൺഗ്രസ് പ്രതിനിധികളെയും.',
  'A District Committee leads the party across its district. It is elected by the District Conference, the highest body at that level.':
      'ജില്ലയിലാകെ പാർട്ടിയെ നയിക്കുന്നത് ജില്ലാ കമ്മിറ്റിയാണ്. ആ തലത്തിലെ ഉന്നത ഘടകമായ ജില്ലാ സമ്മേളനം ഇതിനെ തിരഞ്ഞെടുക്കുന്നു.',
  'An Area Committee links the District Committee with the local committees and branches in its area. It is elected by a conference of delegates.':
      'ജില്ലാ കമ്മിറ്റിയെ പ്രദേശത്തെ ലോക്കൽ കമ്മിറ്റികളും ബ്രാഞ്ചുകളുമായി ബന്ധിപ്പിക്കുന്നത് ഏരിയ കമ്മിറ്റിയാണ്. പ്രതിനിധി സമ്മേളനം ഇതിനെ തിരഞ്ഞെടുക്കുന്നു.',
  'A Local Committee guides the branches in its locality and is elected by a conference of their delegates.':
      'പ്രദേശത്തെ ബ്രാഞ്ചുകളെ നയിക്കുന്നത് ലോക്കൽ കമ്മിറ്റിയാണ്; അവയുടെ പ്രതിനിധി സമ്മേളനം ഇതിനെ തിരഞ്ഞെടുക്കുന്നു.',
  'The branch is the party’s primary unit, organised in a locality or workplace. Members meet here, take up local issues and elect their branch secretary.':
      'പ്രദേശത്തോ തൊഴിലിടത്തോ സംഘടിപ്പിക്കുന്ന പാർട്ടിയുടെ പ്രാഥമിക ഘടകമാണ് ബ്രാഞ്ച്. അംഗങ്ങൾ ഇവിടെ ചേരുന്നു, പ്രാദേശിക പ്രശ്നങ്ങൾ ഏറ്റെടുക്കുന്നു, ബ്രാഞ്ച് സെക്രട്ടറിയെ തിരഞ്ഞെടുക്കുന്നു.',
  'The communist movement in India begins':
      'ഇന്ത്യയിൽ കമ്മ്യൂണിസ്റ്റ് പ്രസ്ഥാനത്തിന്റെ തുടക്കം',
  'The undivided Communist Party of India is founded. The CPI(M) traces its heritage to it.':
      'അവിഭക്ത കമ്മ്യൂണിസ്റ്റ് പാർട്ടി ഓഫ് ഇന്ത്യ രൂപീകൃതമായി. സി.പി.ഐ(എം)-ന്റെ പാരമ്പര്യം ഇവിടെനിന്നാണ്.',
  'Kerala’s first elected government':
      'കേരളത്തിലെ ആദ്യ തിരഞ്ഞെടുക്കപ്പെട്ട സർക്കാർ',
  'Kerala elects a communist-led government under E. M. S. Namboodiripad, among the first anywhere to come to power through the ballot.':
      'ഇ.എം.എസ്. നമ്പൂതിരിപ്പാടിന്റെ നേതൃത്വത്തിൽ കേരളം കമ്മ്യൂണിസ്റ്റ് സർക്കാരിനെ തിരഞ്ഞെടുത്തു; ബാലറ്റിലൂടെ അധികാരത്തിലെത്തിയ ലോകത്തിലെ ആദ്യ കമ്മ്യൂണിസ്റ്റ് സർക്കാരുകളിലൊന്ന്.',
  'The CPI(M) is formed':
      'സി.പി.ഐ(എം) രൂപീകരണം',
  'Founded at the Seventh Congress of the Communist Party of India in Calcutta, with about 1.19 lakh members.':
      'കൽക്കട്ടയിൽ നടന്ന കമ്മ്യൂണിസ്റ്റ് പാർട്ടി ഓഫ് ഇന്ത്യയുടെ ഏഴാം കോൺഗ്രസിൽ ഏകദേശം 1.19 ലക്ഷം അംഗങ്ങളുമായി രൂപീകൃതമായി.',
  'Left Front in West Bengal':
      'പശ്ചിമ ബംഗാളിൽ ഇടതുമുന്നണി',
  'The Left Front begins 34 years of government in West Bengal.':
      'പശ്ചിമ ബംഗാളിൽ ഇടതുമുന്നണിയുടെ 34 വർഷത്തെ ഭരണം ആരംഭിച്ചു.',
  'Kerala re-elects the LDF':
      'കേരളം എൽ.ഡി.എഫിനെ വീണ്ടും തിരഞ്ഞെടുത്തു',
  'The Left Democratic Front wins a second term in a row, the first time in decades a Kerala government is re-elected.':
      'പതിറ്റാണ്ടുകൾക്കുശേഷം ആദ്യമായി ഒരു സർക്കാരിന് തുടർഭരണം; ഇടതുപക്ഷ ജനാധിപത്യ മുന്നണിക്ക് തുടർച്ചയായ രണ്ടാം വിജയം.',
  '24th Party Congress, Madurai':
      '24-ാം പാർട്ടി കോൺഗ്രസ്, മധുര',
  'The Congress elects a new Central Committee, with M. A. Baby as General Secretary.':
      'പുതിയ കേന്ദ്ര കമ്മിറ്റിയെ തിരഞ്ഞെടുത്തു; എം.എ. ബേബി ജനറൽ സെക്രട്ടറി.',
  'About the CPI(M)':
      'സി.പി.ഐ(എം)-നെക്കുറിച്ച്',
  'Party Programme':
      'പാർട്ടി പരിപാടി',
  'Party Constitution':
      'പാർട്ടി ഭരണഘടന',
  'CPI(M) Kerala website':
      'സി.പി.ഐ(എം) കേരളം വെബ്സൈറ്റ്',
  'Website':
      'വെബ്സൈറ്റ്',
  'Email':
      'ഇമെയിൽ',
  'Map':
      'മാപ്പ്',
  'Kerala':
      'കേരളം',
  // ---- Home: explore banner
  'Structure, committees, leaders and offices':
      'ഘടന, കമ്മിറ്റികൾ, നേതൃത്വം, ഓഫീസുകൾ',
  // ---- Membership form polish
  'Your application goes to the branch you choose. Someone from the branch will call you.':
      'നിങ്ങളുടെ അപേക്ഷ തിരഞ്ഞെടുക്കുന്ന ബ്രാഞ്ചിലേക്ക് പോകും. ബ്രാഞ്ചിൽ നിന്ന് ഒരാൾ നിങ്ങളെ വിളിക്കും.',
  'Your renewal goes to your branch for confirmation.':
      'നിങ്ങളുടെ പുതുക്കൽ സ്ഥിരീകരണത്തിനായി ബ്രാഞ്ചിലേക്ക് പോകും.',
  'As you would like the branch to know you':
      'ബ്രാഞ്ച് നിങ്ങളെ അറിയേണ്ടതുപോലെ',
  'The branch nearest to where you live or work':
      'നിങ്ങൾ താമസിക്കുന്നതിനോ ജോലി ചെയ്യുന്നതിനോ അടുത്തുള്ള ബ്രാഞ്ച്',
  'Confirm':
      'സ്ഥിരീകരിക്കുക',
  // ---- Branch picker
  'The one nearest to where you live or work':
      'താമസിക്കുന്നതിനോ ജോലി ചെയ്യുന്നതിനോ ഏറ്റവും അടുത്തുള്ളത്',
  'Branch, place or area':
      'ബ്രാഞ്ച്, സ്ഥലം അല്ലെങ്കിൽ ഏരിയ',
  'All districts':
      'എല്ലാ ജില്ലകളും',
  '1 branch':
      '1 ബ്രാഞ്ച്',
  'No branch found':
      'ബ്രാഞ്ച് കണ്ടെത്തിയില്ല',
  'Try the name of your area or local committee.':
      'നിങ്ങളുടെ ഏരിയയുടെയോ ലോക്കൽ കമ്മിറ്റിയുടെയോ പേര് നൽകി നോക്കൂ.',
  // ---- News tab and Kerala info
  'Press releases':
      'വാർത്താക്കുറിപ്പുകൾ',
  'Press release':
      'വാർത്താക്കുറിപ്പ്',
  'Secretary’s page':
      'സെക്രട്ടറിയുടെ പേജ്',
  'Secretary\'s page':
      'സെക്രട്ടറിയുടെ പേജ്',
  'From the State Committee, the State Secretary and the party across India.':
      'സംസ്ഥാന കമ്മിറ്റി, സംസ്ഥാന സെക്രട്ടറി, രാജ്യമാകെയുള്ള പാർട്ടി എന്നിവയിൽ നിന്ന്.',
  'From the State Secretary':
      'സംസ്ഥാന സെക്രട്ടറിയിൽ നിന്ന്',
  'State Secretary':
      'സംസ്ഥാന സെക്രട്ടറി',
  'All press releases on cpimkerala.org':
      'എല്ലാ വാർത്താക്കുറിപ്പുകളും cpimkerala.org-ൽ',
  'The Secretary’s page on cpimkerala.org':
      'സെക്രട്ടറിയുടെ പേജ് cpimkerala.org-ൽ',
  'More on cpimkerala.org':
      'കൂടുതൽ cpimkerala.org-ൽ',
  'CPI(M) State Committee':
      'സി.പി.ഐ(എം) സംസ്ഥാന കമ്മിറ്റി',
  'Photos & videos':
      'ഫോട്ടോകളും വീഡിയോകളും',
  'Photo gallery':
      'ഫോട്ടോ ഗാലറി',
  'Video gallery':
      'വീഡിയോ ഗാലറി',
  'Albums on cpimkerala.org':
      'cpimkerala.org-ലെ ആൽബങ്ങൾ',
  'Speeches and press meets':
      'പ്രസംഗങ്ങളും വാർത്താസമ്മേളനങ്ങളും',
  'Follow CPI(M) Kerala':
      'സി.പി.ഐ(എം) കേരളത്തെ പിന്തുടരൂ',
  'Read the party press':
      'പാർട്ടി പ്രസിദ്ധീകരണങ്ങൾ വായിക്കാം',
  'Daily newspaper':
      'ദിനപത്രം',
  'Weekly':
      'വാരിക',
  'Theoretical journal':
      'സൈദ്ധാന്തിക മാസിക',
  'English weekly':
      'ഇംഗ്ലീഷ് വാരിക',
  'Quarterly':
      'ത്രൈമാസിക',
  'Deshabhimani':
      'ദേശാഭിമാനി',
  'Chintha':
      'ചിന്ത',
  'Marxist Samvadam':
      'മാർക്സിസ്റ്റ് സംവാദം',
  'Roots in Kerala':
      'കേരളത്തിലെ വേരുകൾ',
  'The communist movement in Kerala grew out of the early 20th-century social reform movements led by figures such as Sree Narayana Guru and Ayyankali, the spread of modern education, and the struggle against colonial rule.':
      'ശ്രീനാരായണ ഗുരു, അയ്യങ്കാളി തുടങ്ങിയവർ നയിച്ച 20-ാം നൂറ്റാണ്ടിന്റെ തുടക്കത്തിലെ സാമൂഹിക പരിഷ്കരണ പ്രസ്ഥാനങ്ങളിൽ നിന്നും ആധുനിക വിദ്യാഭ്യാസത്തിന്റെ വ്യാപനത്തിൽ നിന്നും കൊളോണിയൽ ഭരണത്തിനെതിരായ പോരാട്ടത്തിൽ നിന്നുമാണ് കേരളത്തിലെ കമ്മ്യൂണിസ്റ്റ് പ്രസ്ഥാനം വളർന്നത്.',
  'Social reform movements':
      'സാമൂഹിക പരിഷ്കരണ പ്രസ്ഥാനങ്ങൾ',
  'Modern education':
      'ആധുനിക വിദ്യാഭ്യാസം',
  'Freedom struggle':
      'സ്വാതന്ത്ര്യസമരം',
  'Remembering our martyrs':
      'രക്തസാക്ഷികളെ ഓർക്കുന്നു',
  'Full list on cpimkerala.org':
      'പൂർണ്ണ പട്ടിക cpimkerala.org-ൽ',
  // ---- Leadership, documents and albums
  'Who leads the party in Kerala, and how to reach your district office.':
      'കേരളത്തിൽ പാർട്ടിയെ നയിക്കുന്നവർ, നിങ്ങളുടെ ജില്ലാ ഓഫീസുമായി ബന്ധപ്പെടാനുള്ള വഴി.',
  'District secretaries':
      'ജില്ലാ സെക്രട്ടറിമാർ',
  'State Secretariat':
      'സംസ്ഥാന സെക്രട്ടേറിയറ്റ്',
  'Polit Bureau':
      'പൊളിറ്റ് ബ്യൂറോ',
  'Control Commission':
      'കൺട്രോൾ കമ്മീഷൻ',
  'Leadership on cpimkerala.org':
      'cpimkerala.org-ൽ നേതൃത്വം',
  'In public office':
      'പൊതുപദവിയിൽ',
  'Manifesto':
      'പ്രകടനപത്രിക',
  'Progress report':
      'പുരോഗതി റിപ്പോർട്ട്',
  'Resolution':
      'പ്രമേയം',
  'Vision':
      'കാഴ്ചപ്പാട്',
  'Election':
      'തിരഞ്ഞെടുപ്പ്',
  'Party documents':
      'പാർട്ടി രേഖകൾ',
  'All documents on cpimkerala.org':
      'എല്ലാ രേഖകളും cpimkerala.org-ൽ',
  'Find your district office':
      'നിങ്ങളുടെ ജില്ലാ ഓഫീസ് കണ്ടെത്തുക',
  '14 district secretaries, office addresses and phone numbers':
      '14 ജില്ലാ സെക്രട്ടറിമാർ, ഓഫീസ് വിലാസങ്ങൾ, ഫോൺ നമ്പറുകൾ',
  'Recent albums':
      'സമീപകാല ആൽബങ്ങൾ',
  // ---- Leader profiles and photos
  'State Control Commission':
      'സംസ്ഥാന കൺട്രോൾ കമ്മീഷൻ',
  'Polit Bureau member':
      'പൊളിറ്റ് ബ്യൂറോ അംഗം',
  'Central Committee member':
      'കേന്ദ്ര കമ്മിറ്റി അംഗം',
  'Secretariat member':
      'സെക്രട്ടേറിയറ്റ് അംഗം',
  'Commission member':
      'കമ്മീഷൻ അംഗം',
  'Member':
      'അംഗം',
  'Facebook':
      'ഫേസ്ബുക്ക്',
  'X (Twitter)':
      'എക്സ് (ട്വിറ്റർ)',
  'Change official photo':
      'ഔദ്യോഗിക ഫോട്ടോ മാറ്റുക',
  'Add official photo':
      'ഔദ്യോഗിക ഫോട്ടോ ചേർക്കുക',
  'Use a photo the party has the right to publish. It shows everywhere this leader appears.':
      'പ്രസിദ്ധീകരിക്കാൻ പാർട്ടിക്ക് അവകാശമുള്ള ഫോട്ടോ ഉപയോഗിക്കുക. ഈ നേതാവ് കാണിക്കുന്ന എല്ലായിടത്തും ഇത് വരും.',
  'Photo updated.':
      'ഫോട്ടോ മാറ്റി.',
  'Could not save the photo. Please try again.':
      'ഫോട്ടോ സേവ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
  // ---- District identities
  'The capital':
      'തലസ്ഥാനം',
  'Cashew & coast':
      'കശുവണ്ടിയും കടലോരവും',
  'Rivers & forests':
      'പുഴകളും കാടുകളും',
  'Backwaters':
      'കായൽനാട്',
  'Letters & latex':
      'അക്ഷരവും റബ്ബറും',
  'High ranges':
      'ഹൈറേഞ്ച്',
  'Port city':
      'തുറമുഖ നഗരം',
  'Cultural capital':
      'സാംസ്കാരിക തലസ്ഥാനം',
  'Rice bowl':
      'നെല്ലറ',
  'Football heartland':
      'ഫുട്ബോളിന്റെ നാട്',
  'Malabar coast':
      'മലബാർ തീരം',
  'Coffee hills':
      'കാപ്പിമലകൾ',
  'Looms & Theyyam':
      'തറിയും തെയ്യവും',
  'Forts & coast':
      'കോട്ടകളും കടലോരവും',
  'Call the district office':
      'ജില്ലാ ഓഫീസിലേക്ക് വിളിക്കുക',
  // ---- District tiles
  '1 area':
      '1 ഏരിയ',
  // ---- Kerala map
  'EXPLORE BY DISTRICT':
      'ജില്ല തിരിച്ച് അറിയാം',
  'district committees':
      'ജില്ലാ കമ്മിറ്റികൾ',
  'Tap a district on the map to meet its secretary and reach the office.':
      'സെക്രട്ടറിയെ അറിയാനും ഓഫീസുമായി ബന്ധപ്പെടാനും മാപ്പിൽ ഒരു ജില്ലയിൽ അമർത്തുക.',
  'Tap the map':
      'മാപ്പിൽ അമർത്തുക',
  'Map: DataMeet (CC BY 2.5)':
      'മാപ്പ്: DataMeet (CC BY 2.5)',
  'District Secretary':
      'ജില്ലാ സെക്രട്ടറി',
  // ---- Public forms: issue, volunteer, donate
  'Roads':
      'റോഡുകൾ',
  'Drinking water':
      'കുടിവെള്ളം',
  'Electricity':
      'വൈദ്യുതി',
  'Ration':
      'റേഷൻ',
  'Pension':
      'പെൻഷൻ',
  'Health':
      'ആരോഗ്യം',
  'Waste':
      'മാലിന്യം',
  'Tell us what needs fixing':
      'പരിഹരിക്കേണ്ടത് ഞങ്ങളോട് പറയൂ',
  'Roads, water, ration, pensions or anything else in your area. Your local branch will follow up.':
      'റോഡ്, വെള്ളം, റേഷൻ, പെൻഷൻ അല്ലെങ്കിൽ നിങ്ങളുടെ പ്രദേശത്തെ മറ്റെന്തും. നിങ്ങളുടെ ബ്രാഞ്ച് തുടർനടപടി എടുക്കും.',
  'What is it about?':
      'എന്തിനെക്കുറിച്ചാണ്?',
  'Pick the closest one':
      'ഏറ്റവും അടുത്തത് തിരഞ്ഞെടുക്കുക',
  'Pick what the issue is about':
      'പ്രശ്നം എന്തിനെക്കുറിച്ചാണെന്ന് തിരഞ്ഞെടുക്കുക',
  'Describe the problem':
      'പ്രശ്നം വിവരിക്കുക',
  'What is wrong, since when, and who it affects':
      'എന്താണ് പ്രശ്നം, എന്നുമുതൽ, ആരെയൊക്കെ ബാധിക്കുന്നു',
  'e.g. No piped water in ward 7 for two weeks':
      'ഉദാ: വാർഡ് 7-ൽ രണ്ടാഴ്ചയായി പൈപ്പ് വെള്ളമില്ല',
  'Where exactly? (optional)':
      'കൃത്യമായി എവിടെ? (നിർബന്ധമില്ല)',
  'Landmark, ward or house name':
      'അടയാളം, വാർഡ് അല്ലെങ്കിൽ വീട്ടുപേര്',
  'Your area':
      'നിങ്ങളുടെ പ്രദേശം',
  'The report goes to this branch':
      'റിപ്പോർട്ട് ഈ ബ്രാഞ്ചിലേക്ക് പോകും',
  'Your contact':
      'നിങ്ങളുടെ ബന്ധപ്പെടൽ വിവരം',
  'So a party worker can call you back':
      'പാർട്ടി പ്രവർത്തകന് തിരികെ വിളിക്കാൻ',
  'I agree that my name and number are shared with the branch, only to follow up on this issue.':
      'ഈ പ്രശ്നത്തിന്റെ തുടർനടപടിക്കു മാത്രമായി എന്റെ പേരും നമ്പറും ബ്രാഞ്ചുമായി പങ്കിടുന്നതിന് ഞാൻ സമ്മതിക്കുന്നു.',
  'Issue sent':
      'പ്രശ്നം അയച്ചു',
  'What happens next':
      'ഇനി എന്ത് സംഭവിക്കും',
  'The branch secretary reads your report.':
      'ബ്രാഞ്ച് സെക്രട്ടറി നിങ്ങളുടെ റിപ്പോർട്ട് വായിക്കും.',
  'A party worker calls you to understand the problem.':
      'പ്രശ്നം മനസ്സിലാക്കാൻ ഒരു പാർട്ടി പ്രവർത്തകൻ നിങ്ങളെ വിളിക്കും.',
  'The branch takes it up with the panchayat, municipality or the office concerned.':
      'ബ്രാഞ്ച് ഇത് പഞ്ചായത്ത്, മുനിസിപ്പാലിറ്റി അല്ലെങ്കിൽ ബന്ധപ്പെട്ട ഓഫീസിൽ ഉന്നയിക്കും.',
  'Give your time to your community':
      'നിങ്ങളുടെ സമയം സമൂഹത്തിനായി നൽകൂ',
  'You don’t need to be a party member to volunteer. Your offer goes to the branch you choose.':
      'സന്നദ്ധസേവനത്തിന് പാർട്ടി അംഗമാകേണ്ടതില്ല. നിങ്ങൾ തിരഞ്ഞെടുക്കുന്ന ബ്രാഞ്ചിലേക്ക് നിങ്ങളുടെ താൽപ്പര്യം പോകും.',
  'Pick all that apply':
      'ബാധകമായവയെല്ലാം തിരഞ്ഞെടുക്കുക',
  'The branch secretary sees your offer.':
      'ബ്രാഞ്ച് സെക്രട്ടറി നിങ്ങളുടെ താൽപ്പര്യം കാണും.',
  'They call you to talk about what you would like to do.':
      'നിങ്ങൾ എന്തു ചെയ്യാൻ ആഗ്രഹിക്കുന്നു എന്ന് സംസാരിക്കാൻ അവർ വിളിക്കും.',
  'You are added to the next programme or relief work that needs you.':
      'നിങ്ങളെ ആവശ്യമുള്ള അടുത്ത പരിപാടിയിലോ ദുരിതാശ്വാസ പ്രവർത്തനത്തിലോ ഉൾപ്പെടുത്തും.',
  'Day-to-day work':
      'ദൈനംദിന പ്രവർത്തനം',
  'Floods & disasters':
      'പ്രളയവും ദുരന്തങ്ങളും',
  'GPay, PhonePe, Paytm':
      'GPay, PhonePe, Paytm',
  'Debit or credit':
      'ഡെബിറ്റ് അല്ലെങ്കിൽ ക്രെഡിറ്റ്',
  'All major banks':
      'എല്ലാ പ്രധാന ബാങ്കുകളും',
  'For your receipt':
      'നിങ്ങളുടെ രസീതിനായി',
  'PAN':
      'പാൻ',
  'Address':
      'വിലാസം',
  'to the party fund':
      'പാർട്ടി ഫണ്ടിലേക്ക്',
  'to the relief fund':
      'ദുരിതാശ്വാസ ഫണ്ടിലേക്ക്',
  'to the election fund':
      'തിരഞ്ഞെടുപ്പ് ഫണ്ടിലേക്ക്',
  'PAN is needed for contributions above ₹20,000':
      '₹20,000-ന് മുകളിലുള്ള സംഭാവനകൾക്ക് പാൻ ആവശ്യമാണ്',
  'Address is needed for contributions above ₹20,000':
      '₹20,000-ന് മുകളിലുള്ള സംഭാവനകൾക്ക് വിലാസം ആവശ്യമാണ്',
  'Check the email address':
      'ഇമെയിൽ വിലാസം പരിശോധിക്കുക',
  'Contributions above ₹20,000 are reported to the Election Commission with your name and address, so we need your PAN and address below.':
      '₹20,000-ന് മുകളിലുള്ള സംഭാവനകൾ നിങ്ങളുടെ പേരും വിലാസവും സഹിതം തിരഞ്ഞെടുപ്പ് കമ്മീഷനെ അറിയിക്കണം, അതിനാൽ താഴെ പാനും വിലാസവും വേണം.',
  'With your PAN on the receipt you can claim a tax deduction under Section 80GGC (old tax regime only).':
      'രസീതിൽ പാൻ ഉണ്ടെങ്കിൽ സെക്ഷൻ 80GGC പ്രകാരം നികുതിയിളവ് അവകാശപ്പെടാം (പഴയ നികുതി സമ്പ്രദായത്തിൽ മാത്രം).',
  'No cash: every contribution goes through a bank':
      'പണമായി സ്വീകരിക്കില്ല: എല്ലാ സംഭാവനയും ബാങ്ക് വഴി',
  'Review your contribution':
      'നിങ്ങളുടെ സംഭാവന പരിശോധിക്കുക',
  'Receipt to':
      'രസീത് അയയ്ക്കുന്നത്',
  'Name':
      'പേര്',
  'Online payment is not connected yet, so no money is taken. Once the party’s payment gateway is set up, this step opens your payment app and then shows your receipt.':
      'ഓൺലൈൻ പേയ്മെന്റ് ഇതുവരെ ബന്ധിപ്പിച്ചിട്ടില്ല, അതിനാൽ പണം എടുക്കുന്നില്ല. പാർട്ടിയുടെ പേയ്മെന്റ് സംവിധാനം സജ്ജമായാൽ ഈ ഘട്ടം നിങ്ങളുടെ പേയ്മെന്റ് ആപ്പ് തുറക്കുകയും തുടർന്ന് രസീത് കാണിക്കുകയും ചെയ്യും.',
  'Bank & UPI only':
      'ബാങ്കും UPI-യും മാത്രം',
  'Indian citizens':
      'ഇന്ത്യൻ പൗരന്മാർ',
  'Tax benefit (80GGC)':
      'നികുതിയിളവ് (80GGC)',
  // ---- Issue category
  'Water':
      'വെള്ളം',
  // ---- Member records: add, edit, transfer, status, positions
  'Saving…':
      'സേവ് ചെയ്യുന്നു…',
  'Add a member':
      'അംഗത്തെ ചേർക്കുക',
  'Edit details':
      'വിവരങ്ങൾ തിരുത്തുക',
  'Put a party member on the rolls of a branch':
      'ഒരു പാർട്ടി അംഗത്തെ ബ്രാഞ്ചിന്റെ പട്ടികയിൽ ചേർക്കുക',
  'Membership no. (optional)':
      'അംഗത്വ നമ്പർ (നിർബന്ധമില്ല)',
  'Choose the branch':
      'ബ്രാഞ്ച് തിരഞ്ഞെടുക്കുക',
  'The member can sign in to the app with this mobile number.':
      'ഈ മൊബൈൽ നമ്പർ ഉപയോഗിച്ച് അംഗത്തിന് ആപ്പിൽ ലോഗിൻ ചെയ്യാം.',
  'Add member':
      'അംഗത്തെ ചേർക്കുക',
  'Enter the member’s name':
      'അംഗത്തിന്റെ പേര് നൽകുക',
  'Enter a year like 2018':
      '2018 പോലെ ഒരു വർഷം നൽകുക',
  'Details saved.':
      'വിവരങ്ങൾ സേവ് ചെയ്തു.',
  'Transfer':
      'മാറ്റുക',
  'Membership status':
      'അംഗത്വ നില',
  'A member in good standing.':
      'സജീവ അംഗം.',
  'Did not renew. Leaves every committee; can rejoin later.':
      'പുതുക്കിയില്ല. എല്ലാ കമ്മിറ്റികളിൽ നിന്നും ഒഴിവാകും; പിന്നീട് വീണ്ടും ചേരാം.',
  'Passed away. The record is kept.':
      'അന്തരിച്ചു. രേഖ സൂക്ഷിക്കും.',
  'Removed from the party by a decision. The record is kept.':
      'തീരുമാനപ്രകാരം പാർട്ടിയിൽ നിന്ന് നീക്കി. രേഖ സൂക്ഷിക്കും.',
  'Active':
      'സജീവം',
  'Lapsed':
      'പുതുക്കാത്തത്',
  'Deceased':
      'അന്തരിച്ചു',
  'Removed':
      'നീക്കി',
  'Note (optional)':
      'കുറിപ്പ് (നിർബന്ധമില്ല)',
  'e.g. Did not renew for 2026':
      'ഉദാ: 2026-ൽ പുതുക്കിയില്ല',
  'They will be taken off every committee, including their branch.':
      'ബ്രാഞ്ച് ഉൾപ്പെടെ എല്ലാ കമ്മിറ്റികളിൽ നിന്നും ഒഴിവാക്കും.',
  'Save status':
      'നില സേവ് ചെയ്യുക',
  'The current secretary stays on as a member':
      'ഇപ്പോഴത്തെ സെക്രട്ടറി അംഗമായി തുടരും',
  'Save position':
      'സ്ഥാനം സേവ് ചെയ്യുക',
  'Members whose branch is in this area':
      'ഈ പ്രദേശത്തെ ബ്രാഞ്ചുകളിലെ അംഗങ്ങൾ',
  'Search by name or number':
      'പേരോ നമ്പറോ ഉപയോഗിച്ച് തിരയുക',
  'Add to committee':
      'കമ്മിറ്റിയിൽ ചേർക്കുക',
  'Membership no.':
      'അംഗത്വ നമ്പർ',
  'Keep the record':
      'രേഖ പുതുക്കുക',
  'Name, mobile, occupation, membership no.':
      'പേര്, മൊബൈൽ, തൊഴിൽ, അംഗത്വ നമ്പർ',
  'Transfer to another branch':
      'മറ്റൊരു ബ്രാഞ്ചിലേക്ക് മാറ്റുക',
  'Number copied.':
      'നമ്പർ പകർത്തി.',
  'Not on this committee':
      'ഈ കമ്മിറ്റിയിൽ ഇല്ല',
  'Could not open WhatsApp on this phone.':
      'ഈ ഫോണിൽ WhatsApp തുറക്കാനായില്ല.',
  'This device cannot make calls.':
      'ഈ ഉപകരണത്തിൽ നിന്ന് വിളിക്കാനാവില്ല.',
  'This device cannot send messages.':
      'ഈ ഉപകരണത്തിൽ നിന്ന് സന്ദേശം അയയ്ക്കാനാവില്ല.',
  'Office-bearers':
      'ഭാരവാഹികൾ',
  'Former members':
      'മുൻ അംഗങ്ങൾ',
  'No one is on the rolls here yet.':
      'ഇവിടെ ഇതുവരെ ആരും പട്ടികയിൽ ഇല്ല.',
  'They will be added to the rolls of the branch they applied to.':
      'അപേക്ഷിച്ച ബ്രാഞ്ചിന്റെ പട്ടികയിൽ അവരെ ചേർക്കും.',
  'You can only make changes in your own area.':
      'നിങ്ങളുടെ പ്രദേശത്തിനുള്ളിൽ മാത്രമേ മാറ്റങ്ങൾ വരുത്താനാകൂ.',
  'Choose a branch.':
      'ഒരു ബ്രാഞ്ച് തിരഞ്ഞെടുക്കുക.',
  'Enter the member\'s name.':
      'അംഗത്തിന്റെ പേര് നൽകുക.',
  'Enter a 10-digit mobile number.':
      '10 അക്ക മൊബൈൽ നമ്പർ നൽകുക.',
  'A member with this mobile number is already on the rolls.':
      'ഈ മൊബൈൽ നമ്പറുള്ള ഒരു അംഗം ഇതിനകം പട്ടികയിലുണ്ട്.',
  'This membership number is already in use.':
      'ഈ അംഗത്വ നമ്പർ ഇതിനകം ഉപയോഗത്തിലുണ്ട്.',
  'You can only change members in your own area.':
      'നിങ്ങളുടെ പ്രദേശത്തെ അംഗങ്ങളെ മാത്രമേ മാറ്റാനാകൂ.',
  'Another member already has this mobile number.':
      'മറ്റൊരു അംഗത്തിന് ഇതിനകം ഈ മൊബൈൽ നമ്പറുണ്ട്.',
  'You can only transfer members in your own area.':
      'നിങ്ങളുടെ പ്രദേശത്തെ അംഗങ്ങളെ മാത്രമേ മാറ്റാനാകൂ.',
  'The member is already in this branch.':
      'അംഗം ഇതിനകം ഈ ബ്രാഞ്ചിലാണ്.',
  'You cannot change your own membership status.':
      'സ്വന്തം അംഗത്വ നില മാറ്റാനാവില്ല.',
  'Only active members can hold a position.':
      'സജീവ അംഗങ്ങൾക്ക് മാത്രമേ സ്ഥാനം വഹിക്കാനാകൂ.',
  'The committee above records a change of secretary here.':
      'ഇവിടത്തെ സെക്രട്ടറി മാറ്റം മേൽക്കമ്മിറ്റിയാണ് രേഖപ്പെടുത്തുന്നത്.',
  'This is the member\'s own branch. Transfer them or change their status instead.':
      'ഇത് അംഗത്തിന്റെ സ്വന്തം ബ്രാഞ്ചാണ്. പകരം മാറ്റുകയോ നില മാറ്റുകയോ ചെയ്യുക.',
  'Application not found.':
      'അപേക്ഷ കണ്ടെത്തിയില്ല.',
  'This application has already been decided.':
      'ഈ അപേക്ഷയിൽ ഇതിനകം തീരുമാനമെടുത്തു.',
  'Could not save. Please try again.':
      'സേവ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
  'Could not save. Check your connection and try again.':
      'സേവ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  // ---- State circulars
  'Reply by tomorrow':
      'നാളെക്കകം മറുപടി',
  'Reply by today':
      'ഇന്നു തന്നെ മറുപടി',
  'Overdue by 1 day':
      'ഒരു ദിവസം വൈകി',
  'Opened':
      'തുറന്നു',
  'Not opened':
      'തുറന്നിട്ടില്ല',
  'To answer':
      'മറുപടി നൽകാനുള്ളവ',
  'Answered':
      'മറുപടി നൽകിയവ',
  'Closed':
      'അവസാനിച്ചവ',
  'Issued this year':
      'ഈ വർഷം അയച്ചവ',
  'Replied (open)':
      'മറുപടി ലഭിച്ചവ (തുറന്നവ)',
  'Overdue replies':
      'വൈകിയ മറുപടികൾ',
  'From the State Committee to every committee secretary.':
      'സംസ്ഥാന കമ്മിറ്റിയിൽ നിന്ന് എല്ലാ കമ്മിറ്റി സെക്രട്ടറിമാർക്കും.',
  'All caught up. Nothing waiting for your reply.':
      'എല്ലാം പൂർത്തിയായി. മറുപടി നൽകാൻ ഒന്നും ബാക്കിയില്ല.',
  'No circulars yet. Write the first one above.':
      'ഇതുവരെ സർക്കുലറുകളില്ല. ആദ്യത്തേത് മുകളിൽ എഴുതുക.',
  'STATE OFFICE':
      'സംസ്ഥാന ഓഫീസ്',
  'KERALA STATE COMMITTEE':
      'കേരള സംസ്ഥാന കമ്മിറ്റി',
  'Write a circular':
      'സർക്കുലർ എഴുതുക',
  'Give the circular a subject':
      'സർക്കുലറിന് ഒരു വിഷയം നൽകുക',
  'Write the circular (at least a sentence or two)':
      'സർക്കുലർ എഴുതുക (കുറഞ്ഞത് ഒന്നോ രണ്ടോ വാക്യം)',
  'Choose who receives it':
      'ആർക്കൊക്കെ ലഭിക്കണമെന്ന് തിരഞ്ഞെടുക്കുക',
  'Say briefly what you changed':
      'എന്ത് മാറ്റി എന്ന് ചുരുക്കി എഴുതുക',
  'Send this circular?':
      'ഈ സർക്കുലർ അയയ്ക്കണോ?',
  '3 days':
      '3 ദിവസം',
  '1 week':
      '1 ആഴ്ച',
  '2 weeks':
      '2 ആഴ്ച',
  '1 month':
      '1 മാസം',
  'Edit circular':
      'സർക്കുലർ തിരുത്തുക',
  'New circular':
      'പുതിയ സർക്കുലർ',
  'From the State Committee':
      'സംസ്ഥാന കമ്മിറ്റിയിൽ നിന്ന്',
  'Committees see the new text straight away. The earlier version stays in the history.':
      'കമ്മിറ്റികൾക്ക് പുതിയ വാചകം ഉടൻ കാണാം. പഴയ പതിപ്പ് ചരിത്രത്തിൽ സൂക്ഷിക്കും.',
  'Goes to the secretary of every committee you choose. You can edit it later; every version is kept.':
      'നിങ്ങൾ തിരഞ്ഞെടുക്കുന്ന ഓരോ കമ്മിറ്റിയുടെയും സെക്രട്ടറിക്ക് ലഭിക്കും. പിന്നീട് തിരുത്താം; എല്ലാ പതിപ്പുകളും സൂക്ഷിക്കും.',
  'Kind of circular':
      'സർക്കുലറിന്റെ തരം',
  'The circular':
      'സർക്കുലർ',
  'e.g. Membership renewal drive 2027':
      'ഉദാ: അംഗത്വം പുതുക്കൽ 2027',
  'Text of the circular':
      'സർക്കുലറിന്റെ വാചകം',
  'What each committee must do, by when, and how to report back.':
      'ഓരോ കമ്മിറ്റിയും എന്ത് ചെയ്യണം, എപ്പോഴേക്ക്, എങ്ങനെ റിപ്പോർട്ട് ചെയ്യണം.',
  'Committees acknowledge or report action by this date':
      'ഈ തീയതിക്കകം കമ്മിറ്റികൾ കൈപ്പറ്റൽ അറിയിക്കുകയോ നടപടി റിപ്പോർട്ട് ചെയ്യുകയോ വേണം',
  'Pick a date':
      'തീയതി തിരഞ്ഞെടുക്കുക',
  'Mark as urgent':
      'അടിയന്തരമായി അടയാളപ്പെടുത്തുക',
  'Shown first and in red to every secretary':
      'എല്ലാ സെക്രട്ടറിമാർക്കും ആദ്യം, ചുവപ്പിൽ കാണിക്കും',
  'Send to':
      'അയയ്ക്കേണ്ടത്',
  'The secretary of each committee replies for it':
      'ഓരോ കമ്മിറ്റിക്കും വേണ്ടി അതിന്റെ സെക്രട്ടറി മറുപടി നൽകും',
  'Choose at least one level.':
      'കുറഞ്ഞത് ഒരു തലം തിരഞ്ഞെടുക്കുക.',
  'What changed?':
      'എന്താണ് മാറ്റിയത്?',
  'Shown to every committee with the new version':
      'പുതിയ പതിപ്പിനൊപ്പം എല്ലാ കമ്മിറ്റികൾക്കും കാണിക്കും',
  'Change note':
      'മാറ്റത്തെക്കുറിച്ചുള്ള കുറിപ്പ്',
  'e.g. Extended the deadline by a week':
      'ഉദാ: അവസാന തീയതി ഒരാഴ്ച നീട്ടി',
  'Circular':
      'സർക്കുലർ',
  'Responses':
      'മറുപടികൾ',
  'History':
      'ചരിത്രം',
  'Comrades,':
      'സഖാക്കളേ,',
  'With comradely greetings,':
      'അഭിവാദ്യങ്ങളോടെ,',
  'Find a committee':
      'കമ്മിറ്റി തിരയുക',
  'No committees in this list.':
      'ഈ പട്ടികയിൽ കമ്മിറ്റികളില്ല.',
  'Call the secretary':
      'സെക്രട്ടറിയെ വിളിക്കുക',
  'Could not load the history. Check your connection.':
      'ചരിത്രം ലോഡ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിക്കുക.',
  'Everything':
      'എല്ലാം',
  'Issued & edits':
      'അയച്ചതും തിരുത്തലുകളും',
  'Edited':
      'തിരുത്തി',
  'Report action taken':
      'സ്വീകരിച്ച നടപടി റിപ്പോർട്ട് ചെയ്യുക',
  'Change the note':
      'കുറിപ്പ് മാറ്റുക',
  'Withdraw the reply':
      'മറുപടി പിൻവലിക്കുക',
  'Reported as acted on.':
      'നടപടി സ്വീകരിച്ചതായി റിപ്പോർട്ട് ചെയ്തു.',
  'Reply withdrawn.':
      'മറുപടി പിൻവലിച്ചു.',
  'Optional: e.g. Will discuss at the committee meeting on Friday':
      'ഐച്ഛികം: ഉദാ: വെള്ളിയാഴ്ചത്തെ കമ്മിറ്റി യോഗത്തിൽ ചർച്ച ചെയ്യും',
  'What did your committee do? e.g. Held the camp in all 12 branches':
      'നിങ്ങളുടെ കമ്മിറ്റി എന്ത് ചെയ്തു? ഉദാ: 12 ബ്രാഞ്ചുകളിലും ക്യാമ്പ് നടത്തി',
  'Send report':
      'റിപ്പോർട്ട് അയയ്ക്കുക',
  'Optional: why':
      'ഐച്ഛികം: കാരണം',
  'Withdraw':
      'പിൻവലിക്കുക',
  'Note to the State office':
      'സംസ്ഥാന ഓഫീസിനുള്ള കുറിപ്പ്',
  'Your reply is recorded in the circular’s history with your name and the time.':
      'നിങ്ങളുടെ മറുപടി പേരും സമയവും സഹിതം സർക്കുലറിന്റെ ചരിത്രത്തിൽ രേഖപ്പെടുത്തും.',
  'Meetings ahead':
      'വരാനിരിക്കുന്ന യോഗങ്ങൾ',
  'Past reply date':
      'മറുപടി തീയതി കഴിഞ്ഞവ',
  'Directive':
      'നിർദ്ദേശം',
  'Instructions to carry out':
      'നടപ്പാക്കേണ്ട നിർദ്ദേശങ്ങൾ',
  'A drive or protest to organise':
      'ക്യാമ്പയിൻ, പ്രക്ഷോഭം',
  'An event or meeting to hold':
      'പരിപാടി, യോഗം',
  'Information':
      'അറിയിപ്പ്',
  'For the committee to know':
      'കമ്മിറ്റിയുടെ അറിവിലേക്ക്',
  // ---- Circulars one way (seen, due by)
  'Due tomorrow':
      'നാളെ വരെ',
  'Due today':
      'ഇന്ന് വരെ',
  'Seen':
      'കണ്ടു',
  'Not seen yet':
      'ഇതുവരെ കണ്ടിട്ടില്ല',
  'Seen by':
      'കണ്ടവർ',
  'Current':
      'നിലവിലുള്ളവ',
  'Past':
      'കഴിഞ്ഞവ',
  'Seen (current)':
      'കണ്ടത് (നിലവിലുള്ളവ)',
  'All caught up. You have read every circular.':
      'എല്ലാം വായിച്ചു. എല്ലാ സർക്കുലറുകളും നിങ്ങൾ വായിച്ചു.',
  'Due by':
      'പൂർത്തിയാക്കേണ്ട തീയതി',
  'When committees should have carried it out':
      'കമ്മിറ്റികൾ ഇത് നടപ്പാക്കേണ്ട തീയതി',
  'The secretary of each committee receives it':
      'ഓരോ കമ്മിറ്റിയുടെയും സെക്രട്ടറിക്ക് ലഭിക്കും',
  'New circulars':
      'പുതിയ സർക്കുലറുകൾ',
  'Current circulars':
      'നിലവിലുള്ള സർക്കുലറുകൾ',
  'Circulars read':
      'വായിച്ച സർക്കുലറുകൾ',
  'Health combines meeting decisions carried out, circulars read and tasks done on time.':
      'നടപ്പാക്കിയ യോഗ തീരുമാനങ്ങൾ, വായിച്ച സർക്കുലറുകൾ, സമയത്ത് തീർത്ത ചുമതലകൾ എന്നിവ ചേർന്നതാണ് ആരോഗ്യ സൂചിക.',
  // ---- Circular history
  'State office':
      'സംസ്ഥാന ഓഫീസ്',
  // ---- Official committee counts
  'Circular sent.':
      'സർക്കുലർ അയച്ചു.',
  'Committee numbers as reported at the 24th State Conference, Kollam, March 2025.':
      'കമ്മിറ്റികളുടെ എണ്ണം: 2025 മാർച്ചിൽ കൊല്ലത്ത് നടന്ന 24-ാം സംസ്ഥാന സമ്മേളനത്തിലെ കണക്ക്.',
  // ---- Circular compose redesign
  'Who receives it':
      'ആർക്കൊക്കെ ലഭിക്കും',
  'The secretary of each committee gets it in the app':
      'ഓരോ കമ്മിറ്റിയുടെയും സെക്രട്ടറിക്ക് ആപ്പിൽ ലഭിക്കും',
  'Clear all':
      'എല്ലാം ഒഴിവാക്കുക',
  'Select every level':
      'എല്ലാ തലങ്ങളും തിരഞ്ഞെടുക്കുക',
  'committee secretaries':
      'കമ്മിറ്റി സെക്രട്ടറിമാർ',
  'Write it':
      'എഴുതുക',
  'Complete by':
      'പൂർത്തിയാക്കേണ്ട തീയതി',
  'What each committee must do, by when, and anything they should know.':
      'ഓരോ കമ്മിറ്റിയും എന്ത് ചെയ്യണം, എപ്പോഴേക്ക്, അറിയേണ്ട മറ്റു കാര്യങ്ങൾ.',
  'Committees see this note with the new version':
      'പുതിയ പതിപ്പിനൊപ്പം കമ്മിറ്റികൾ ഈ കുറിപ്പ് കാണും',
  'e.g. Extended the due date by a week':
      'ഉദാ: അവസാന തീയതി ഒരാഴ്ച നീട്ടി',
  'Committees see the new text as soon as you save. The earlier version stays in the history.':
      'സേവ് ചെയ്താലുടൻ കമ്മിറ്റികൾക്ക് പുതിയ വാചകം കാണാം. പഴയ പതിപ്പ് ചരിത്രത്തിൽ സൂക്ഷിക്കും.',
  'One circular goes to every committee secretary you choose. Opening it marks it seen; nobody needs to reply.':
      'നിങ്ങൾ തിരഞ്ഞെടുക്കുന്ന എല്ലാ കമ്മിറ്റി സെക്രട്ടറിമാർക്കും സർക്കുലർ ലഭിക്കും. തുറക്കുമ്പോൾ കണ്ടതായി രേഖപ്പെടുത്തും; മറുപടി ആവശ്യമില്ല.',
  'Review and send': 'നോക്കി അയയ്ക്കാം',
  'Review changes':
      'മാറ്റങ്ങൾ പരിശോധിക്കുക',
  'Check before sending':
      'അയയ്ക്കുന്നതിന് മുമ്പ് പരിശോധിക്കുക',
  'This is how secretaries will see it.':
      'സെക്രട്ടറിമാർ ഇങ്ങനെയാണ് ഇത് കാണുക.',
  'Save these changes?':
      'ഈ മാറ്റങ്ങൾ സേവ് ചെയ്യണോ?',
  'Committees see the new version straight away.':
      'കമ്മിറ്റികൾക്ക് പുതിയ പതിപ്പ് ഉടൻ കാണാം.',
  'Keep editing':
      'തിരുത്തൽ തുടരുക',
  'Send now':
      'ഇപ്പോൾ അയയ്ക്കുക',
  // ---- Circular stats
  'Seen so far':
      'ഇതുവരെ കണ്ടത്',
  'Committees yet to see':
      'ഇനിയും കാണാത്ത കമ്മിറ്റികൾ',
  // ---- Circular drafts, attachments, search, sharing, alerts
  'NEW CIRCULAR':
      'പുതിയ സർക്കുലർ',
  'Could not open the file. Check your connection.':
      'ഫയൽ തുറക്കാനായില്ല. കണക്ഷൻ പരിശോധിക്കുക.',
  'Uploading…':
      'അപ്‌ലോഡ് ചെയ്യുന്നു…',
  'Share':
      'ഷെയർ',
  'Share this circular':
      'ഈ സർക്കുലർ ഷെയർ ചെയ്യുക',
  'Sends the text. Attached files stay in the app.':
      'വാചകം മാത്രം അയയ്ക്കും. ഫയലുകൾ ആപ്പിൽ തന്നെ.',
  'WhatsApp':
      'വാട്സ്ആപ്പ്',
  'Choose a chat or group':
      'ചാറ്റോ ഗ്രൂപ്പോ തിരഞ്ഞെടുക്കുക',
  'Other apps':
      'മറ്റ് ആപ്പുകൾ',
  'Messages, email, Telegram…':
      'മെസേജ്, ഇമെയിൽ, ടെലഗ്രാം…',
  'Circular text copied.':
      'സർക്കുലറിന്റെ വാചകം പകർത്തി.',
  'WhatsApp is not installed on this phone.':
      'ഈ ഫോണിൽ വാട്സ്ആപ്പ് ഇല്ല.',
  'Draft':
      'ഡ്രാഫ്റ്റ്',
  'Save draft':
      'ഡ്രാഫ്റ്റ് സേവ് ചെയ്യുക',
  'Saved':
      'സേവ് ചെയ്തു',
  'Draft saved. Find it under Drafts on the Circulars screen.':
      'ഡ്രാഫ്റ്റ് സേവ് ചെയ്തു. സർക്കുലറുകൾ സ്ക്രീനിലെ ഡ്രാഫ്റ്റുകളിൽ കാണാം.',
  'Discard your changes?':
      'മാറ്റങ്ങൾ ഉപേക്ഷിക്കണോ?',
  'The circular stays as it was.':
      'സർക്കുലർ പഴയതുപോലെ തുടരും.',
  'Save as a draft?':
      'ഡ്രാഫ്റ്റായി സേവ് ചെയ്യണോ?',
  'You can finish and send it later from the Circulars screen.':
      'പിന്നീട് സർക്കുലറുകൾ സ്ക്രീനിൽ നിന്ന് പൂർത്തിയാക്കി അയയ്ക്കാം.',
  'Attach at most 5 files.':
      'പരമാവധി 5 ഫയലുകൾ ചേർക്കാം.',
  'That file is larger than 10 MB.':
      'ആ ഫയൽ 10 MB-യിൽ കൂടുതലാണ്.',
  'Wait for the files to finish uploading.':
      'ഫയലുകൾ അപ്‌ലോഡ് ആകുന്നതുവരെ കാത്തിരിക്കുക.',
  'Attachments (optional)':
      'ഫയലുകൾ (നിർബന്ധമില്ല)',
  'PDF or photo, up to 10 MB each. Secretaries open them from the circular.':
      'PDF അല്ലെങ്കിൽ ഫോട്ടോ, ഓരോന്നും 10 MB വരെ. സെക്രട്ടറിമാർ സർക്കുലറിൽ നിന്ന് തുറക്കും.',
  'Add PDF':
      'PDF ചേർക്കുക',
  'Add photo':
      'ഫോട്ടോ ചേർക്കുക',
  '1 attachment':
      '1 ഫയൽ',
  'Attachment':
      'ഫയൽ',
  'Archive':
      'ആർക്കൈവ്',
  'All months':
      'എല്ലാ മാസവും',
  'No circulars in this month.':
      'ഈ മാസം സർക്കുലറുകളൊന്നുമില്ല.',
  'Search by subject, number or text':
      'വിഷയമോ നമ്പറോ തിരയുക',
  'Delete this draft?':
      'ഈ ഡ്രാഫ്റ്റ് ഡിലീറ്റ് ചെയ്യണോ?',
  'Untitled draft':
      'പേരില്ലാത്ത ഡ്രാഫ്റ്റ്',
  'Delete':
      'ഡിലീറ്റ് ചെയ്യുക',
  'Draft deleted.':
      'ഡ്രാഫ്റ്റ് ഡിലീറ്റ് ചെയ്തു.',
  'Delete draft':
      'ഡ്രാഫ്റ്റ് ഡിലീറ്റ് ചെയ്യുക',
  '1 draft not sent yet':
      'അയയ്ക്കാത്ത 1 ഡ്രാഫ്റ്റ്',
  '1 file':
      '1 ഫയൽ',
  'Could not save the draft. Please try again.':
      'ഡ്രാഫ്റ്റ് സേവ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
  'Could not save the draft. Check your connection and try again.':
      'ഡ്രാഫ്റ്റ് സേവ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  'Could not delete the draft. Check your connection and try again.':
      'ഡ്രാഫ്റ്റ് ഡിലീറ്റ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  'Could not upload the file. Please try again.':
      'ഫയൽ അപ്‌ലോഡ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
  'Could not upload the file. Check your connection and try again.':
      'ഫയൽ അപ്‌ലോഡ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  // ---- Circular stats
  'Yet to see':
      'കാണാനുള്ളവ',
  // ---- Meetings switched off
  'No programmes announced yet':
      'ഇതുവരെ പരിപാടികൾ പ്രഖ്യാപിച്ചിട്ടില്ല',
  'Members see their own branch only. The branch secretary receives the State circulars.':
      'അംഗങ്ങൾക്ക് സ്വന്തം ബ്രാഞ്ച് മാത്രമേ കാണാനാകൂ. ബ്രാഞ്ച് സെക്രട്ടറിക്കാണ് സംസ്ഥാന സർക്കുലറുകൾ ലഭിക്കുക.',
  'Sign in with your registered mobile number to see your committee and the State circulars.':
      'നിങ്ങളുടെ കമ്മിറ്റിയും സംസ്ഥാന സർക്കുലറുകളും കാണാൻ രജിസ്റ്റർ ചെയ്ത മൊബൈൽ നമ്പർ ഉപയോഗിച്ച് സൈൻ ഇൻ ചെയ്യുക.',
  'Health shows the share of circulars read.':
      'വായിച്ച സർക്കുലറുകളുടെ അനുപാതമാണ് ആരോഗ്യ സൂചിക കാണിക്കുന്നത്.',
  // ---- Dashboard redesign
  'KERALA AT A GLANCE':
      'കേരളം ഒറ്റനോട്ടത്തിൽ',
  'members':
      'അംഗങ്ങൾ',
  'Districts':
      'ജില്ലകൾ',
  'Areas':
      'ഏരിയകൾ',
  'Locals':
      'ലോക്കലുകൾ',
  'Your branch is the party’s primary unit.':
      'നിങ്ങളുടെ ബ്രാഞ്ചാണ് പാർട്ടിയുടെ അടിസ്ഥാന ഘടകം.',
  'Search committees and members':
      'കമ്മിറ്റികളും അംഗങ്ങളും തിരയുക',
  'All circulars':
      'എല്ലാ സർക്കുലറുകളും',
  'Quick actions':
      'വേഗത്തിൽ ചെയ്യാൻ',
  'To every secretary':
      'എല്ലാ സെക്രട്ടറിമാർക്കും',
  'All read':
      'എല്ലാം വായിച്ചു',
  '1 new':
      '1 പുതിയത്',
  'Join · renew':
      'ചേരുക · പുതുക്കുക',
  'Browse the structure':
      'ഘടന കാണുക',
  'State circulars opened by the committees in each. Lowest first.':
      'ഓരോന്നിലെയും കമ്മിറ്റികൾ തുറന്ന സംസ്ഥാന സർക്കുലറുകൾ. കുറഞ്ഞത് ആദ്യം.',
  'No circulars yet':
      'ഇതുവരെ സർക്കുലറുകളില്ല',
  'Write the first one. Every committee secretary you choose gets it in the app.':
      'ആദ്യത്തേത് എഴുതുക. നിങ്ങൾ തിരഞ്ഞെടുക്കുന്ന എല്ലാ കമ്മിറ്റി സെക്രട്ടറിമാർക്കും ആപ്പിൽ ലഭിക്കും.',
  'LATEST':
      'ഏറ്റവും പുതിയത്',
  'Seen by all':
      'എല്ലാവരും കണ്ടു',
  'See who hasn’t':
      'കാണാത്തവർ',
  'Write new':
      'എഴുതുക',
  '1 draft waiting':
      '1 ഡ്രാഫ്റ്റ് ബാക്കി',
  '1 new circular':
      '1 പുതിയ സർക്കുലർ',
  'No circulars for your committee yet. New ones from the State Committee appear here.':
      'നിങ്ങളുടെ കമ്മിറ്റിക്ക് ഇതുവരെ സർക്കുലറുകളില്ല. സംസ്ഥാന കമ്മിറ്റിയുടെ പുതിയവ ഇവിടെ കാണാം.',
  'No circulars sent here yet':
      'ഇവിടേക്ക് ഇതുവരെ സർക്കുലറുകൾ അയച്ചിട്ടില്ല',
  // ---- Kerala reading map
  'Circulars opened across Kerala':
      'കേരളത്തിലുടനീളം തുറന്ന സർക്കുലറുകൾ',
  'Every State circular so far, by district':
      'ഇതുവരെയുള്ള എല്ലാ സംസ്ഥാന സർക്കുലറുകളും, ജില്ല തിരിച്ച്',
  'Where it has been opened':
      'എവിടെയൊക്കെ തുറന്നു',
  'Committees in each district that opened this circular':
      'ഓരോ ജില്ലയിലും ഈ സർക്കുലർ തുറന്ന കമ്മിറ്റികൾ',
  'OPENED':
      'തുറന്നത്',
  '75% or more':
      '75% അല്ലെങ്കിൽ കൂടുതൽ',
  '40 to 74%':
      '40 മുതൽ 74% വരെ',
  'Under 40%':
      '40%-ൽ താഴെ',
  'Nothing sent':
      'ഒന്നും അയച്ചിട്ടില്ല',
  'Tap a district':
      'ഒരു ജില്ലയിൽ അമർത്തുക',
  'Open district':
      'ജില്ല തുറക്കുക',
  'Nothing sent here yet':
      'ഇവിടേക്ക് ഇതുവരെ ഒന്നും അയച്ചിട്ടില്ല',
  // ---- Sample circulars and committee header
  'SAMPLE':
      'മാതൃക',
  'Sample circular, made up to show how the app works. It is not a directive of the State Committee and was not issued or signed by anyone.':
      'ആപ്പ് എങ്ങനെ പ്രവർത്തിക്കുന്നു എന്ന് കാണിക്കാനുള്ള മാതൃകാ സർക്കുലർ. ഇത് സംസ്ഥാന കമ്മിറ്റിയുടെ നിർദ്ദേശമല്ല; ആരും പുറപ്പെടുവിക്കുകയോ ഒപ്പിടുകയോ ചെയ്തിട്ടില്ല.',
  'Sample – not signed':
      'മാതൃക – ഒപ്പില്ല',
  // ---- Top toasts
  'NEW CIRCULAR · STATE COMMITTEE':
      'പുതിയ സർക്കുലർ · സംസ്ഥാന കമ്മിറ്റി',
  'URGENT CIRCULAR · STATE COMMITTEE':
      'അടിയന്തര സർക്കുലർ · സംസ്ഥാന കമ്മിറ്റി',
  'Not saved':
      'സേവ് ആയില്ല',
  'Signed in':
      'സൈൻ ഇൻ ചെയ്തു',
  // ---- Compact counts and clearer labels
  'Not opened yet':
      'ഇതുവരെ തുറന്നിട്ടില്ല',
  // ---- Premium Party and Circulars screens
  'Shortcuts':
      'എളുപ്പവഴികൾ',
  'Across Kerala':
      'കേരളമാകെ',
  'Below you':
      'താഴെയുള്ളവ',
  'At a glance':
      'ഒറ്റനോട്ടത്തിൽ',
  'Opened by':
      'തുറന്നത്',
  'Every committee has opened it':
      'എല്ലാ കമ്മിറ്റികളും തുറന്നു',
  'Lowest first · worth a call':
      'കുറവുള്ളവ ആദ്യം · ഒന്നു വിളിക്കാം',
  'All, lowest first':
      'എല്ലാം, കുറവുള്ളവ ആദ്യം',
  'Show fewer':
      'കുറച്ച് കാണിക്കുക',
  'From the State Committee to every secretary.':
      'സംസ്ഥാന കമ്മിറ്റിയിൽ നിന്ന് എല്ലാ സെക്രട്ടറിമാർക്കും.',
  // Study tab (14 Dec 2026 redesign).
  'Learn · Understand · Organise': 'പഠിക്കാം · മനസ്സിലാക്കാം · സംഘടിപ്പിക്കാം',
  'Search books, articles, resources…': 'പുസ്തകങ്ങൾ, ലേഖനങ്ങൾ, പഠനസാമഗ്രികൾ തിരയുക…',
  'Filters': 'ഫിൽട്ടറുകൾ',
  'Read and learn': 'വായിച്ചു പഠിക്കാം',
  'Stay updated': 'പുതിയ വിവരങ്ങൾ അറിയാം',
  'Videos & podcasts': 'വീഡിയോകളും പോഡ്കാസ്റ്റുകളും',
  'Learning Docs': 'പഠന രേഖകൾ',
  'Articles & documents': 'ലേഖനങ്ങളും രേഖകളും',
  'AI Assisted Learning': 'AI സഹായത്തോടെ പഠനം',
  'Ask, learn and explore with AI': 'AI-യോട് ചോദിക്കാം, പഠിക്കാം, അന്വേഷിക്കാം',
  'Start': 'തുടങ്ങാം',
  'Featured Resources': 'തിരഞ്ഞെടുത്ത പഠനസാമഗ്രികൾ',
  'Quick Links': 'ദ്രുത ലിങ്കുകൾ',
  'Class Notes': 'ക്ലാസ് കുറിപ്പുകൾ',
  'Party Documents': 'പാർട്ടി രേഖകൾ',
  'Educational Videos': 'പഠന വീഡിയോകൾ',
  'Books and documents': 'പുസ്തകങ്ങളും രേഖകളും',
  'News and videos': 'വാർത്തയും വീഡിയോയും',
  'Timeline and lives': 'കാലരേഖ, ജീവചരിത്രം',
  'Answers with sources': 'ഉറവിടത്തോടെ ഉത്തരം',
  // News & Media (14 Dec 2026).
  'Malayalam news channels, live and latest': 'മലയാളം വാർത്താ ചാനലുകൾ — തത്സമയവും പുതിയതും',
  'Live now': 'ഇപ്പോൾ തത്സമയം',
  'LIVE': 'തത്സമയം',
  'Headlines': 'തലക്കെട്ടുകൾ',
  'Show more': 'കൂടുതൽ കാണുക',
  'No videos yet': 'ഇതുവരെ വീഡിയോകളില്ല',
  'New videos come in every 15 minutes.': 'ഓരോ 15 മിനിറ്റിലും പുതിയ വീഡിയോകൾ എത്തും.',
  'No headlines yet': 'ഇതുവരെ തലക്കെട്ടുകളില്ല',
  'Headlines from the channels\' websites come in every 15 minutes.': 'ചാനലുകളുടെ വെബ്സൈറ്റുകളിൽ നിന്നുള്ള തലക്കെട്ടുകൾ ഓരോ 15 മിനിറ്റിലും എത്തും.',
  'This channel does not share its website headlines. Its videos are under Videos.': 'ഈ ചാനൽ വെബ്സൈറ്റ് തലക്കെട്ടുകൾ പങ്കിടുന്നില്ല. അവരുടെ വീഡിയോകൾ "വീഡിയോകൾ" എന്നതിൽ കാണാം.',
  'News could not be loaded': 'വാർത്തകൾ ലോഡ് ചെയ്യാനായില്ല',
  'Check the internet connection and pull down to try again.': 'ഇന്റർനെറ്റ് കണക്ഷൻ പരിശോധിച്ച്, താഴേക്ക് വലിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  'Up next': 'അടുത്തത്',
  'This video can\'t play inside the app': 'ഈ വീഡിയോ ആപ്പിനുള്ളിൽ പ്ലേ ചെയ്യാനാവില്ല',
  'Just now': 'ഇപ്പോൾ',
  // Media Centre: Today's posts, + Post, media admins (14 Dec)
  "Today's posts": 'ഇന്നത്തെ പോസ്റ്റുകൾ',
  '{#0} new to share · {#1} shared': '{#0} പുതിയവ · {#1} ഷെയർ ചെയ്തു',
  'See all posts ({#0})': 'എല്ലാ പോസ്റ്റുകളും ({#0})',
  'Media admins': 'മീഡിയ അഡ്മിൻമാർ',
  'Media admin': 'മീഡിയ അഡ്മിൻ',
  'To share': 'ഷെയർ ചെയ്യാൻ',
  'Shared': 'ഷെയർ ചെയ്തു',
  'Nothing shared yet.': 'ഇതുവരെ ഒന്നും ഷെയർ ചെയ്തിട്ടില്ല.',
  'Nothing new to share.': 'പുതുതായി ഷെയർ ചെയ്യാൻ ഒന്നുമില്ല.',
  'Posts from your committees will appear here.': 'നിങ്ങളുടെ കമ്മിറ്റികളുടെ പോസ്റ്റുകൾ ഇവിടെ കാണാം.',
  'Earlier': 'മുമ്പുള്ളവ',
  'Your branch secretary can see whether you shared. Others see totals only.': 'നിങ്ങൾ ഷെയർ ചെയ്തോ എന്ന് ബ്രാഞ്ച് സെക്രട്ടറിക്ക് കാണാം. മറ്റുള്ളവർക്ക് ആകെ എണ്ണം മാത്രം.',
  'All shared. Well done, comrade.': 'എല്ലാം ഷെയർ ചെയ്തു. അഭിനന്ദനങ്ങൾ, സഖാവേ.',
  'Less': 'കുറച്ച്',
  'Where to share?': 'എവിടെ ഷെയർ ചെയ്യണം?',
  'The caption is copied, so you can paste it.': 'അടിക്കുറിപ്പ് പകർത്തി — ഒട്ടിച്ചാൽ മതി.',
  'WhatsApp Status': 'വാട്സ്ആപ്പ് സ്റ്റാറ്റസ്',
  'Status size (9:16) made for you': 'സ്റ്റാറ്റസ് വലുപ്പം (9:16) തയ്യാർ',
  'Post it on your status': 'നിങ്ങളുടെ സ്റ്റാറ്റസിൽ ഇടുക',
  'WhatsApp group or chat': 'വാട്സ്ആപ്പ് ഗ്രൂപ്പ് / ചാറ്റ്',
  'With the caption': 'അടിക്കുറിപ്പ് സഹിതം',
  'Paste the caption into the post': 'അടിക്കുറിപ്പ് പോസ്റ്റിൽ ഒട്ടിക്കുക',
  'Instagram': 'ഇൻസ്റ്റഗ്രാം',
  'Square size (1:1) made for you': 'ചതുര വലുപ്പം (1:1) തയ്യാർ',
  'Save or other apps': 'ഫോണിൽ സേവ് ചെയ്യുക / മറ്റ് ആപ്പുകൾ',
  'Save to the phone, Telegram, X and more': 'ഫോണിൽ സേവ് ചെയ്യാം, ടെലിഗ്രാം, എക്സ് തുടങ്ങിയവ',
  'Copy the caption only': 'അടിക്കുറിപ്പ് മാത്രം പകർത്തുക',
  'Caption copied.': 'അടിക്കുറിപ്പ് പകർത്തി.',
  'Caption copied': 'അടിക്കുറിപ്പ് പകർത്തി',
  'If the caption does not appear, just paste it.': 'അടിക്കുറിപ്പ് വന്നില്ലെങ്കിൽ ഒട്ടിച്ചാൽ മതി.',
  'Getting the video ready…': 'വീഡിയോ തയ്യാറാക്കുന്നു…',
  'Nothing was sent.': 'ഒന്നും അയച്ചിട്ടില്ല.',
  'Post undone': 'പോസ്റ്റ് റദ്ദാക്കി',
  'Not undone': 'റദ്ദാക്കാനായില്ല',
  'Goes live in {0}': '{0} കഴിഞ്ഞ് അംഗങ്ങളിലെത്തും',
  'Scheduled for {0}': '{0}-ന് അയയ്ക്കും',
  'Goes out {0}': '{0} അയയ്ക്കും',
  'New post': 'പുതിയ പോസ്റ്റ്',
  'Posting for': 'ഏത് കമ്മിറ്റിക്കായി',
  'Photo or video': 'ഫോട്ടോ / വീഡിയോ',
  'YouTube link': 'യൂട്യൂബ് ലിങ്ക്',
  'Notice only': 'അറിയിപ്പ് മാത്രം',
  'Choose a poster': 'പോസ്റ്റർ തിരഞ്ഞെടുക്കുക',
  'From the gallery or the camera': 'ഗാലറിയിൽ നിന്നോ ക്യാമറയിൽ നിന്നോ',
  'Choose a video': 'വീഡിയോ തിരഞ്ഞെടുക്കുക',
  'Up to 50 MB. Longer videos: use a YouTube link.': '50 MB വരെ. വലിയ വീഡിയോ: യൂട്യൂബ് ലിങ്ക് നൽകുക.',
  'Tap to change': 'മാറ്റാൻ അമർത്തുക',
  'YouTube or video link': 'യൂട്യൂബ് / വീഡിയോ ലിങ്ക്',
  'Just text. Write it below.': 'എഴുത്ത് മാത്രം. താഴെ എഴുതുക.',
  'Notice': 'അറിയിപ്പ്',
  'Caption': 'അടിക്കുറിപ്പ്',
  'What members should know': 'അംഗങ്ങൾ അറിയേണ്ടത്',
  'The text that goes with it on WhatsApp': 'വാട്സ്ആപ്പിൽ ഇതിനൊപ്പം പോകുന്ന എഴുത്ത്',
  'Posting…': 'പോസ്റ്റ് ചെയ്യുന്നു…',
  'Send later': 'പിന്നീട് അയയ്ക്കുക',
  'Send now instead': 'ഇപ്പോൾ തന്നെ അയയ്ക്കുക',
  'After you send, you have 5 minutes to undo before it reaches members.': 'അയച്ച ശേഷം, അംഗങ്ങളിലെത്തും മുമ്പ് റദ്ദാക്കാൻ 5 മിനിറ്റ് സമയമുണ്ട്.',
  'Choose a time at least 5 minutes from now, or just tap Send.': 'ഇപ്പോൾ മുതൽ 5 മിനിറ്റെങ്കിലും കഴിഞ്ഞുള്ള സമയം തിരഞ്ഞെടുക്കുക, അല്ലെങ്കിൽ ‘അയയ്ക്കുക’ അമർത്തുക.',
  'Videos can be up to 50 MB. Share longer videos as a YouTube link.': 'വീഡിയോ 50 MB വരെ. വലിയ വീഡിയോ യൂട്യൂബ് ലിങ്കായി നൽകുക.',
  'Video too big': 'വീഡിയോ വളരെ വലുതാണ്',
  'Could not open the videos. Allow access in Settings.': 'വീഡിയോകൾ തുറക്കാനായില്ല. സെറ്റിങ്സിൽ അനുമതി നൽകുക.',
  'Not posted': 'പോസ്റ്റ് ചെയ്തില്ല',
  'Who will get it (automatic)': 'ആർക്കെല്ലാം എത്തും (സ്വയം)',
  'Could not load. Check the internet connection.': 'ലഭ്യമായില്ല. ഇന്റർനെറ്റ് കണക്ഷൻ പരിശോധിക്കുക.',
  'Working it out…': 'കണക്കാക്കുന്നു…',
  'and everything below it': 'താഴെയുള്ള എല്ലാ ഘടകങ്ങളും',
  '{#0} districts': '{#0} ജില്ലകൾ',
  '{#0} areas': '{#0} ഏരിയകൾ',
  '{#0} local committees': '{#0} ലോക്കൽ കമ്മിറ്റികൾ',
  '{#0} branches': '{#0} ബ്രാഞ്ചുകൾ',
  '{#0} members': '{#0} അംഗങ്ങൾ',
  'Members are notified as soon as it goes live (not between 10 pm and 7 am).': 'അംഗങ്ങളിലെത്തുമ്പോൾ തന്നെ അറിയിപ്പ് (രാത്രി 10 മുതൽ രാവിലെ 7 വരെ ഇല്ല).',
  'Notification: in the next digest, at 8 am or 6 pm.': 'അറിയിപ്പ്: അടുത്ത സംഗ്രഹത്തിൽ — രാവിലെ 8-നോ വൈകിട്ട് 6-നോ.',
  'Members are notified as soon as it goes live.': 'അംഗങ്ങളിലെത്തുമ്പോൾ തന്നെ അറിയിപ്പ് പോകും.',
  'Posted': 'പോസ്റ്റ് ചെയ്തു',
  'Post ready': 'പോസ്റ്റ് തയ്യാർ',
  'It is now in the feed of {#0} members.': '{#0} അംഗങ്ങളുടെ ഫീഡിൽ ഇപ്പോൾ ഉണ്ട്.',
  "It goes out {0}. You can cancel it from Today's posts until then.": '{0} അയയ്ക്കും. അതുവരെ ‘ഇന്നത്തെ പോസ്റ്റുകളി’ൽ നിന്ന് റദ്ദാക്കാം.',
  'It reaches {#0} members in 5 minutes. If something is wrong, undo now.': '5 മിനിറ്റ് കഴിഞ്ഞ് {#0} അംഗങ്ങളുടെ ഫീഡിൽ എത്തും. തെറ്റുണ്ടെങ്കിൽ ഇപ്പോൾ റദ്ദാക്കാം.',
  'Nothing was sent. Fix it and send again.': 'ഒന്നും അയച്ചിട്ടില്ല. ശരിയാക്കി വീണ്ടും അയയ്ക്കുക.',
  'Media admin appointed. They have been told.': 'മീഡിയ അഡ്മിനെ നിയമിച്ചു. അവരെ അറിയിച്ചിട്ടുണ്ട്.',
  'Remove this media admin?': 'ഈ മീഡിയ അഡ്മിനെ നീക്കണോ?',
  'Media admins post posters, videos and notices for a committee, just like its secretary. Their posts reach that committee and everything below it.': 'മീഡിയ അഡ്മിൻമാർക്ക് സെക്രട്ടറിയെപ്പോലെ ഒരു കമ്മിറ്റിക്കായി പോസ്റ്ററും വീഡിയോയും അറിയിപ്പും പോസ്റ്റ് ചെയ്യാം. അവ ആ കമ്മിറ്റിയിലും താഴെയുള്ള എല്ലാ ഘടകങ്ങളിലും എത്തും.',
  'No media admins yet.': 'ഇതുവരെ മീഡിയ അഡ്മിൻമാരില്ല.',
  'Appoint a media admin': 'മീഡിയ അഡ്മിനെ നിയമിക്കുക',
  'Posts to share, news and programmes': 'ഷെയർ ചെയ്യാനുള്ള പോസ്റ്റുകൾ, വാർത്തകൾ, പരിപാടികൾ',
  'Share on WhatsApp': 'വാട്സ്ആപ്പിൽ ഷെയർ ചെയ്യുക',
  // Media Centre: flows 4-6 and the simpler share flow (14 Dec)
  'Options': 'ഓപ്ഷനുകൾ',
  'Other ways to share': 'മറ്റ് വഴികളിൽ ഷെയർ ചെയ്യുക',
  'Shared to all Kerala': 'കേരളം മുഴുവൻ ഷെയർ ചെയ്തത്',
  'Show less': 'ചുരുക്കുക',
  'Facebook or Instagram': 'ഫേസ്ബുക്ക് / ഇൻസ്റ്റഗ്രാം',
  'Reach': 'റീച്ച്',
  'How many opened and shared it': 'എത്ര പേർ തുറന്നു, ഷെയർ ചെയ്തു',
  'Share to all Kerala': 'കേരളം മുഴുവൻ ഷെയർ ചെയ്യുക',
  'Remove post': 'പോസ്റ്റ് നീക്കം ചെയ്യുക',
  'Taken out of every feed': 'എല്ലാ ഫീഡിൽ നിന്നും മാറും',
  'Share to all Kerala?': 'കേരളം മുഴുവൻ ഷെയർ ചെയ്യണോ?',
  'Every district gets it now.': 'എല്ലാ ജില്ലകളിലേക്കും ഇപ്പോൾ എത്തും.',
  'Not shared': 'ഷെയർ ചെയ്തില്ല',
  'Remove this post?': 'ഈ പോസ്റ്റ് നീക്കം ചെയ്യണോ?',
  "It is taken out of every member's feed and can't be shared any more.": 'എല്ലാ അംഗങ്ങളുടെയും ഫീഡിൽ നിന്ന് മാറും; ഇനി ഷെയർ ചെയ്യാനാവില്ല.',
  'Reason': 'കാരണം',
  'The date is wrong; fix it and post again.': 'തീയതി തെറ്റാണ്; ശരിയാക്കി വീണ്ടും ഇടുക.',
  'The person who posted it is told, with this reason.': 'പോസ്റ്റ് ചെയ്തയാളെ ഈ കാരണം സഹിതം അറിയിക്കും.',
  'Your post was removed.': 'നിങ്ങളുടെ പോസ്റ്റ് നീക്കം ചെയ്തു.',
  'Removed. The person who posted it has been told.': 'നീക്കം ചെയ്തു. പോസ്റ്റ് ചെയ്തയാളെ അറിയിച്ചു.',
  'Not removed': 'നീക്കം ചെയ്തില്ല',
  'Older posts': 'പഴയ പോസ്റ്റുകൾ',
  'Add photo or video': 'ഫോട്ടോ / വീഡിയോ ചേർക്കുക',
  'Photo from the gallery': 'ഗാലറിയിൽ നിന്ന് ഫോട്ടോ',
  'Video (up to 50 MB)': 'വീഡിയോ (50 MB വരെ)',
  'Poster, video or YouTube link': 'പോസ്റ്റർ, വീഡിയോ അല്ലെങ്കിൽ യൂട്യൂബ് ലിങ്ക്',
  'Link': 'ലിങ്ക്',
  'Paste the full link, starting with https://': 'https:// മുതലുള്ള മുഴുവൻ ലിങ്കും ഒട്ടിക്കുക',
  'Send {0}': '{0} അയയ്ക്കുക',
  'Write a notice, or add a photo': 'അറിയിപ്പ് എഴുതാം, ഫോട്ടോ ചേർക്കാം',
  'Caption that goes with it on WhatsApp': 'വാട്സ്ആപ്പിൽ ഇതിനൊപ്പം പോകുന്ന അടിക്കുറിപ്പ്',
  'Notified as soon as it goes live': 'എത്തുമ്പോൾ തന്നെ അറിയിപ്പ്',
  'Notified in the 8 am or 6 pm digest': 'രാവിലെ 8-ന്റെയോ വൈകിട്ട് 6-ന്റെയോ സംഗ്രഹത്തിൽ അറിയിപ്പ്',
  '{#0} members · {#1} use the app': '{#0} അംഗങ്ങൾ · {#1} പേർ ആപ്പ് ഉപയോഗിക്കുന്നു',
  'Unit by unit · shared': 'ഘടകം തിരിച്ച് · ഷെയർ ചെയ്തവർ',
  'Red: well below the others. Tap a unit to look inside it.': 'ചുവപ്പ്: മറ്റുള്ളവയേക്കാൾ വളരെ കുറവ്. ഉള്ളിൽ കാണാൻ ഘടകത്തിൽ അമർത്തുക.',
  'Only you see names, for your own branch. Committees above see totals.': 'പേരുകൾ നിങ്ങൾക്ക് മാത്രം, സ്വന്തം ബ്രാഞ്ചിന്റേത്. മുകളിലുള്ളവർക്ക് എണ്ണം മാത്രം.',
  '{#0} of {#1} shared · {#2} opened': '{#1} പേരിൽ {#0} പേർ ഷെയർ ചെയ്തു · {#2} തുറന്നു',
  'No app': 'ആപ്പ് ഇല്ല',
  'Reach is for secretaries and media admins.': 'റീച്ച് സെക്രട്ടറിമാർക്കും മീഡിയ അഡ്മിൻമാർക്കും മാത്രം.',
  'This post did not go to your units.': 'ഈ പോസ്റ്റ് നിങ്ങളുടെ ഘടകങ്ങളിലേക്ക് പോയിട്ടില്ല.',
  'You can see reach only for your own units.': 'സ്വന്തം ഘടകങ്ങളുടെ റീച്ച് മാത്രം കാണാം.',
  'This post did not go to that unit.': 'ഈ പോസ്റ്റ് ആ ഘടകത്തിലേക്ക് പോയിട്ടില്ല.',
  'Posts in my area': 'എന്റെ കീഴിലെ പോസ്റ്റുകൾ',
  'Posts in 30 days': '30 ദിവസത്തെ പോസ്റ്റുകൾ',
  'Shared, on average': 'ശരാശരി ഷെയർ ചെയ്തത്',
  'No posts yet.': 'ഇതുവരെ പോസ്റ്റുകളില്ല.',
  'Posts by you and the committees below you will appear here.': 'നിങ്ങളുടെയും താഴെയുള്ള കമ്മിറ്റികളുടെയും പോസ്റ്റുകൾ ഇവിടെ കാണാം.',
  '{#0}% shared': '{#0}% ഷെയർ ചെയ്തു',
  'All Kerala': 'കേരളം മുഴുവൻ',
  'Who shared, unit by unit · remove a wrong post': 'ഘടകം തിരിച്ച് ആര് ഷെയർ ചെയ്തു · തെറ്റായ പോസ്റ്റ് നീക്കാം',
  'Search old posts': 'പഴയ പോസ്റ്റുകൾ തിരയുക',
  'Notices': 'അറിയിപ്പുകൾ',
  'Posts move here 30 days after they go out.': '30 ദിവസം കഴിഞ്ഞ പോസ്റ്റുകൾ ഇവിടേക്ക് മാറും.',
  '"{0}" — {#1} old posts': '"{0}" — {#1} പഴയ പോസ്റ്റുകൾ',
  'Official accounts': 'ഔദ്യോഗിക അക്കൗണ്ടുകൾ',
  'Add account': 'അക്കൗണ്ട് ചേർക്കുക',
  'Only links added by the party media team. Follow these, not look-alike pages.': 'പാർട്ടി മീഡിയ ടീം ചേർത്ത ലിങ്കുകൾ മാത്രം. വ്യാജ പേജുകളല്ല, ഇവ പിന്തുടരുക.',
  'No accounts added yet.': 'ഇതുവരെ അക്കൗണ്ടുകൾ ചേർത്തിട്ടില്ല.',
  'The media team will add them here.': 'മീഡിയ ടീം ഇവിടെ ചേർക്കും.',
  'Follow': 'പിന്തുടരുക',
  'Remove this account link?': 'ഈ അക്കൗണ്ട് ലിങ്ക് നീക്കം ചെയ്യണോ?',
  'Add an official account': 'ഔദ്യോഗിക അക്കൗണ്ട് ചേർക്കുക',
  'A link only. Never type a password here.': 'ലിങ്ക് മാത്രം. പാസ്‌വേഡ് ഇവിടെ ഒരിക്കലും നൽകരുത്.',
  'Name shown (optional)': 'കാണിക്കുന്ന പേര് (വേണമെങ്കിൽ)',
  'Account added.': 'അക്കൗണ്ട് ചേർത്തു.',
  'Search and share again': 'തിരയാം, വീണ്ടും ഷെയർ ചെയ്യാം',
  'Follow the real party pages': 'പാർട്ടിയുടെ ശരിയായ പേജുകൾ പിന്തുടരുക',
  'Write the reason. The person who posted it will see it.': 'കാരണം എഴുതുക. പോസ്റ്റ് ചെയ്തയാൾക്ക് അത് കാണാം.',
  'You cannot remove this post.': 'ഈ പോസ്റ്റ് നിങ്ങൾക്ക് നീക്കം ചെയ്യാനാവില്ല.',
  'Only the State team can share a post to all of Kerala.': 'കേരളം മുഴുവൻ ഷെയർ ചെയ്യാൻ സംസ്ഥാന ടീമിന് മാത്രമേ കഴിയൂ.',
  'It can be shared once it is live.': 'അംഗങ്ങളിലെത്തിയ ശേഷമേ ഷെയർ ചെയ്യാനാകൂ.',
  'This is already a State post.': 'ഇത് ഇതിനകം സംസ്ഥാന പോസ്റ്റാണ്.',
  'Only the State and district media teams can add official accounts.': 'ഔദ്യോഗിക അക്കൗണ്ടുകൾ സംസ്ഥാന, ജില്ലാ മീഡിയ ടീമുകൾക്ക് മാത്രമേ ചേർക്കാനാകൂ.',

  // ---- Texts that had no Malayalam (24 December 2026)
  'Telegram': 'ടെലിഗ്രാം',
  'WhatsApp channel': 'വാട്സ്ആപ്പ് ചാനൽ',
  'People’s Democracy': 'പീപ്പിൾസ് ഡെമോക്രസി',
  'The Marxist': 'ദ മാർക്സിസ്റ്റ്',
  'What does the 24th Congress say about strengthening branches?': 'ബ്രാഞ്ചുകൾ ശക്തിപ്പെടുത്തുന്നതിനെക്കുറിച്ച് 24-ാം പാർട്ടി കോൺഗ്രസ് എന്ത് പറയുന്നു?',
  'You cannot remove this.': 'ഇത് നിങ്ങൾക്ക് നീക്കാനാവില്ല.',
  'First Chief Minister of Kerala (1957)': 'കേരളത്തിന്റെ ആദ്യ മുഖ്യമന്ത്രി (1957)',
  '2004 Unit secretary\n2012 District president': '2004 യൂണിറ്റ് സെക്രട്ടറി\n2012 ജില്ലാ പ്രസിഡന്റ്',
  '1957 Chief Minister\n1964 CPI(M) formed': '1957 മുഖ്യമന്ത്രി\n1964 സി.പി.ഐ(എം) രൂപീകരണം',
  'I added': 'ഞാൻ ചേർത്തവ',
  'Books, class notes and party history': 'പുസ്തകങ്ങൾ, ക്ലാസ് കുറിപ്പുകൾ, പാർട്ടി ചരിത്രം',
  'Could not save. Check your connection.': 'സേവ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിക്കുക.',
  'Not allowed to change this photo.': 'ഈ ഫോട്ടോ മാറ്റാൻ അനുമതിയില്ല.',
  'what changed': 'എന്താണ് മാറിയത്',
  'a subject': 'വിഷയം',
  'the text': 'വാചകം',
  'Party updates': 'പാർട്ടി അറിയിപ്പുകൾ',
  'Circulars, chat messages and posts to share': 'സർക്കുലറുകൾ, ചാറ്റ് സന്ദേശങ്ങൾ, ഷെയർ ചെയ്യാനുള്ള പോസ്റ്റുകൾ',
  'Could not send': 'അയയ്ക്കാനായില്ല',
  'Sub: ': 'വിഷയം: ',
  'Could not reach the server. Check your connection.': 'സെർവറുമായി ബന്ധപ്പെടാനായില്ല. കണക്ഷൻ പരിശോധിക്കുക.',
  'You can give responsibilities only in your own area.': 'നിങ്ങളുടെ പ്രദേശത്ത് മാത്രമേ ചുമതലകൾ നൽകാനാകൂ.',
  'You can change responsibilities only in your own area.': 'നിങ്ങളുടെ പ്രദേശത്തെ ചുമതലകൾ മാത്രമേ മാറ്റാനാകൂ.',
  '24th State Conference, Kollam': '24-ാം സംസ്ഥാന സമ്മേളനം, കൊല്ലം',
  'Could not load attendance. Please try again.': 'ഹാജർ ലോഡ് ചെയ്യാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
  'Could not load attendance. Check your connection and try again.': 'ഹാജർ ലോഡ് ചെയ്യാനായില്ല. കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',
  'Sign in again and try.': 'വീണ്ടും ലോഗിൻ ചെയ്ത് ശ്രമിക്കുക.',
  'You read their meeting notes and see their office-bearers. The rest of the Area Committee sees how things are going and the figures. DYFI and SFI members are not shown here. Their programmes are on your calendar.': 'നിങ്ങൾക്ക് അവരുടെ യോഗക്കുറിപ്പുകൾ വായിക്കാം, ഭാരവാഹികളെ കാണാം. ഏരിയ കമ്മിറ്റിയിലെ മറ്റുള്ളവർക്ക് സ്ഥിതിയും കണക്കുകളും മാത്രം. DYFI, SFI അംഗങ്ങളെ ഇവിടെ കാണിക്കില്ല. അവരുടെ പരിപാടികൾ നിങ്ങളുടെ കലണ്ടറിലുണ്ട്.',
  'You see how things are going and the figures. The words of the notes and the office-bearers are seen by the area secretary and the DYFI / SFI in-charge. Their programmes are on your calendar.': 'നിങ്ങൾക്ക് സ്ഥിതിയും കണക്കുകളും കാണാം. കുറിപ്പുകളും ഭാരവാഹികളെയും ഏരിയ സെക്രട്ടറിക്കും DYFI / SFI ചുമതലക്കാരനും മാത്രം കാണാം. അവരുടെ പരിപാടികൾ നിങ്ങളുടെ കലണ്ടറിലുണ്ട്.',
  'Issues': 'പ്രശ്നങ്ങൾ',
  'Meetings not marked as held': 'നടന്നതായി രേഖപ്പെടുത്താത്ത യോഗങ്ങൾ',
  'members in the app': 'അംഗങ്ങൾ ആപ്പിലുണ്ട്',
  'The file is too big. Videos can be up to 50 MB; share longer ones as a YouTube link.': 'ഫയൽ വലുതാണ്. വീഡിയോ 50 MB വരെ; വലിയവ യൂട്യൂബ് ലിങ്കായി നൽകുക.',
  'The file could not be uploaded. Check the internet connection and try again.': 'ഫയൽ അപ്‌ലോഡ് ചെയ്യാനായില്ല. ഇന്റർനെറ്റ് കണക്ഷൻ പരിശോധിച്ച് വീണ്ടും ശ്രമിക്കുക.',

  // ---- Voter pages (last, so they win)
  ...voterExact,
};

// ------------------------------------------ one English word, many meanings

/// 'English|meaning' for [trAs]. The meaning says where or how it is used.
const Map<String, String> mlByMeaning = {
  // Report: the page is a റിപ്പോർട്ട്; these buttons tell someone.
  'Report|tell': 'അറിയിക്കുക',
  // Open: the button is തുറക്കുക; these are lists of what is not finished.
  'Open|poll': 'നടക്കുന്നവ',
  'Open|tasks': 'ബാക്കിയുള്ളവ',
  'Open|requests': 'മറുപടി നൽകാനുള്ളവ',
  // Closed: a list is അവസാനിച്ചവ; this is the state of one.
  'Closed|one': 'അവസാനിച്ചു',
  // Other: things are മറ്റുള്ളവ; these are people.
  'Other|people': 'മറ്റുള്ളവർ',
  // Done: the state of one is പൂർത്തിയായി.
  'Done|list': 'പൂർത്തിയായവ',
  'Done|button': 'ശരി',
  // Yes and No: "is there" is ഉണ്ട് / ഇല്ല.
  'Yes|will vote': 'ചെയ്യും',
  'No|will vote': 'ചെയ്യില്ല',
  'Yes|poll': 'അതെ',
  'No|poll': 'അല്ല',
  // Saved: the state of one is സേവ് ചെയ്തു.
  'Saved|list': 'സേവ് ചെയ്തവ',
  // Work: a person's work is ജോലി.
  'Work|party': 'പ്രവർത്തനം',
  // The visitor's Events tile, under the word പരിപാടികൾ.
  'Programmes|calendar': 'കലണ്ടർ',
};

// ------------------------------------------------- names and places (by word)

/// One word of a person's or place's name, for ml_notices.dart.
String? mlNameWord(String word) => _words[word];

final Map<String, String> _words = {
  // Initials
  'K.': 'കെ.', 'P.': 'പി.', 'M.': 'എം.', 'C.': 'സി.', 'T.': 'ടി.',
  'V.': 'വി.', 'A.': 'എ.', 'N.': 'എൻ.', 'S.': 'എസ്.', 'E.': 'ഇ.',
  'R.': 'ആർ.', 'B.': 'ബി.', 'G.': 'ജി.', 'J.': 'ജെ.', 'U.': 'യു.',

  // Places
  'Kerala': 'കേരളം',
  'Thiruvananthapuram': 'തിരുവനന്തപുരം', 'City': 'സിറ്റി',
  'Thavanur': 'തവനൂർ', 'Edappal': 'എടപ്പാൾ', 'Ponnani': 'പൊന്നാനി',
  'Vattiyoorkavu': 'വട്ടിയൂർക്കാവ്', 'Chellanam': 'ചെല്ലാനം',
  'Kumbalangi': 'കുമ്പളങ്ങി', 'Alathur': 'ആലത്തൂർ',
  'Nasar': 'നാസർ', 'Arif': 'ആരിഫ്', 'Ramla': 'റംല',
  // Before the button "Post" (publish).
  'Post': 'പോസ്റ്റ്', 'Office': 'ഓഫീസ്', 'Junction': 'ജംഗ്ഷൻ',
  'Amaravathy': 'അമരാവതി',
  'Neyyattinkara': 'നെയ്യാറ്റിൻകര', 'Attingal': 'ആറ്റിങ്ങൽ',
  'Nedumangad': 'നെടുമങ്ങാട്', 'Kollam': 'കൊല്ലം',
  'Karunagappally': 'കരുനാഗപ്പള്ളി', 'Punalur': 'പുനലൂർ',
  'Pathanamthitta': 'പത്തനംതിട്ട', 'Thiruvalla': 'തിരുവല്ല', 'Adoor': 'അടൂർ',
  'Alappuzha': 'ആലപ്പുഴ', 'Cherthala': 'ചേർത്തല', 'Kayamkulam': 'കായംകുളം',
  'Kottayam': 'കോട്ടയം', 'Changanassery': 'ചങ്ങനാശ്ശേരി', 'Pala': 'പാലാ',
  'Idukki': 'ഇടുക്കി', 'Thodupuzha': 'തൊടുപുഴ', 'Kattappana': 'കട്ടപ്പന',
  'Munnar': 'മൂന്നാർ', 'Ernakulam': 'എറണാകുളം', 'Kochi': 'കൊച്ചി',
  'Kalamassery': 'കളമശ്ശേരി', 'Aluva': 'ആലുവ', 'Tripunithura': 'തൃപ്പൂണിത്തുറ',
  'Thrissur': 'തൃശ്ശൂർ', 'Chalakudy': 'ചാലക്കുടി', 'Kodungallur': 'കൊടുങ്ങല്ലൂർ',
  'Palakkad': 'പാലക്കാട്', 'Ottapalam': 'ഒറ്റപ്പാലം', 'Chittur': 'ചിറ്റൂർ',
  'Malappuram': 'മലപ്പുറം', 'Manjeri': 'മഞ്ചേരി', 'Tirur': 'തിരൂർ',
  'Kozhikode': 'കോഴിക്കോട്', 'Vadakara': 'വടകര', 'Koyilandy': 'കൊയിലാണ്ടി',
  'Wayanad': 'വയനാട്', 'Kalpetta': 'കൽപ്പറ്റ', 'Mananthavady': 'മാനന്തവാടി',
  'Sulthan': 'സുൽത്താൻ', 'Bathery': 'ബത്തേരി', 'Kannur': 'കണ്ണൂർ',
  'Thalassery': 'തലശ്ശേരി', 'Payyanur': 'പയ്യന്നൂർ', 'Kasaragod': 'കാസർകോട്',
  'Kanhangad': 'കാഞ്ഞങ്ങാട്', 'Nileshwar': 'നീലേശ്വരം', 'Fort': 'ഫോർട്ട്',
  'Mattancherry': 'മട്ടാഞ്ചേരി', 'Palluruthy': 'പള്ളുരുത്തി',
  'Thoppumpady': 'തോപ്പുംപടി', 'Pettah': 'പേട്ട', 'Kowdiar': 'കവടിയാർ',
  'Amaravathi': 'അമരാവതി', 'Beach': 'ബീച്ച്', 'Road': 'റോഡ്',
  'Market': 'മാർക്കറ്റ്', 'Canal': 'കനാൽ', 'School': 'സ്കൂൾ', 'Library': 'ലൈബ്രറി',
  'Bazaar': 'ബസാർ', 'Chakkamadam': 'ചക്കാമാടം', 'Vanchiyoor': 'വഞ്ചിയൂർ',
  'Angadi': 'അങ്ങാടി', 'Cheralayi': 'ചെറളായി', 'Cheriyakadavu': 'ചെറിയകടവ്',
  'Chullikkal': 'ചുള്ളിക്കൽ', 'Earavely': 'ഈരവേലി', 'Kallancherry': 'കല്ലഞ്ചേരി',
  'Kalvathy': 'കൽവത്തി', 'Kandakkadavu': 'കണ്ടക്കടവ്', 'Kannamaly': 'കണ്ണമാലി',
  'Karippalam': 'കരിപ്പാലം', 'Karuvelippady': 'കരുവേലിപ്പടി',
  'Kochangadi': 'കൊച്ചങ്ങാടി', 'Kololamb': 'കോലളമ്പ്', 'Manassery': 'മാനാശ്ശേരി',
  'Mulamkuzhi': 'മൂലംകുഴി', 'Mundamveli': 'മുണ്ടംവേലി', 'Nazareth': 'നസ്രത്ത്',
  'Panayapilly': 'പനയപ്പിള്ളി', 'Pulikkad': 'പുലിക്കാട്', 'Ayilakkad': 'അയിലക്കാട്',
  'Thuyyam': 'തുയ്യം', 'East': 'ഈസ്റ്റ്', 'West': 'വെസ്റ്റ്', 'Town': 'ടൗൺ',
  'North': 'നോർത്ത്', 'South': 'സൗത്ത്', 'Veli': 'വേളി', 'Ward': 'വാർഡ്',

  // Given names
  'Anil': 'അനിൽ', 'Bindu': 'ബിന്ദു', 'Sureshan': 'സുരേശൻ', 'Lekha': 'ലേഖ',
  'Vinod': 'വിനോദ്', 'Sreeja': 'ശ്രീജ', 'Manoj': 'മനോജ്', 'Deepa': 'ദീപ',
  'Pradeep': 'പ്രദീപ്', 'Ambika': 'അംബിക', 'Sajeev': 'സജീവ്', 'Reshmi': 'രശ്മി',
  'Gopakumar': 'ഗോപകുമാർ', 'Nisha': 'നിഷ', 'Bijoy': 'ബിജോയ്', 'Sindhu': 'സിന്ധു',
  'Harikumar': 'ഹരികുമാർ', 'Anjana': 'അഞ്ജന', 'Shibu': 'ഷിബു',
  'Prasanna': 'പ്രസന്ന', 'Jayan': 'ജയൻ', 'Latha': 'ലത', 'Faisal': 'ഫൈസൽ',
  'Jaseena': 'ജസീന', 'Shaji': 'ഷാജി', 'Mini': 'മിനി', 'Sudheesh': 'സുധീഷ്',
  'Beena': 'ബീന', 'Ajith': 'അജിത്', 'Remya': 'രമ്യ', 'Santhosh': 'സന്തോഷ്',
  'Divya': 'ദിവ്യ', 'Unnikrishnan': 'ഉണ്ണികൃഷ്ണൻ', 'Sabitha': 'സബിത',
  'Anoop': 'അനൂപ്', 'Smitha': 'സ്മിത', 'Sujith': 'സുജിത്', 'Preetha': 'പ്രീത',
  'Vineeth': 'വിനീത്', 'Jisha': 'ജിഷ', 'Salim': 'സലിം', 'Rasheeda': 'റഷീദ',
  'Shinoj': 'ഷിനോജ്', 'Maya': 'മായ', 'Dileep': 'ദിലീപ്', 'Saritha': 'സരിത',
  'Rejith': 'രജിത്', 'Bincy': 'ബിൻസി', 'Midhun': 'മിഥുൻ', 'Athira': 'ആതിര',
  'Sanal': 'സനൽ', 'Jyothi': 'ജ്യോതി', 'Nizar': 'നിസാർ', 'Sumayya': 'സുമയ്യ',
  'Jomon': 'ജോമോൻ', 'Neethu': 'നീതു', 'Shalini': 'ശാലിനി', 'Arun': 'അരുൺ',
  'Haridas': 'ഹരിദാസ്', 'Sobhana': 'ശോഭന', 'Aswathy': 'അശ്വതി',
  'Rahul': 'രാഹുൽ', 'Sherin': 'ഷെറിൻ', 'Thomas': 'തോമസ്', 'Nikhil': 'നിഖിൽ',
  'Raj': 'രാജ്',
  'Antony': 'ആന്റണി', 'Noushad': 'നൗഷാദ്', 'Abdul': 'അബ്ദുൽ', 'Gafoor': 'ഗഫൂർ',
  'Naseema': 'നസീമ', 'Basheer': 'ബഷീർ', 'Mary': 'മേരി', 'Hamza': 'ഹംസ',
  'Amina': 'ആമിന', 'Jessy': 'ജെസ്സി', 'Rajan': 'രാജൻ', 'Raju': 'രാജു',
  'Abraham': 'എബ്രഹാം', 'Suresh': 'സുരേഷ്', 'Mohanan': 'മോഹനൻ', 'Joseph': 'ജോസഫ്',
  'Shobhana': 'ശോഭന',
};
