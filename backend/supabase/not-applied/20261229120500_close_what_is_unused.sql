-- The app writes to nothing here yet, and through it one account could fill the database (a trip's route has no size). Each
-- opens again with its feature, with limits like those for plans, and with update only for the columns that had it (harden_access,
-- lines 13 to 21; saves_blocks_reports_pro_storage, line 22), never for a whole table: the rules check plan_id only when a row
-- is added. For trips: "grant insert on public.trips to authenticated; grant update (visibility, hide_place, photo_paths) on
-- public.trips to authenticated;"
-- This also takes back the rights that were given for single columns.
revoke insert, update on public.trips, public.patches, public.saves, public.plan_options, public.plan_votes, public.plan_cars, public.plan_seats,
  public.plan_items, public.plan_locations, public.crews, public.crew_members from authenticated;
-- "for all": a file could otherwise be put into avatars and then moved over.
create policy cursive_files_only_avatars on storage.objects as restrictive for all to authenticated using (true) with check (bucket_id = 'avatars');

-- Live changes are not used either (the app asks again by itself), and a deleted row's number went to everyone who listens.
alter publication supabase_realtime drop table public.messages, public.plan_members, public.plan_options, public.plan_votes, public.plan_cars,
  public.plan_seats, public.plan_items, public.plan_locations;
