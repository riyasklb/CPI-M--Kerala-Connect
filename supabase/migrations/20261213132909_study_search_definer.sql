alter function public.study_search(text, text, int) security definer;
revoke execute on function public.study_search(text, text, int) from anon, public;
grant execute on function public.study_search(text, text, int) to authenticated;
