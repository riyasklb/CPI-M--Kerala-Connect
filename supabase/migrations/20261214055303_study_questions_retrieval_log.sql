-- How close the best library passage was, and the search query used, so the
-- library-match threshold can be tuned from real questions.
alter table public.study_questions
  add column if not exists best_similarity real,
  add column if not exists search_text text;

-- Developer test helpers (database owner only; use the Vault secret):
--   select private.study_diag('{"diag":"gen","prompt":"Say OK"}');
--   select private.study_ask_test('<member uuid>', 'question');
-- Replies land in net._http_response.
