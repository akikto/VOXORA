/// Shows the server that a person, not a script, is making an account or
/// asking for one back. The server's sign-in refuses a new account without a
/// fresh token once CAPTCHA protection is turned on in Supabase.
abstract interface class HumanCheck {
  /// A token that can be used once, within five minutes. Null when the check
  /// could not be done or the person closed it.
  Future<String?> token();
}
