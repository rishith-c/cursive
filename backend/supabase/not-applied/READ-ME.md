# Changes for the server, written and not applied

Claude wrote these files. Other Claude sessions read them twice and tried to break them. They have never been run, because there
is no Postgres on this Mac. What the readers found is mended, or it stands below under "What stays open". Reading is not running:
the first run can still show a mistake.

None of these files is on the server. The database there is live and has no test copy. So first Mario has to say yes, and Mario and
Rishith have to talk about it.

How to apply them:
1. Look first. The questions for that are below. They only read.
2. Take one file at a time, in the order of the table. Apply it as a migration with the Supabase connector. Never use
   `supabase db push`.
3. Save it under `backend/supabase/migrations`, with the version that Supabase gives it.
4. Run every attack test. Only then take the next file.

| Order | File | What it does | Until then |
|---|---|---|---|
| 1 | `20261229120000_friends_meet.sql` | Two people who ask each other become friends at once, with one entry | One of them still has to say yes, and the pair can stand there twice |
| 2 | `20261229120100_join_when_full.sql` | In a full plan (40 people) whoever is in it still opens its link, and those who said no take no place | Someone who is in it already is told that the plan is full |
| 3 | `20261229120200_times_are_the_servers.sql` | The server alone sets the time of a message and of a request, and the code of an invitation. A request taken back still counts for the day's 30 | A changed app could send a false time, get round the limits and hide later messages |
| 4 | `20261229120300_safety.sql` | What the security check found, below | See below |
| 5 | `20261229120350_no_passwords.sql` | Nobody but the reviewer's account can have a password, nobody can change an account's address, nor tie a Google or Apple account with another address to it | Whoever read somebody's mail once can leave a password, their own address or their own sign-in behind and come back with it |
| 6 | `20261229120400_second_step.sql` | Whoever turned on two-step sign-in is let in only with both codes. After ten wrong ones it stays shut for a day. A phone that was signed out is out at once. The server keeps when both steps were last used, so that support can look | The app hides the switch; a phone signed out from another one stays in for up to an hour |
| 7 | `20261229120500_close_what_is_unused.sql` | Closes eleven tables, the trip photos and the live changes, which the app does not use yet | One account could fill the database through them |
| 8 | `20261229120600_old_plans_go.sql` | Shared plans, with their chat, are deleted 30 days after their start. **It deletes for good** | Whoever was in a plan with you can years later still get your new name, photo and the chat |
| 9 | `20261229130000_friends_feed.sql` | Friends' achievements: what somebody chose to show, hearts, comments and what is new. Nothing of a position, a way or a heart rate has a place in it. It also sets the time of an answer to a plan, and takes reports of posts and comments | The app says that nothing is there yet, and hides "Share with friends" |

**Number 4, the most important first:**
1. Someone who was reported can delete their account. Today that fails, and Apple requires that it works.
2. Someone blocked no longer comes back into the plan with a second account and the old link. The price: after a block every plan
   of that host that can still be joined has a new link. Whoever has not opened theirs yet needs the new one.
