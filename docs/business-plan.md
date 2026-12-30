# Business plan (2026-12-29)

For Mario and Rishith. The prices and the sums behind them are in [pricing.md](pricing.md). **Rishith has not agreed yet.**

## In one line

**Whoever plans pays. The friends they bring come free.**

## Why this one

| | |
|---|---|
| A full paywall earns more | $3.09 per download in 60 days, against $0.38 for apps with a free version |
| Its weak spot | nobody tells friends about an app their friends cannot open |
| So | a member's friends open that one plan free, see it work, and some of them pay for their own mornings |

Plans we looked at and left:

- **Free app with a paid part.** Eight times less per download.
- **Ads in the app.** We promise none.
- **Only a one-time price.** No monthly income.
- **A free trial.** Mario's decision: a demo instead. Fitness apps often earn more with a trial, so it is the first thing to
  test if few people take Yearly ([pricing.md](pricing.md)).
- **$200 for lifetime.** More than any rival we found. Try it only when people already pay $120.

## What one member brings us in the first year

After Apple's 15%:

| Monthly, $9.99 | Yearly, $49.99 | Lifetime, $80 once |
|---|---|---|
| about $31 (they stay 3 to 4 months on average) | $42 | $68 |

Monthly is $9.99 for each month: $119.88 for whoever stays all twelve, against $49.99 for Yearly.

## Fair to customers

Every line is true in the app today, or it is on the list before launch.

1. The store page says that Cursive is paid, and the prices come after the language and three taps. No surprise after a long setup.
2. Nobody is asked for a name, an email or an account before they pay.
3. A 20-second demo shows what they would pay for, and what they pay today stands under the button.
4. The launch price of Lifetime is real and ends on the day it says.
5. Their price never goes up while they stay. No rise of Yearly or Monthly is planned; if one comes, we choose "keep the
   current price for existing subscribers" in App Store Connect.
6. Friends they invite open that plan free.
7. No ads, no tracking, nothing about them sold.

## The way to $5K a month

| Members paying at once | A month, after Apple's part | What we do then |
|---|---|---|
| 10 | $41 | the bills are paid (about $34 a month) |
| 100 | $411 | ask them why they paid; put their words in the store |
| 250 | $1,028 | if 5 of 100 downloads pay, try $10 a day of ads |
| 972 | $4,000 | |
| 1,215 | $5,000 | |

16.7 million Americans hiked 13 times or more in a year. 1,215 members is one in 13,700 of them. Lifetime is not in this table: it is paid once.

**What it takes:** about 63 downloads a day for a year if 7 of 100 pay, 153 if only 3 do. For comparison, our closest rival,
Alpenglow, gets about 55 to 60 a day on Google Play.

## Where the downloads come from, free ones first

1. **Invitations.** Every plan can be sent to friends, and they already want to go.
2. **Tomorrow's sunrise, as a ten-second clip.** One city, every evening: "San Francisco, 7:25. Fog below, clear above."
   The app already draws the land and knows the forecast. This is our best bet, and it is not proven: try it for 30 days.
3. **App Store search.** Sunrise, sunset, fog, hike weather: words the big apps do not own.
4. **Apple's editors.** Send the nomination in App Store Connect three months before a date that matters, two weeks at least.
5. **Local press and hiking clubs.** The people who run the clubs get it free.
6. **Ads, later.** A download costs about $1.86 for weather words and $3.77 for fitness words. That comes back only when 5
   (weather) or 9 (fitness) of 100 downloads pay.

## Three numbers to look at each week

App Store Connect shows the first two
([Analytics, Cohorts](https://developer.apple.com/help/app-store-connect-analytics/monetization/cohorts/)). The last is a
count in our own database: people in plans who are not the host. Nobody is tracked.

| | Usual | Good | If it stays low |
|---|---|---|---|
| Downloads that pay within 35 days | 2.9% health and fitness, 10.7% apps with no free version | 7% | change the way in, before the price |
| Yearly members who stay a second year | 25% | 40% | a win-back offer |
| Friends each member brings | not known | 1 | make the invitation better |

If 300 downloads bring fewer than 9 members, make nothing new: talk to ten of the people who said no.

## Honest odds

Of new subscription apps, 17% reach $1K a month within two years and 5% reach $10K. $5K is hard, and most apps like ours do
not get there. The plan costs almost nothing to try, and the first 100 members will tell us.

## Before launch

- [ ] Join Apple's [Small Business Program](https://developer.apple.com/app-store/small-business-program/), or Apple keeps
      30% (APPSTORE.md step 1).
- [ ] **The page behind an invitation link.** Today the link opens the app only if it is on the phone. A friend without it sees
      an error. It needs a web page with the plan's place and time, and an App Store button.
- [ ] Ten clips ready before the first day.
- [ ] Mario and Rishith write down how they split the money. Apple pays Mario's account. Rishith's proposal
  is at the end of [pricing.md](pricing.md): costs first, tax set aside, 20% for growth, the rest 50/50.

## To agree on

1. The prices, and Lifetime going up to $120 on April 1 (March 31 is the last day at $80).
2. Friends come in free, for the plan they were asked to. It is built (`Social.asked`); taking it out is one line in `Root`.
3. No free trial, a demo instead.
4. Later: Family Sharing on Yearly and Lifetime. It is generous and sells well to couples, but **it can never be turned off**.

Not now: paying on the web instead of through Apple. What Apple may charge for that is still in court; a decision is
expected by June 2027.

## Sources

[RevenueCat, State of Subscription Apps 2026](https://www.revenuecat.com/state-of-subscription-apps/) (income per download,
how many pay and stay, odds) ·
[AppTweak, Apple Ads 2025](https://www.apptweak.com/en/aso-blog/apple-ads-benchmarks) (what a download costs) ·
[Outdoor Industry Association](https://outdoorindustry.org/2026-hiking-report/) (hikers) ·
[AppGoblin on Alpenglow](https://appgoblin.info/apps/com.andydev.alpenglowapp) (an estimate) ·
[Apple on featuring](https://developer.apple.com/app-store/getting-featured/) ·
[Apple on Family Sharing](https://developer.apple.com/app-store/subscriptions/) ·
[The Next Web on the court case](https://thenextweb.com/news/supreme-court-apple-epic-contempt-app-store-commission)
