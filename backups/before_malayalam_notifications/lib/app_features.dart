import 'app_environment.dart';

/// Parts of the app that are built but switched off for now. Set a switch
/// to true to bring that part back everywhere; nothing else needs changing.
class AppFeatures {
  AppFeatures._();

  /// Circulars from the State Committee to secretaries, to
  /// secretaries and members, or to chosen committees; edits and history kept.
  static const bool circulars = true;

  /// Committee meetings, minutes and decisions, with the Meetings tab.
  /// Hidden for now: the tables, rules and screens stay in place.
  static const bool meetings = true;

  /// Party work given to members (the Tasks tab, or Tasks in the Party tab
  /// for secretaries). Tasks can be added without a meeting.
  static const bool tasks = true;

  /// Committee and branch group chats and one-to-one messages.
  static const bool chat = true;

  /// The Voter tab for visitors (eligibility check, roll search, official
  /// links). Hidden for now: the screen stays in place.
  static const bool voterHelp = false;

  /// Loading voter lists from the app: "Add voters", "Upload roll PDFs" and
  /// "Add roll PDF". Hidden for now, our team loads the lists: the screens,
  /// upload code and database functions stay in place.
  static const bool rollUpload = false;

  /// Ticking who has voted on polling day ("Mark who voted") and the counts for
  /// that day on a booth's page. Hidden for now: the screen, table and database
  /// functions stay in place.
  static const bool pollingDay = false;

  /// Voters are made up on the phone for everyone, each with their own part;
  /// the real voter lists are neither read nor written, and nothing on screen
  /// says so. Follows the one switch in app_environment.dart: made up on dev,
  /// the real voters list on prod.
  static const bool voterDemo = !isProd;
}
