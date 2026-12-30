# Pricing (2026-12-29)

The one place that says what Cursive costs and why. Mario decided on a full paywall, three plans, these prices and
a launch price for Lifetime.
**Rishith wrote another plan on 2026-12-28; it is kept whole at the end of this page. Nothing goes into App Store Connect
until you both agree on one.**

## The plans

| | Launch price | From April 1, 2027 | |
|---|---|---|---|
| **Monthly** | **$9.99** a month | $9.99 | |
| **Yearly** | **$49.99** a year | $49.99 | 14¢ a day |
| **Lifetime** | **$80** once (33% off) | $120 | chosen from the start, no renewals |

This is their order on the page. **$9.99 is for one month.** Twelve of them come to $119.88, so Yearly saves $69.89 (58%) for
whoever stays a year. Whoever stops within four months pays less with Monthly ($39.96). Five months come to $49.95, the same
as a year but for four cents.

**Why these endings:** .99 for the two that renew, because every app store shopper is used to it and it earns a dollar more a
month; a round $80 for the one that is paid once.

There is no free version and **no free trial** (Mario, 2026-12-28). After the language come three short screens: what Cursive
is, what you would wake up for, and where you start. Then the prices, a page of their own with no way round it. Nothing of the
app opens before them (Mario, 2026-12-29). Whoever wants to know what they pay for taps "See how it works" on the first
screen or "Demo" on the prices: one made-up morning in 20 seconds.

One exception: a friend a member asks along opens that plan free, with its chat, until a day after it starts. It is how the
app spreads ([business-plan.md](business-plan.md)).

## The sale has to be real

The app says "33% off" and "$120 from April 1" on Lifetime. It may say so only because the price will rise.

