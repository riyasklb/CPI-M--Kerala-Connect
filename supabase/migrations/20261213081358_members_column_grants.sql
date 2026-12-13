-- Members can read only these columns of the members they can see. Email,
-- address, blood group and education come through member_details() for the
-- member and their secretaries.
revoke select on public.members from authenticated;
grant select (id, user_id, full_name, phone, occupation, member_since, home_branch_id,
              membership_number, is_demo, created_at, status, status_note, updated_at,
              birth_date, photo_path)
  on public.members to authenticated;
