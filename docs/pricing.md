# Pricing check (2026-12-20)

Rishith asked: make sure pricing makes sense. This file is the one place that says what is free, what is Pro and what
it costs. Other docs point here. **Prices are Rishith's decision; nothing below is final until he says so.**

## Now
7 days free, then $4.99 a month or $29.99 a year. Yearly is the default.

## What others charge (looked up 2026-12-20)
| App | Year | Month | Source quality |
|---|---|---|---|
| AllTrails Plus | $35.99 | none found | third-party trackers; alltrails.com refused the fetch |
| AllTrails Peak | $79.99 | none found | same |
| Strava | $79.99 | $11.99 | undated article |
| Komoot Premium | $59.99 | n/a | one 2026 guide, currency labels inconsistent |
| Cursive now | $29.99 | $4.99 | |

Cursive is the cheapest of the set.

## What the benchmarks say (RevenueCat, State of Subscription Apps 2026)
- Free app with a paywall later (ours): a median **2.1%** of installs pay within 35 days. Hard paywall apps: 10.7%.
- Trials under 4 days convert 25.5% of trials to paid; 17 days or more, 42.5%. Read from the report by a summary,
  not verified word for word: 5 to 9 days 37.4%; Travel apps 43.5% trial to paid and 4.1% install to trial;
  after one year 28% of yearly members and 8% of monthly members are still paying.
- Apple keeps 15% under the Small Business Program (under $1M a year; we must enrol).

## The $5K a month sum
| | Members needed | Installs at 2.1% |
|---|---|---|
| $5K billed, all yearly at $29.99 | 2,000 | 95,000 |
| $5K after Apple's 15%, all yearly at $29.99 | 2,350 | 112,000 |
| $5K billed, all yearly at $39.99 | 1,500 | 71,000 |
| $5K after Apple's 15%, all yearly at $39.99 | 1,765 | 84,000 |

My earlier "50,000 to 70,000 installs" was too low. Monthly members bring more per month ($4.99 against $2.50) but
most leave within the year, so the yearly plan stays the default.

## What does not make sense today, and the fix
1. **The free limit blocks our own growth.** "1 plan a week with 2 people" stops the invite, and the invite is how
   the app spreads. Fix: joining a plan is always free and a free plan can have any number of guests. The limit is
   on *making* plans (1 a week) and on the Pro features. This costs nothing and needs no price change.
2. **Pro is described four different ways** (gems.md twice, feel.md, two paywalls). One list, below.
3. **The price.** An earlier note here said $39.99 a year and $6.99 a month. Replaced by the plan at the end, after looking at
   the sun and sky apps, which are the closest rivals and much cheaper than AllTrails.
4. **The paywall promises a day-5 reminder.** The app must schedule that notification when the trial starts.
5. **No weekly plan.** It earns fast and reads as a trap; it does not fit this app.

## Free and Pro (the one list, updated 2026-12-24)
What spreads the app is free. What saves a wasted early start is Pro. Limits are in `FreeTier` (ios/Cursive/Engine/Hidden.swift).

| | Free | Pro |
|---|---|---|
| Discover, ask for a view, place pages, recording, 3D replays | yes | yes |
| Join any plan, invite any number, group chat | yes | yes |
| Best mornings: the next 10 days ranked, near you or any town | the best one, and the days of the next three | all, with the places |
| Trip watch: a planned trip whose forecast turned bad | said on the plan's page | a message, and a better time or place |
| Sky alerts the evening before | 1 place | every place |
| Weekend picks, Thursday evening | the first | all three |
| Make a plan | 1 a week | unlimited |
| The light all day on a place | the first place | every place |
| Shared films | with our name | without it |
| Land styles | Sage | all |

The first run ends on the 7-day trial, right after the person has seen their own next morning. It can be closed.

## What it costs to run
| | Cost | Note |
|---|---|---|
| Apple Developer Program | $99 a year | needed for WeatherKit, push, TestFlight, the App Store |
| Supabase Pro | $25 a month | before launch: the free plan pauses after a week idle and allows 200 live connections |
| A web address for invite links | about $12 a year | |
| WeatherKit | $0 | 500,000 calls a month come with the membership; next step is $49.99 for 1M |
| On-device model for "ask" | $0 | no paid AI calls |
About $34 a month fixed. Open-Meteo's free API is not allowed in a commercial app, so it stays in debug builds only.

Sources: revenuecat.com/state-of-subscription-apps-2026 · developer.apple.com/app-store/small-business-program ·
developer.apple.com/weatherkit/get-started · supabase.com/pricing · open-meteo.com/en/pricing ·
recurdash.com/subscription-pricing/alltrails · slashgear.com/1896580 (AllTrails) · yahoo.com Strava vs AllTrails

## The plan (2026-12-28, recommended; Rishith and Mario decide)
**$29.99 a year, $6.99 a month, 7 days free. Free to join any plan. Both founders split the profit equally.**

| Closest rivals, looked up 2026-12-28 | Year | Month |
|---|---|---|
| Alpenglow (sunset forecast) | $12.49 | $1.49 |
| Sun Seeker (sun path) | $19.99 | $4.99 |
| **Cursive** | **$29.99** | **$6.99** |
| AllTrails Plus | $35.99 | none found |
| Strava | $79.99 | $11.99 |

- **Why not more a year:** a new app with no reviews should not cost more than AllTrails Plus. $29.99 stays under it, and above the sun
  apps because Cursive also has the plan, the group chat and the recording.
- **Why $6.99 a month:** most monthly members leave. With 8% left after a year (RevenueCat), one pays about 4.9 times: $24 at $4.99,
  $34 at $6.99, against $29.99 for a year. So $4.99 earns less than a yearly member and $6.99 a little more. It pays off unless more
  than 29% fewer people choose monthly. Assumes members leave at an even pace; how many fewer will buy is not known.
- **Fair to customers:** the core stays free, no weekly plan, no ads, no selling data, a reminder before the trial ends, cancel any time.
  When the price goes up later, people who already pay keep theirs.
- **Later, with real numbers:** after about 1,000 trials, test $34.99 for new members only.

### What it brings in (all yearly, 2.1% of installs pay, after Apple's 15%)
| Installs in a year | Members | A month, after Apple |
|---|---|---|
| 1,000 | 21 | $45 |
| 10,000 | 210 | $446 |
| 50,000 | 1,050 | $2,231 |
| 112,000 | 2,352 | $4,996 |

These are medians of other apps, not a forecast. The fixed costs of about $34 a month are covered by 16 yearly members.
Price does not get Cursive to $5K a month: installs do. Each plan link that brings a friend is the cheapest one.

### Fair between Rishith and Mario
1. Join Apple's **Small Business Program**: Apple keeps 15%, not 30%. It is free, and the Account Holder enrols.
2. Apple pays one person, so the tax is in that person's name. Each month: pay the costs back first, set tax money aside, keep 20% of what
   is left for growing the app, and split the rest **50/50**.
3. Write it down and both sign before the first payout: the split, who owns the name and the code, who pays for what, and what happens
   if one stops working on it. Ask an accountant about the tax, and about a company once there is real income.

Sources: apps.apple.com Alpenglow id978589174 and Sun Seeker id6757196901 · revenuecat.com/state-of-subscription-apps-2026 ·
developer.apple.com/app-store/small-business-program
