-- A shared plan stayed for ever, and a day after its start nobody can leave it in the app. Whoever was in one with you could
-- years later still ask the server for your new name and photo, the meeting address and the chat. This deletes shared plans,
-- with their members and messages, 30 days after their start; the plan on each phone stays. It needs number 4 (a reported plan
-- could not be deleted before). It deletes for good, so it needs Mario's yes.
select cron.schedule('cursive-old-plans', '23 3 * * *', $job$ delete from public.plans where starts_at < now() - interval '30 days' $job$);
