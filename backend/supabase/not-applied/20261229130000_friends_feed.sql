-- Friends' achievements (2026-12-29): what somebody chose to show their friends, the hearts and comments under it, and what is
-- new for them. A post has a column for each thing it may hold, and none for a position, a way, a start, a heart rate or the
-- time of day. Nobody reads or writes these tables by hand: everything goes through the functions below, and those ask every
-- time what the two people are to each other. It needs the files before it (its functions replace those of number 4).

-- 1. The tables.
create table public.posts (
  id uuid primary key default gen_random_uuid(),
  author uuid not null references public.profiles(id) on delete cascade,
  -- What it is about, as the author's phone numbers it, so that one outing is shared once. Only the author reads it.
  mark uuid not null,
  kind text not null check (kind in ('outing', 'record', 'badge', 'streak', 'week')),
  sport text check (sport in ('run', 'walk', 'hike', 'ride')),
  metres int check (metres between 1 and 20000000),
  seconds int check (seconds between 1 and 2678400),
  climb int check (climb between 1 and 200000),
  -- The name of a public place. Never two numbers that are a position.
  place text check (char_length(place) between 1 and 120 and place !~ '\d\.\d{3,}\s*[,;/ ]\s*-?\d{1,3}\.\d{3,}'),
  badge text check (badge ~ '^[A-Za-z0-9]{1,40}$'),
  record text check (record ~ '^[A-Za-z0-9]{1,40}$'),
  amount int check (amount between 1 and 100000),
  day date not null,
  words text check (char_length(words) between 1 and 140),
  created_at timestamptz not null default now(),
  unique (author, mark),
  constraint posts_say_something check (case kind
    when 'outing' then sport is not null and coalesce(metres, seconds) is not null
    when 'record' then sport is not null and record is not null and coalesce(metres, seconds, climb) is not null
    when 'badge' then badge is not null
    else amount is not null end)
);
create index posts_author_at on public.posts (author, created_at desc, id desc);

-- One sign a person and post: a heart, or one of the other three.
create table public.post_reactions (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  sign text not null check (sign in ('heart', 'clap', 'peak', 'sun')),
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);
create index post_reactions_user on public.post_reactions (user_id);

create table public.post_comments (
  id uuid primary key,
  post_id uuid not null references public.posts(id) on delete cascade,
  author uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 300),
  created_at timestamptz not null default now()
);
create index post_comments_post_at on public.post_comments (post_id, created_at);
create index post_comments_author on public.post_comments (author);

-- Until when somebody has seen what is new for them.
create table private.notices_seen (user_id uuid primary key references public.profiles(id) on delete cascade, until timestamptz not null);
-- What each account did here in the last day, for the limits. Taking something back does not free them.
create table private.feed_ledger (user_id uuid not null, what text not null, at timestamptz not null default now());
create index feed_ledger_user_at on private.feed_ledger (user_id, what, at);
select cron.schedule('cursive-feed-ledger', '27 * * * *', $job$ delete from private.feed_ledger where at < now() - interval '1 day' $job$);

-- Shut to everyone, with the rule of the second step on top like on every other table (attack test 8 counts the ones without).
alter table public.posts enable row level security;
alter table public.post_reactions enable row level security;
alter table public.post_comments enable row level security;
revoke all on public.posts, public.post_reactions, public.post_comments from anon, authenticated;
create policy second_step on public.posts as restrictive for all to authenticated
  using ((select private.through())) with check ((select private.through()));
create policy second_step on public.post_reactions as restrictive for all to authenticated
  using ((select private.through())) with check ((select private.through()));
create policy second_step on public.post_comments as restrictive for all to authenticated
  using ((select private.through())) with check ((select private.through()));

-- 2. Who sees what.
create function private.friends_of(who uuid) returns setof uuid
language sql stable security definer set search_path = '' as $$
  select case when f.requester = who then f.addressee else f.requester end from public.friendships f
  where f.status = 'accepted' and who in (f.requester, f.addressee);
