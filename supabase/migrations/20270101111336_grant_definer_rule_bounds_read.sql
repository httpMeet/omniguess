-- Phase 4C.5.1 — Narrow column-level read grant for anonymization lifecycle validation
--
-- When private.trg_anonymize_deleted_user() or private.trg_anonymize_deleted_guest()
-- expires an active session during account/guest deletion,
-- private.validate_game_session_lifecycle() (SECURITY INVOKER) checks rule_version.max_guesses.
-- Grant omniguess_definer ONLY SELECT (version, max_guesses) + narrow RLS policy.

GRANT SELECT (version, max_guesses)
  ON TABLE private.game_rule_versions TO omniguess_definer;

CREATE POLICY game_rule_versions_definer_select
  ON private.game_rule_versions
  FOR SELECT
  TO omniguess_definer
  USING (true);
