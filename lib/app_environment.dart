/// THE ONE SWITCH: which database the app uses.
///
///   AppEnv.dev   test database, made-up voters, test logins
///   AppEnv.prod  live database, the real voters list
///
/// Change this one word, then stop the app and start it again (a hot reload
/// is not enough). Everything else follows from it.
const AppEnv appEnv = AppEnv.prod;

enum AppEnv { dev, prod }

const bool isProd = appEnv == AppEnv.prod;

/// The address and key of each database. The publishable key is meant to be
/// in the app: the database's own rules decide what each person sees. Never
/// put a secret or service_role key here.
class AppEnvironment {
  const AppEnvironment._({required this.url, required this.publishableKey});

  final String url;
  final String publishableKey;

  static const AppEnvironment _dev = AppEnvironment._(
    url: 'https://wahhcokdvvqsshifqail.supabase.co',
    publishableKey: 'sb_publishable_BFAxF8uwPvAcM_TbqGwwsQ_1t5uEXvL',
  );

  static const AppEnvironment _prod = AppEnvironment._(
    url: 'https://nwxaalzjnvtwmwrddqqq.supabase.co',
    publishableKey: 'sb_publishable_2293BTUXJ74-jE4o3rjltA_pZwjjFkL',
  );

  static const AppEnvironment current = isProd ? _prod : _dev;

  /// False while the chosen database is not filled in above: the app then says
  /// so and stops, and never falls back to the test database.
  bool get ready => url.isNotEmpty && publishableKey.isNotEmpty;
}
