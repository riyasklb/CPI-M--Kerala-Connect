-- Influence tree: the family circle now also says which member of this
-- family does the influencing ("by_member_id"), so the app can draw it on
-- that member's branch. Tharavad data stays in the database but the app no
-- longer shows it for now.

create or replace function public.voter_family_circle(p_household_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_part uuid := private.family_area(p_household_id);
  v_out jsonb;
begin
  v_out := jsonb_build_object(
    'family', private.family_json(p_household_id),
    'tharavad', null,
    'related', '[]'::jsonb,
    'influencers', private.influencers_json(array[p_household_id]),
    'influences', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', i.id, 'note', i.note, 'by_member', v.name_ml, 'by_member_id', v.id,
               'family', private.family_json(i.household_id),
               'target', (select t.name_ml from public.voters t where t.household_id = i.household_id and t.epic = i.target_epic limit 1))
             order by i.created_at)
      from public.voter_influences i
      join public.voters v on v.ac_part_id = i.influencer_part_id and v.epic = i.influencer_epic
      where v.household_id = p_household_id), '[]'::jsonb)
  );
  insert into public.voter_access_log (action, ac_part_id, filters, row_count)
  values ('family_circle', v_part, jsonb_build_object('household', p_household_id), 1);
  return v_out;
end $$;
