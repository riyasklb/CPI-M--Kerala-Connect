-- 14 Dec 2026: a fourth kind of answer, 'ai': when the party library and the
-- web have nothing, the assistant answers from its own general knowledge,
-- shown as having no sources and possibly wrong (owner's request: "give
-- result like ChatGPT").
alter table public.study_questions drop constraint study_questions_mode_check;
alter table public.study_questions add constraint study_questions_mode_check
  check (mode = any (array['library', 'web', 'ai', 'not_found', 'error']));