$$;
create function private.sees_post(one uuid, who uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.posts p where p.id = one
    and (p.author = who or (private.is_friend(p.author, who) and not private.blocked(p.author, who))));
$$;
-- A person as `me` may see them. A friend's friend can be somebody I do not know: then without their photo, and without their
-- name where they do not want to be found (the switch says that only friends and people in their plans see them).
create function private.person_for(who uuid, me uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', p.id)
    || case when p.id = me or private.knows(p.id, me) then jsonb_build_object('handle', p.handle::text, 'name', p.name, 'avatar_path', p.avatar_path)
            when p.findable then jsonb_build_object('handle', p.handle::text, 'name', p.name)
            else '{}'::jsonb end
  from public.profiles p where p.id = who;
$$;
-- What a post says, column by column: a new column is not shown before it stands here.
create function private.feat_json(p public.posts) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_strip_nulls(jsonb_build_object('id', p.id, 'kind', p.kind, 'sport', p.sport, 'metres', p.metres, 'seconds', p.seconds,
    'climb', p.climb, 'place', p.place, 'badge', p.badge, 'record', p.record, 'count', p.amount, 'day', p.day, 'words', p.words));
$$;
-- A post as `me` sees it. Whoever is blocked, by either of the two, is neither shown nor counted.
create function private.post_json(one uuid, me uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select private.feat_json(p) || jsonb_strip_nulls(jsonb_build_object(
    'at', p.created_at, 'author', private.person_for(p.author, me), 'mark', case when p.author = me then p.mark end,
    'signs', (select jsonb_object_agg(x.sign, x.n) from (select r.sign, count(*) as n from public.post_reactions r
                where r.post_id = p.id and not private.blocked(r.user_id, me) group by r.sign) x),
    'mine', (select r.sign from public.post_reactions r where r.post_id = p.id and r.user_id = me),
    'comments', (select count(*) from public.post_comments c where c.post_id = p.id and not private.blocked(c.author, me))))
  from public.posts p where p.id = one;
$$;
create function private.comment_json(one uuid, me uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'author', private.person_for(c.author, me), 'text', c.body, 'at', c.created_at)
  from public.post_comments c where c.id = one;
$$;
-- A limit for a minute and for a day. Two questions at the same moment wait for each other, so neither slips past the count. The
-- two refusals differ, since the app says how long to wait.
create function private.pace(who uuid, thing text, a_minute int, a_day int) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(who::text || thing, 0));
  if (select count(*) from private.feed_ledger l where l.user_id = who and l.what = thing and l.at > now() - interval '1 day') >= a_day then
    raise exception 'enough for today';
  end if;
  if (select count(*) from private.feed_ledger l where l.user_id = who and l.what = thing and l.at > now() - interval '1 minute') >= a_minute then
    raise exception 'slow down';
  end if;
  insert into private.feed_ledger (user_id, what) values (who, thing);
end $$;
revoke all on function private.friends_of(uuid), private.sees_post(uuid, uuid), private.person_for(uuid, uuid), private.feat_json(public.posts),
  private.post_json(uuid, uuid), private.comment_json(uuid, uuid), private.pace(uuid, text, int, int) from public, anon, authenticated;

-- 3. Showing something, and taking it back. Only the names below are read: whatever else a changed app sends is dropped.
create function public.share_post(post jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); same uuid; one uuid; done date; spot text; said text;
begin
  if uid is null then raise exception 'not signed in'; end if;
  if octet_length(post::text) > 4000 then raise exception 'too long'; end if;
  same := (post ->> 'mark')::uuid; done := (post ->> 'day')::date;
  spot := nullif(btrim(post ->> 'place'), ''); said := nullif(btrim(post ->> 'words', E' \t\r\n'), '');
  -- The answer to the first tap got lost on its way: it is there already.
  select p.id into one from public.posts p where p.author = uid and p.mark = same;
  if one is not null then return private.post_json(one, uid); end if;
  if done is null or done < current_date - 7300 or done > current_date + 1 then raise exception 'no such day'; end if;
  if not private.clean(concat_ws(' ', spot, said)) then raise exception 'not allowed here'; end if;
  perform private.pace(uid, 'post', 10, 10);
  insert into public.posts (author, mark, kind, sport, metres, seconds, climb, place, badge, record, amount, day, words)
    values (uid, same, post ->> 'kind', post ->> 'sport', round((post ->> 'metres')::numeric)::int, round((post ->> 'seconds')::numeric)::int,
            round((post ->> 'climb')::numeric)::int, spot, post ->> 'badge', post ->> 'record', (post ->> 'count')::int, done, said)
    on conflict (author, mark) do nothing;
  select p.id into one from public.posts p where p.author = uid and p.mark = same;
  return private.post_json(one, uid);
end $$;
create function public.take_back_post(post uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  delete from public.posts p where p.id = post and p.author = auth.uid();
end $$;

-- 4. My friends' and my own, the newest first, a page at a time. "next" says where the following page begins; it is made here,
--    because a phone loses the last digits of a time.
create function public.friends_feed(before text default null, most int default 20) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid(); circle uuid[]; n int := least(greatest(coalesce(most, 20), 1), 50); t timestamptz; i uuid; found_ids uuid[]; further text;
begin
  if uid is null then raise exception 'not signed in'; end if;
  if before is not null then t := split_part(before, '_', 1)::timestamptz; i := split_part(before, '_', 2)::uuid; end if;
  circle := array(select f from private.friends_of(uid) f where not private.blocked(f, uid)) || uid;
  found_ids := array(select p.id from public.posts p where p.author = any (circle) and (t is null or (p.created_at, p.id) < (t, i))
                     order by p.created_at desc, p.id desc limit n + 1);
  -- One more than asked for was there: the page ends with the last one shown.
  if cardinality(found_ids) > n then
    found_ids := found_ids[1:n];
    select to_char(p.created_at at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') || '_' || p.id into further from public.posts p where p.id = found_ids[n];
  end if;
  return jsonb_build_object('next', further, 'posts',
    (select coalesce(jsonb_agg(private.post_json(x.id, uid) order by x.k), '[]'::jsonb) from unnest(found_ids) with ordinality x (id, k)));
end $$;
-- One post with its comments, the oldest first, and who gave which sign. Null when it is gone, or not for me: nobody learns which.
create function public.one_post(post uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not signed in'; end if;
  if not private.sees_post(post, uid) then return null; end if;
  return jsonb_build_object('post', private.post_json(post, uid),
    'comments', (select coalesce(jsonb_agg(private.comment_json(x.id, uid) order by x.created_at, x.id), '[]'::jsonb) from (
        select c.id, c.created_at from public.post_comments c where c.post_id = post and not private.blocked(c.author, uid)
        order by c.created_at desc, c.id desc limit 200) x),
    'people', (select coalesce(jsonb_agg(jsonb_build_object('sign', x.sign, 'person', private.person_for(x.user_id, uid)) order by x.created_at desc, x.user_id), '[]'::jsonb) from (
        select r.user_id, r.sign, r.created_at from public.post_reactions r where r.post_id = post and not private.blocked(r.user_id, uid)
        order by r.created_at desc, r.user_id limit 100) x));
end $$;

-- 5. A heart, or one of the other signs; without one it is taken away. The answer is the post as it stands now.
create function public.react_to_post(post uuid, given text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not signed in'; end if;
  if not private.sees_post(post, uid) then raise exception 'post not found'; end if;
  perform private.pace(uid, 'sign', 40, 1000);
  if given is null then
    delete from public.post_reactions r where r.post_id = post and r.user_id = uid;
  else
    insert into public.post_reactions (post_id, user_id, sign) values (post, uid, given)
      on conflict (post_id, user_id) do update set sign = excluded.sign;
  end if;
  return private.post_json(post, uid);
end $$;
-- A comment: the same words are refused as in a chat. Its number comes from the phone, so that a second try does not say it twice.
create function public.comment_on_post(post uuid, comment uuid, said text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); w text := btrim(said, E' \t\r\n');
begin
  if uid is null then raise exception 'not signed in'; end if;
  if w is null or char_length(w) not between 1 and 300 then raise exception 'too long'; end if;
  if not private.clean(w) then raise exception 'not allowed here'; end if;
  if not private.sees_post(post, uid) then raise exception 'post not found'; end if;
  if not exists (select 1 from public.post_comments c where c.id = comment) then
    perform private.pace(uid, 'comment', 10, 200);
    if (select count(*) from public.post_comments c where c.post_id = post) >= 500 then raise exception 'too many comments'; end if;
    insert into public.post_comments (id, post_id, author, body) values (comment, post, uid, w) on conflict (id) do nothing;
  end if;
  -- A number that somebody else's comment has.
  if not exists (select 1 from public.post_comments c where c.id = comment and c.post_id = post and c.author = uid) then raise exception 'try again'; end if;
  return private.comment_json(comment, uid);
end $$;
-- Whoever wrote it takes it away, and whoever's post it stands under.
create function public.delete_comment(comment uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  delete from public.post_comments c using public.posts p where c.id = comment and p.id = c.post_id and auth.uid() in (c.author, p.author);
end $$;

-- 6. What is new for me: signs and comments on what I showed, the author's answer where I had commented, who asks to be friends, who
--    asks me along, who comes to a plan of mine. Nothing of it is kept a second time: it is read from what is there, so what
--    was taken back, blocked or deleted is not in it either.
create function public.my_notices() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := auth.uid(); seen timestamptz;
begin
  if uid is null then raise exception 'not signed in'; end if;
  select s.until into seen from private.notices_seen s where s.user_id = uid;
  return (
    with news (id, kind, person, post, plan, sign, said, at) as (
      select 'heart ' || r.post_id || ' ' || r.user_id, 'heart', r.user_id, r.post_id, null::uuid, r.sign, null::text, r.created_at
        from public.post_reactions r join public.posts p on p.id = r.post_id where p.author = uid and r.user_id <> uid
      union all
      select 'comment ' || c.id, 'comment', c.author, c.post_id, null, null, left(c.body, 140), c.created_at
        from public.post_comments c join public.posts p on p.id = c.post_id
        where c.author <> uid and (p.author = uid or (p.author = c.author and private.sees_post(p.id, uid)
          and exists (select 1 from public.post_comments m where m.post_id = p.id and m.author = uid and m.created_at < c.created_at)))
      union all
      select 'request ' || f.id, 'request', f.requester, null, null, null, null, f.created_at
        from public.friendships f where f.addressee = uid and f.status = 'pending'
      union all
      select 'invite ' || m.plan_id, 'invite', g.owner, null, m.plan_id, null, null, m.updated_at
        from public.plan_members m join public.plans g on g.id = m.plan_id
        where m.user_id = uid and m.rsvp = 'invited' and g.owner <> uid and g.starts_at > now() - interval '1 day'
      union all
      select 'coming ' || m.plan_id || ' ' || m.user_id, 'coming', m.user_id, null, m.plan_id, null, null, m.updated_at
        from public.plan_members m join public.plans g on g.id = m.plan_id
        where g.owner = uid and m.user_id <> uid and m.rsvp = 'in' and g.starts_at > now() - interval '1 day'),
    latest as (select e.* from news e where e.at > now() - interval '60 days' and not private.blocked(e.person, uid) order by e.at desc, e.id limit 60)
    select jsonb_build_object('mark', max(l.at), 'notices', coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        'id', l.id, 'kind', l.kind, 'person', private.person_for(l.person, uid), 'sign', l.sign, 'text', l.said, 'at', l.at,
        'new', l.at > coalesce(seen, '-infinity'::timestamptz),
        'post', (select private.feat_json(p) from public.posts p where p.id = l.post),
        'plan', (select jsonb_build_object('id', g.id, 'place', g.place_name, 'starts', g.starts_at) from public.plans g where g.id = l.plan)))
      order by l.at desc, l.id), '[]'::jsonb))
    from latest l);
end $$;
-- Seen as far as `mark`, which `my_notices` gave: what came in the meantime stays new. Never back, and never into the future.
create function public.saw_notices(mark timestamptz) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not signed in'; end if;
  if mark is null then return; end if;
  insert into private.notices_seen as s (user_id, until) values (uid, least(mark, now()))
    on conflict (user_id) do update set until = greatest(s.until, excluded.until);
end $$;

revoke all on function public.share_post(jsonb), public.take_back_post(uuid), public.friends_feed(text, int), public.one_post(uuid), public.react_to_post(uuid, text),
  public.comment_on_post(uuid, uuid, text), public.delete_comment(uuid), public.my_notices(), public.saw_notices(timestamptz) from public, anon;
grant execute on function public.share_post(jsonb), public.take_back_post(uuid), public.friends_feed(text, int), public.one_post(uuid), public.react_to_post(uuid, text),
  public.comment_on_post(uuid, uuid, text), public.delete_comment(uuid), public.my_notices(), public.saw_notices(timestamptz) to authenticated;

-- 7. When two people stop being friends, each other's posts are out of sight at once (section 2 asks every time). What each wrote or
--    tapped under the other's goes for good. A block ends the friendship, so it does the same.
create function private.on_friends_no_more() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if private.is_friend(old.requester, old.addressee) then return null; end if;
  delete from public.post_reactions r using public.posts p where p.id = r.post_id
    and ((p.author = old.requester and r.user_id = old.addressee) or (p.author = old.addressee and r.user_id = old.requester));
  delete from public.post_comments c using public.posts p where p.id = c.post_id
    and ((p.author = old.requester and c.author = old.addressee) or (p.author = old.addressee and c.author = old.requester));
  return null;
end $$;
revoke all on function private.on_friends_no_more() from public, anon, authenticated;
create trigger friendships_end after delete on public.friendships for each row execute function private.on_friends_no_more();

-- 8. "Maya comes along" needs to know when she said so: until now the time stayed that of the invitation. The server alone sets it.
create function private.answered_now() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;
revoke all on function private.answered_now() from public, anon, authenticated;
create trigger plan_members_answered before update of rsvp on public.plan_members for each row
  when (new.rsvp is distinct from old.rsvp) execute function private.answered_now();
revoke update (updated_at) on public.plan_members from authenticated;

-- 9. A post and a comment can be reported (App Store guideline 1.2), by whoever sees them. The server keeps its own copy, also when the
--    post is taken back. The rest is as in number 4.
alter table public.reports add column post_id uuid references public.posts(id) on delete set null,
  add column comment_id uuid references public.post_comments(id) on delete set null;
grant insert (post_id, comment_id) on public.reports to authenticated;
create or replace function private.on_report() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.target_user is null and new.message_id is null and new.plan_id is null and new.post_id is null and new.comment_id is null then
    raise exception 'a report names somebody or something';
  end if;
  if num_nonnulls(new.message_id, new.post_id, new.comment_id) > 1 then raise exception 'one thing in one report'; end if;
  if (select count(*) from public.reports r where r.reporter = new.reporter and r.created_at > now() - interval '1 day') >= 20 then
    raise exception 'too many reports today';
  end if;
  new.body_copy := null;
  if new.message_id is not null then
    select m.body, m.sender, m.plan_id into new.body_copy, new.target_user, new.plan_id from public.messages m
      where m.id = new.message_id and private.is_active_member(m.plan_id, new.reporter);
    if new.body_copy is null then raise exception 'message not found'; end if;
  elsif new.post_id is not null then
    select (private.feat_json(p) - 'id')::text, p.author into new.body_copy, new.target_user from public.posts p
      where p.id = new.post_id and private.sees_post(p.id, new.reporter);
    if new.body_copy is null then raise exception 'post not found'; end if;
  elsif new.comment_id is not null then
    select c.body, c.author into new.body_copy, new.target_user from public.post_comments c
      where c.id = new.comment_id and private.sees_post(c.post_id, new.reporter);
    if new.body_copy is null then raise exception 'comment not found'; end if;
  end if;
  return new;
end $$;

-- 10. The copy of one's own data has what one showed, tapped and wrote here. The rest is as in number 4.
create or replace function public.my_data() returns jsonb
language sql stable security definer set search_path = '' as $$
  select case when auth.uid() is null then null else jsonb_build_object(
    'account', (select jsonb_build_object('email', u.email, 'created', u.created_at, 'last_sign_in', u.last_sign_in_at, 'signs_in_with', u.raw_app_meta_data -> 'providers') from auth.users u where u.id = auth.uid()),
    'profile', (select to_jsonb(p) from public.profiles p where p.id = auth.uid()),
    'home_area', (select x.home_area from public.profile_private x where x.user_id = auth.uid()),
    'friends', (select coalesce(jsonb_agg(jsonb_build_object(
                  'username', case when f.status = 'accepted' or f.addressee = auth.uid() then p.handle::text end,
                  'name', case when f.status = 'accepted' or f.addressee = auth.uid() then p.name end, 'status', f.status, 'since', f.created_at)), '[]') from public.friendships f
                join public.profiles p on p.id = case when f.requester = auth.uid() then f.addressee else f.requester end where auth.uid() in (f.requester, f.addressee)),
    'blocked', (select coalesce(jsonb_agg(to_jsonb(b)), '[]') from public.my_blocks() b),
    'plans_you_host', (select coalesce(jsonb_agg(to_jsonb(pl) - 'invite_code'), '[]') from public.plans pl where pl.owner = auth.uid()),
    'plans_you_are_in', (select coalesce(jsonb_agg(jsonb_build_object('plan', m.plan_id, 'place', pl.place_name, 'starts', pl.starts_at, 'answer', m.rsvp)), '[]') from public.plan_members m join public.plans pl on pl.id = m.plan_id where m.user_id = auth.uid()),
    'messages_you_sent', (select coalesce(jsonb_agg(jsonb_build_object('plan', m.plan_id, 'text', m.body, 'sent', m.created_at) order by m.created_at), '[]') from public.messages m where m.sender = auth.uid()),
    'shared_with_friends', (select coalesce(jsonb_agg(private.feat_json(p) || jsonb_build_object('shared', p.created_at) order by p.created_at), '[]') from public.posts p where p.author = auth.uid()),
    'reactions_you_gave', (select coalesce(jsonb_agg(jsonb_build_object('post', r.post_id, 'sign', r.sign, 'given', r.created_at) order by r.created_at), '[]') from public.post_reactions r where r.user_id = auth.uid()),
    'comments_you_wrote', (select coalesce(jsonb_agg(jsonb_build_object('post', c.post_id, 'text', c.body, 'sent', c.created_at) order by c.created_at), '[]') from public.post_comments c where c.author = auth.uid()),
    'reports_you_sent', (select coalesce(jsonb_agg(jsonb_build_object('reason', r.reason, 'sent', r.created_at)), '[]') from public.reports r where r.reporter = auth.uid()),
    'second_step_since', (select min(f.created_at) from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified'),
    'signed_in_on', (select coalesce(jsonb_agg(jsonb_build_object('device', s.device, 'since', s.started, 'last_used', s.seen)), '[]') from public.my_sessions() s)
  ) end;
$$;

-- 11. Deleting an account takes posts, signs, comments and what was seen with it (the tables' own rule), and here the counted ones.
--     The rest is as in number 4.
create or replace function public.delete_account() returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not signed in'; end if;
  delete from private.join_attempts where user_id = uid;
  delete from private.plan_ledger where user_id = uid;
  delete from private.find_attempts where user_id = uid;
  delete from private.ask_ledger where user_id = uid;
  delete from private.feed_ledger where user_id = uid;
  -- The log belongs to the sign-in server: whatever happens there, also when it is so long that the time runs out, the account goes.
  begin delete from auth.audit_log_entries e where e.payload ->> 'actor_id' = uid::text; exception when others or query_canceled then null; end;
  delete from auth.users where id = uid;
end $$;
