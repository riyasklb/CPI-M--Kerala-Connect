-- Booths & wards admins may add an official source (title, publisher, link)
-- so a verifier can cite the document that confirms a ward–booth link.
-- They cannot edit or delete sources; the State office still can.
create policy "Area admins add sources" on public.data_sources
  for insert to authenticated
  with check (
    cardinality((select private.geo_ac_ids())::uuid[]) > 0
    or cardinality((select private.geo_local_body_ids())::uuid[]) > 0
  );