3. An account number no longer gives the name behind it (by blocking it, or by a request and the copy of one's data).
4. Usernames have no capital letters any more: a capital I looks like a small l.
5. A plan, a day of messages and the photos of one person have a limit.
6. Usernames can be tried only 60 times an hour.
7. Deleting an account also takes the email address out of the sign-in log.
8. Somebody you blocked no longer reads that you go to a third person's plan.

## Look first (these only read)

Before number 1, three questions:

    select has_table_privilege('postgres','auth.users','trigger') and has_table_privilege('postgres','auth.sessions','trigger')
       and has_table_privilege('postgres','auth.identities','trigger')
       and has_table_privilege('postgres','auth.sessions','delete') and has_table_privilege('postgres','auth.audit_log_entries','delete')
       and has_table_privilege('postgres','auth.mfa_factors','select') and has_table_privilege('postgres','auth.mfa_challenges','select');
    select tablename from pg_publication_tables where pubname = 'supabase_realtime';
    select setconfig from pg_db_role_setting where setrole = 'authenticator'::regrole;

The first has to say `true`. The second has to name all eight tables that stand in the last two lines of number 7. The third must
not name `pgrst.db_pre_request`. If one of them says something else, stop and find out why.

Before number 4 both have to give 0:

    select count(*) from public.plans where octet_length(details::text) > 262144 or char_length(place_name) > 200 or char_length(place_ref) > 200
       or place_lat not between -85 and 85 or place_lon not between -180 and 180;
    select count(*) from public.profiles where handle::text <> lower(handle::text);

If the first does not, the host of such a plan could no longer move it, and could block nobody at all until a day after it: raise
the limit in the file, or correct those rows. If the second does not, look at those people first: the file writes their usernames
in small letters, and the word filter could refuse one of them and stop the file.

Before number 5 this has to give 0, because its rule looks only at new rows:

    select count(*) from auth.identities i join auth.users u on u.id = i.user_id where i.provider not in ('email', 'phone')
       and u.email <> '' and lower(u.email) is distinct from lower(i.identity_data ->> 'email');

If it does not, look at those accounts first. Number 5 leaves a sign-in that is there already as it is.

Before number 9 this has to give one row, `true`, and the second has to give 0:

    select exists (select 1 from pg_proc f join pg_namespace n on n.oid = f.pronamespace where n.nspname = 'private' and f.proname = 'through')
       and to_regclass('private.ask_ledger') is not null and to_regclass('private.find_attempts') is not null;
    select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
       where n.nspname in ('public', 'private') and c.relname in ('posts', 'post_reactions', 'post_comments', 'feed_ledger', 'notices_seen');

The first says that numbers 3, 4 and 6 are in: number 9 replaces three functions of number 4 (reports, the copy of one's data, deleting
an account) with the same ones and a little more. If one of those three is changed on the server in the meantime, change it here too.

## Tests

From number 4 on the four tests in `changed-tests` take the place of the older ones with the same names. Until number 7 is in,
their lines with "closed until the app does" still say ALLOWED, and three lines of attack_2 differ for the same reason: 03 says 1,
22c says 11, 33 says 2. `attack_7_safety.sql` goes to `backend/supabase/tests` with numbers 4 and 5 (its lines 24, 31 and 34 need
number 5), `attack_8_second_step.sql` with number 6. `attack_9_friends_feed.sql` goes there with number 9. After number 9 run
attack_8 once more: its line 21 counts the tables without the rule of the second step, and there are three new ones.

**Look once by hand:**
- After number 4 report a test account. Then delete that account in the app. That has to work.
- After number 5 sign up with a new email address, sign in as the reviewer and, as soon as they are on, once with Google and once
  with Apple. A mistake there would stop every sign-up.
- After number 6 turn the switch on and sign out. Sign in again: it must ask for the second code. Type a wrong code once, then the
  right one. With a key from the emailed code alone, `POST rest/v1/rpc/my_data` has to answer 403 "second step needed". Then turn
  the switch off.
- After number 6 the places search has to work without an account.
- After number 9 two test accounts that are friends: one shows an outing (Summary, "Share with friends"), the other gives a heart and
  a comment. The first one's bell has a blue dot. Look at the row in `public.posts`: no position, no way, no time of day in it.
  Then the first takes it back, and the other's page is empty after it is pulled down.

**With number 8** the privacy text needs one more sentence: "Shared plans and their messages are deleted 30 days after the plan."
Put it into `ios/Cursive/Resources/Words/privacy.txt`, under "How long we keep it". Then run `python3 scripts/web.py` in the
folder `ios`.

**With number 9** the privacy text and Apple's privacy answers have to say it. Both are written already (`privacy.txt`, "What you
show your friends", and `docs/app-store.md`, "Privacy answers"): the answers have to be typed in at Apple before that version is sent.

## The way back

**Number 5**, if nobody can sign up any more, or come in with Google or Apple:

    drop function private.no_password() cascade; drop function private.same_address() cascade; drop function private.same_person() cascade;

**Number 6**, if questions to the server fail (it stands in front of every one, the places search too):

    alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';
    create or replace function private.through() returns boolean language sql stable security definer set search_path = '' as $$ select true $$;
    create or replace function public.second_step_enforced() returns boolean language sql immutable set search_path = '' as $$ select false $$;

If nobody can sign in, or gets past the second code:

    drop function private.not_today() cascade; drop function private.not_by_luck() cascade; select cron.unschedule('cursive-half-done');

**Number 9**, if something is wrong with it. This shuts it, deletes nothing, and the app says again that nothing is there yet:

    drop function public.friends_feed(text, int), public.my_notices(), public.share_post(jsonb);

## Settings in the Supabase dashboard

| Where | Now | Better | When |
|---|---|---|---|
| Authentication, Email: length of the code | 6 | 8 | once the new version is in the store; older ones take only six |
| Authentication, Email: how long a code is good | 1 hour | 10 minutes, with the new text in `backend/supabase/emails/code.html` | any time |
| Authentication, Emails: security notices (address changed, a sign-in linked, second step added or removed) | look | on, so that the owner hears of it at once | with number 6 |
| Authentication, Multi-factor: codes from an app | look | on | with number 6 |
| Authentication, Sign In / Providers: "Confirm email" | look | on: without it anybody can open an account for somebody else's address and wait in it for the owner, and an address that Google or Apple has not checked counts as checked | with number 5 |
| Authentication, Sign In / Providers: "Allow manual linking" | look | off: it is one more way to tie a second sign-in to an account, and the app does not use it | with number 5 |
| Authentication, Passkeys: "Enable Passkey authentication" | look | off: whoever read the mail once could leave one behind | with number 5 |
| Authentication, Sign In / Providers: anonymous sign-ins | look | off: with them on, somebody who was blocked has a new account with one tap | any time |
| Authentication, Rate limits: emails per hour | look | at least 500, if the mail sender allows it, so that nobody can use it up for everyone | any time |
| Authentication, Audit logs: write to the database | on | off: it keeps email addresses of deleted accounts. What is in it already stays until somebody empties it | any time |
| Authentication, Attack protection: bot check | off | leave it off: the app cannot answer it yet, and nobody could sign in | |

The Google Group of cursive-support@googlegroups.com should not be readable by the public.

## What stays open

- Somebody who reads a person's mail and also guesses second codes has about 2,000 tries a day (0.6 %), from however many
  internet addresses. Counting every wrong code exactly needs Supabase's own check, which is only in their Team plan.
- The same somebody can sign out all the owner's phones (Supabase lets a sign-in that is only half done do that) and use up the
  day's ten tries. The owner is then out for that day, and can be kept out day after day until the mailbox has a new password.
  Support must not answer that by taking the second step off: see below.
- Whoever reads the mail can also make a Google or Apple account with that same address. Supabase ties it to the Cursive account
  by itself and tells nobody, and it goes on working after the mailbox has a new password. To look:
  `select id, provider, identity_data ->> 'email', created_at from auth.identities where user_id = '…';`
  Deleting that row does not help, because the next sign-in ties it again: the owner has to take over that Google or Apple
  account, which the mailbox lets them do.
- After ten wrong codes a right one is refused too, for that day. The app as it is built now then says "Try again in a moment". Its
  next build should know the words "too many second codes" and say "wait a day".

## Someone lost their second code

They write to cursive-support@googlegroups.com. A mail from the account's own address proves nothing. Whoever reads that mailbox
has the first code already, and the second one is there for exactly that case.

1. Is a phone still signed in? Then they turn the second step off there: You, Account and security, Two-step sign-in.
2. Did they keep the key from when they turned it on? It brings the codes back in any code app.
3. Otherwise ask for the username and the last place they shared a plan for. Compare both in the dashboard. (After number 8 only
   coming plans and those of the last 30 days are there.) Answer to the account's address that it takes a week.
4. After that week look at the phones with both steps:

       select f.created_at as turned_on, (select x.at from private.second_seen x where x.user_id = f.user_id) as both_steps_last_used, s.created_at as phone_signed_in,
              coalesce(s.refreshed_at at time zone 'utc', s.updated_at, s.created_at) as last_used, s.user_agent
         from auth.mfa_factors f left join auth.sessions s on s.user_id = f.user_id and s.aal = 'aal2'
         where f.user_id = '…' and f.status = 'verified' order by 4 desc;

   If one was used since they wrote, or both_steps_last_used is after the day they wrote, change nothing: the owner still has it, and can
   turn the second step off there. A phone that is missing here can have been signed out by somebody with only the first step.

   One case is different: they say they never turned it on. Somebody who read their mail once can have done it. Then that phone is
   the thief's. The mail alone does not prove it, because a thief can write the same about the owner. Mario and Rishith decide
   together. Was the phone signed in only minutes before the step was turned on, though the account is much older? Does a friend
   from their list, asked directly, confirm it? If yes, the person first changes the password of their mailbox. Then press "Remove
   MFA factors" and run `delete from auth.sessions where user_id = '…';`, so that the other phone is out too.
5. If no phone was used since then, and both_steps_last_used is older than their mail, look whether somebody used up the tries:

       select count(*), max(t.at) from private.second_tries t join auth.mfa_factors f on f.id = t.factor_id where f.user_id = '…' and f.status = 'verified' and t.at > '(the day after they wrote)';

   If there are some, remove nothing: somebody who has only the first step may be keeping them out. They change the password of
   their mailbox. Look also for a Google or Apple account that is not theirs: "What stays open" says how. Then run these three, in
   this order:

       delete from auth.sessions where user_id = '…';
       delete from auth.mfa_challenges where verified_at is null and factor_id in (select id from auth.mfa_factors where user_id = '…');
       delete from private.second_tries where factor_id in (select id from auth.mfa_factors where user_id = '…');

   Now they sign in with both codes. (Without the second line their right code could still be refused for a day.) If they have no
   code any more, the week starts again from there.
6. If there are none: Authentication, Users, the person, "Remove MFA factors".

The same questions, the same week and the same look come before a copy of the data, a deletion or a new address that somebody
asks for by mail. Whoever can still open the app does it there: You, Account and security. A mail to an address that Apple hides
(`@privaterelay.appleid.com`) arrives only if the sender is registered with Apple.