- An invented "was" price is illegal in the US ([16 CFR 233.1](https://www.law.cornell.edu/cfr/text/16/233.1)). So is a
  "limited" offer that is not limited ([233.5](https://www.law.cornell.edu/cfr/text/16/233.5)).
- Apple can remove the app and close the account for "a false price"
  ([guideline 2.3.1](https://developer.apple.com/app-store/review/guidelines/#2.3.1)).
- So the rise is planned in App Store Connect before the app is released (APPSTORE.md, steps 4 and 10), and it happens.
  PeakVisor did the same in 2025: it said so ahead, then went from $29.99 to $39.99.
- The app shows the sale only before that day, only in US dollars, and only while the App Store's own price is the lower
  one. On April 1 it goes by itself. The date is in `LaunchSale` (`ios/Cursive/Engine/Offer.swift`): change it there and in
  App Store Connect together.
- Another sale later is fine. One that never ends is not a sale.

## Why lifetime looks like the best deal

It stands last, across the whole page and right over the button. Its price is the largest, and it is chosen already. Under the
price it says "33% off, $120 from April 1". A day of it over five years is 5¢: $80 over 1,826 days is 4.4¢, rounded up.
VoiceOver says that already; from April 1 the page shows it too, by then 7¢. The app works the cents out from the App Store's
own price, so they stay true when the price changes. $80 is also about eight monthly payments ($79.92).

- In the tests that won, adding lifetime next to yearly raised income by 10 to 15% (Adapty 2026).
- At $80 it costs 1.6 yearly payments. A yearly member pays about $75 to $87 in all, if a quarter renew after year one (the
  health and fitness median) and half to two thirds of those each year after (my assumption). So **at $80 we earn about the
  same from both**, sooner with Lifetime. At $120 (2.4 yearly payments) Lifetime earns more.
- **It is paid once, so it is not monthly income.** Count it apart from the $4K to $5K. If 15 of 100 buyers take it, monthly
  income is 15% lower, and the one-time sales bring in about 1.7 times what was lost. It is chosen from the start now, so
  more than 15 may take it. If 50 do, monthly income is half.

## Getting to $4K to $5K a month

After Apple's 15% we keep $8.49 of a month, $42.49 of a year and $68.00 of a Lifetime. Leaving Lifetime out, of ten new members
seven choose yearly and three monthly (assumed). Monthly members leave sooner, so after a year nearly nine in ten are yearly,
and a member brings about $4.11 a month:

| | $4K | $5K |
|---|---|---|
| Members paying at once | 972 | 1,215 |
| New installs every month, if 2.9% pay (median, health and fitness) | 3,675 | 4,594 |
| if 7% pay | 1,522 | 1,903 |
| if 10.7% pay (median, apps with no free version) | 996 | 1,245 |

That is after a year of the same installs every month, and if as many people buy at $49.99 as would at $39.99. **How many people pay
is the biggest unknown. Measure it first.**
Two in three apps give a free trial, so without one we may land under these figures.

## What gets people to pay, and what Cursive does about it

| Research | Cursive |
|---|---|
| People decide on the day they install | the demo and the prices come in the first minute |
| One maker sold about [10% more](https://www.revenuecat.com/blog/growth/app-value-paywall) by showing what the app does before its prices | the demo |
| 10.7% pay without a free version, 2.1% with one | no free version |
| 40% of buyers need more than one look | the app opens on the prices each time until they pay, with the demo one tap away |
| 67% of the top apps have yearly chosen already | Cursive has Lifetime chosen (Mario's decision), with what will be charged under the button |
| One-star reviews say "surprise paywall after a long setup" | the store page says it is paid; after the language, the setup is three taps |

Left out on purpose: a countdown, a crossed-out price, and a discount that jumps up on leaving. On the way in nothing leads past
the prices, so there is no cross. Whoever opens them from inside the app sees one from the first moment.

## No free trial: what the numbers say

- **Against us:** in health and fitness a yearly plan with a trial usually earns more, and those who start with one renew
  more often ([Adapty 2026](https://adapty.io/blog/free-trial-vs-direct-purchase-subscription-apps/), 16,000 apps).
- **For us:** people who pay at once ask for fewer refunds (the same study), and one app went from $35 to $40 a buyer to
  more than $50 by dropping its trial
  ([RevenueCat](https://www.revenuecat.com/blog/growth/should-your-app-stop-offering-free-trials)). Prices like ours suffer
  less than those at $79.99 a year.
- **So:** start without one. If few people take Yearly, a trial is the first thing to test. It is one setting in App Store
  Connect, and the app has to say it by the button.

## What others charge (US, looked up 2026-12-28)

| App | Month | Year | Once |
|---|---|---|---|
| [Strava](https://www.strava.com/pricing) | $11.99 | $79.99 | |
| [AllTrails](https://apps.apple.com/us/app/id405075943) Plus, Peak | | $35.99, $79.99 | |
| [Komoot](https://apps.apple.com/us/app/id447374873) | | $59.99 | |
| [Gaia GPS](https://apps.apple.com/us/app/id1201979492) | | $59.90 | |
| [onX Backcountry](https://www.onxmaps.com/backcountry/app/pricing) | $14.99 (Elite) | $29.99, $99.99 | |
| [Runna](https://www.runna.com/pricing) | $19.99 | $119.99 | |
| [Apple Fitness+](https://www.apple.com/apple-fitness-plus/) | $9.99 | $79.99 | |
| [WorkOutDoors](https://apps.apple.com/us/app/id1241909999) | | | $8.99 |
| [Slopes](https://getslopes.com/plan) | | $34.99 | |
| [Gentler Streak](https://apps.apple.com/us/app/id1576857102) | $8.99 | $39.99 | $59.99 to $179.99 listed |
| [Athlytic](https://apps.apple.com/us/app/id1543571755) | $4.99 | $29.99 | |
| [PeakVisor](https://peakvisor.com/subscription) | $10 | $40 | $160 |
| [OpenSnow](https://opensnow.com/subscription) | | $49.99 | |
| [Alpenglow](https://apps.apple.com/us/app/id978589174) | $2.99 | $19.99 | $29.99 |
| [Sunsethue](https://apps.apple.com/us/app/id6784953500) | | $14 | $40 |
| [PhotoPills](https://apps.apple.com/us/app/id596026805) | | | $10.99 |
| No free version: [MacroFactor](https://apps.apple.com/us/app/id1553503471), [RISE](https://apps.apple.com/us/app/id1453884781) | $11.99, none | $71.99, $69.99 | |

Nike Run Club and Apple's own Workout app are free. App Store lists keep old prices, so a few may be out of date.

**Two risks to know.** Alpenglow promises nearly the same thing for $19.99 a year. And at $49.99 the yearly price is well above
AllTrails Plus ($35.99), which is what people will compare it with, from the first day.

## What it costs to run

| | Cost | |
|---|---|---|
| Apple Developer Program | $99 a year | |
| Supabase Pro | $25 a month | before launch: the free plan pauses after a week idle and allows 200 live connections |
| A web address for invite links | about $12 a year | |
| Apple Weather | $0 | 500,000 calls a month come with the membership; the next step is $49.99 for 1M |
| Understanding what people ask for | $0 | on the phone, no paid AI |

About $34 a month. Apple keeps 15% under the Small Business Program, which you must
[join](https://developer.apple.com/app-store/small-business-program/). Open-Meteo is not allowed in a paid app, so it is in
debug builds only.

## For developers

One list of plans: `Offer.Plan`. The page: `Wall` (`Screens/Paywall.swift`). The gate: `PayGate` (`Screens/Door.swift`), settled
once as the app opens and never while an outing is being recorded. A guest (`Social.asked`) sees the Plans tab alone.

`FreeTier` (`Engine/Hidden.swift`) is not a free version. Its limits (one plan a week, one watched place) hold only for someone
without a membership who is already inside: it ended while the app was open, or an outing was being recorded or waited to be
saved when the app started. At the next start they meet the prices.

Sources: [RevenueCat, State of Subscription Apps 2026](https://www.revenuecat.com/state-of-subscription-apps/) ·
[Adapty, State of Paywalls 2026](https://adapty.io/state-of-paywalls/) ·
[RevenueCat on lifetime plans](https://www.revenuecat.com/blog/growth/lifetime-subscriptions/) ·
[Apple on subscription prices](https://developer.apple.com/help/app-store-connect/manage-subscriptions/manage-pricing-for-auto-renewable-subscriptions)

---

## Rishith's plan (2026-12-28), not settled

His words, unchanged. It was written before he saw Mario's decisions above. They differ in three things: the prices, a free
version, and a free trial.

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

### What his plan brings in (all yearly, 2.1% of installs pay, after Apple's 15%)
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
