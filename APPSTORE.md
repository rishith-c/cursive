# Put Cursive on the App Store

For Mario. Do the steps in order and tick them off. Every text to paste is here, and GitHub puts a copy button on each box.
Your name is the seller's name if your developer account is a personal one, and Apple pays that account.

**Start step 1 first:** Apple takes the longest over it.

## 1. Agreement, bank and tax
- [ ] [App Store Connect](https://appstoreconnect.apple.com) > **Business** > **Agreements**. On the **Paid Apps** row press **View and Agree to Terms**. Only the Account Holder can.
- [ ] Add your bank account and fill in the tax forms on the same page.
- [ ] Join the [Small Business Program](https://developer.apple.com/app-store/small-business-program/) (**Enroll now** on that page).
      Apple then keeps 15% instead of 30%. It starts 15 days after the end of the month in which Apple says yes, so do it now.
- [ ] Wait until Paid Apps says **Active**. Subscriptions cannot be sold or sent for review before that. You can do steps 2 to 6 meanwhile.

## 2. App IDs
[Identifiers](https://developer.apple.com/account/resources/identifiers/list) > **+** > App IDs > App, three times:
- [x] Description `Cursive`, Explicit bundle ID `app.cursive`. Under **Capabilities** tick **HealthKit**, **Sign in with Apple** and **WeatherKit**. Then open the **App Services** tab and tick **WeatherKit** there too. (Done 2026-12-29. The one under App Services was still off: without it there is no forecast.)
- [x] Description `Cursive Widgets`, Explicit bundle ID `app.cursive.widgets`. Tick nothing.
- [x] Description `Cursive Watch`, Explicit bundle ID `app.cursive.watchkitapp`. Under **Capabilities** tick **HealthKit**. This is the Apple Watch app.

If Apple says `app.cursive` is taken, stop and tell Rishith: the app has to be changed first.

## 3. Make the app
- [x] App Store Connect > **Apps** > **+** > **New App**: iOS, name `Cursive`, language English (U.S.), bundle ID `app.cursive`, SKU `cursive`, Full Access.
- [x] If the name is taken, use `Cursive: Views at Sunrise`. (`Cursive` was taken, so this is the name in the App Store. On the phone the app is still called Cursive.)

## 4. The three ways to pay
**First agree the prices with Rishith** ([docs/pricing.md](docs/pricing.md)). The Product IDs must match exactly and can never be changed.
They were renamed on 2026-12-28, because the app has no Pro version: use only the IDs in the two tables below.

**Two subscriptions.** Your app > **Subscriptions** > **+**, group name `Cursive`. Add the group's own localization too: English (U.S.), `Cursive`.

| | Yearly | Monthly |
|---|---|---|
| Reference name | `Cursive Yearly` | `Cursive Monthly` |
| Product ID | `app.cursive.yearly` | `app.cursive.monthly` |
| Duration | 1 year | 1 month |
| Price (United States) | $49.99 | $9.99 |
| Display name | `Cursive Yearly` | `Cursive Monthly` |
| Description | `Best mornings, trip watch and every alert` | `Best mornings, trip watch and every alert` |

- [ ] Set the duration, price, availability and an English (U.S.) localization of both from the table.
- [ ] Leave **Introductory Offer** empty on both. There is no free trial, and the app says that people pay today.

**One payment for life.** Your app > **In-App Purchases** > **+**, type **Non-Consumable**.

| | Lifetime |
|---|---|
| Reference name | `Cursive Lifetime` |
| Product ID | `app.cursive.lifetime` |
| Price (United States) | $80.00 |
| Display name | `Cursive Lifetime` |
| Description | `Pay once. Everything in Cursive, for good.` |

- [ ] Set the price, availability and an English (U.S.) localization from the table.
      $80 is a whole dollar amount, and so is the $120 below. If the list shows only prices like $79.99, look for **See Additional Prices**.

**All three:**
- [ ] **Review Information**: upload [docs/store/pro-page.jpg](docs/store/pro-page.jpg). Save.
      It has to show $9.99, $49.99 and $80. If it still says $79, it is the old page: ask your Claude for a new one first.
- [ ] Each should now say **Ready to Submit**. If it says Missing Metadata, one of the lines above is empty.

**Plan the price rise, for Lifetime only.** The app says "33% off" and "$120 from April 1", so it must happen. Yearly and Monthly stay as they are.
- [ ] Lifetime: Price Schedule > **+** > price change for good, not a temporary one: April 1, 2027, **$120.00**.
- [ ] If App Store Connect does not let you do this before the app is approved, leave it for step 10. Never release without it.

## 5. Get the code onto your Mac
You need Xcode 27 or later, opened once, and this repo:

```sh
git clone https://github.com/rishith-c/duo-app.git cursive
```

```sh
cd cursive/ios
```

- [x] `ios/Config/Backend.xcconfig` is on Mario's Mac (2026-12-28). It is not on GitHub on purpose; on another Mac get its two lines from Rishith. Without it the app cannot reach the server.
- [x] Xcode > **Settings** > **Accounts** > **+**: sign in with your developer Apple Account. (Done 2026-12-29.)
- [x] Connect your iPhone by cable, tap Trust, and turn on Settings > Privacy & Security > **Developer Mode**. Apple needs one registered iPhone before it can sign the app. (Two are registered, 2026-12-29.)
- [x] Open `Cursive.xcodeproj`. Click the blue Cursive project, then **Signing & Capabilities**, and choose your team for **Cursive**, for the widgets and for the watch app. Pick your iPhone at the top and press **Run**. If it opens on the phone, signing works. (On two iPhones, 2026-12-29.)
- [x] Test that the project builds for the App Store. This sends nothing. (Passed 2026-12-29, with the Apple Watch app in it.)

```sh
scripts/appstore.sh check
```

It should end with "All good".

## 6. Upload the build
- [ ] First the security check. In Claude Code, in this project, say: "Run the security-check agent on what changed." Fix what it finds.

Your Team ID is 10 characters: [Membership details](https://developer.apple.com/account#MembershipDetailsCard). Put it in place of `ABCDE12345`:

```sh
scripts/appstore.sh ABCDE12345
```

- [ ] It ends with "Uploaded". If it says STOPPED, the line says what to fix, or give that line to your Claude.
- [ ] App Store Connect > your app > **TestFlight**: wait until the build is processed.

This does not submit the app. Run it again for every new build: the build number goes up by itself.

## 7. Rishith's part, before anyone tests
- [ ] [Supabase](https://supabase.com/dashboard/project/hkcdejhruhvtzzsunhnr/auth/providers) > Providers > **Apple**: on, Client IDs `app.cursive,app.cursive.prototype`, secret empty.
- [ ] Supabase > Authentication > Users > **Add user**: `review@gocursive.vercel.app`, a new long password, Auto Confirm on. Tell Mario the password in person, never in this repo.
- [ ] Google Cloud > Google Auth Platform > **Audience** > **Publish app**. Until then only Rishith's Gmail can use Google.
- [ ] Together: [Keys](https://developer.apple.com/account/resources/authkeys/list) > **+**, name `Cursive sign in`, tick **Sign in with Apple**, choose `app.cursive` as its primary App ID, and download the `.p8` file. It can be downloaded only once. Then in Supabase > Edge Functions > **Secrets** add `APPLE_TEAM_ID`, `APPLE_KEY_ID` and `APPLE_KEY` (all the text in the file). Apple requires this: it is how it hears that someone deleted their account. Never put the file in this repo.

## 8. Test on two real iPhones
In TestFlight add yourselves as internal testers and install Cursive. Buying in TestFlight is free. Do not submit until all of these work:
- [ ] Sign in with Apple, with Google, and with an email code.
- [ ] Sign in as the reviewer: the email address and password from step 7.
- [ ] Places near you show up, with a sky forecast. If there is no forecast, WeatherKit is missing in step 2; it can take a while to start working.
- [ ] Go through the first screens. Once you have said where you start, the prices come, a page of their own: all three show, Lifetime is chosen, and there is no cross and no Back.
- [ ] Watch the demo, from the first screen and from the prices.
- [ ] Choose Yearly and buy it. A page for Apple Health and your watch comes, then signing in, then Home. Delete the app and install it again. The first screen should say **Skip**: it knows that you paid. If it shows prices instead, press Restore.
- [ ] Open You, the gear, **Membership**. It names your plan and the next payment (in TestFlight a year lasts one day). Cancel it there: the page then says the day it ends, and the app stays open. Then turn it on again, for the next line.
- [ ] Buy Lifetime with Yearly still on (**Change plan**, on the same page): the app should tell you to cancel the subscription.
- [ ] Make a plan, send the link to the other phone, chat both ways.
- [ ] Record a short walk with the screen locked, then finish it from the app.
- [ ] With an Apple Watch: start a walk on the watch, finish it there, and find it on the phone and in Apple Health.
- [ ] Turn on an alert for a place.
- [ ] Delete an account you made with Apple. Cursive should then be gone from iPhone Settings > your name > Sign in with Apple.

## 9. Fill in the store page
**App Information**
- [x] Subtitle, category **Travel**, second category **Health & Fitness**:

```text
The view, at the right hour
```

- [x] Content Rights: yes, it shows third-party content, and yes, we have the rights.
- [x] Age rating: **Yes** to user-generated content, to messaging and chat, and to health or wellness topics (it records workouts and heart rate). **No** or **None** to everything else: the app has no open web browser, ads, gambling, violence or medical advice. Apple works out 9+; raise it by hand to **13+**, because our terms ask for 13.
- [ ] **App Compliance** > **Declare Regulated Medical Device**: **No**. Cursive diagnoses and treats nothing. It is a statement to the law, so Mario answers it himself.

**Pricing and Availability**
- [x] Price $0.00. Countries: I suggest only the **United States** for now, because our own list of places is only there. In other countries the app shows places from Apple Maps, so more countries can follow later. **Make this app available** for Macs is off: nobody has tried it there.

**App Privacy**
- [ ] Privacy Policy URL (filled in). Open it once: if it does not say December 29, 2026 or later at the top, the old page is online. The new ones are in `docs/web`, and only Rishith can put them online: the website is in his Vercel account.

```text
https://gocursive.vercel.app/privacy.html
```

- [ ] "Yes, we collect data". Tick exactly these nine: **Name**, **Email Address**, **Physical Address** (the address of "Meet here first"), **Coarse Location** (the home town in a profile), **Contacts** (who is friends with whom; the phone's address book is never read), **Emails or Text Messages**, **Photos or Videos**, **Other User Content**, **User ID**. For each: used for **App Functionality** only, linked to the person **yes**, tracking **no**. All nine are saved (2026-12-29). What is left is **Publish**: with it Mario states that the answers are true.

**The 1.0 version page**
- [x] Screenshots: `docs/store/6.3-inch/1.jpg` to `7.jpg` in the box "iPhone with Dynamic Island (medium display)", which Apple requires. Then **View All Sizes in Media Manager** > "large display": `docs/store/1.jpg` to `7.jpg`. Both in that order.
      They have to show today's app. If 7.jpg still has an orange line, they are the old ones: ask your Claude for new ones first.
- [ ] Screenshots, Apple Watch: Apple asks for them because there is a watch app. None are made yet: ask your Claude.
- [x] Promotional text:

```text
Find the places near you worth the trip, see where the sun will be, and leave at the right time. Then record the walk, run or ride, all on your phone.
```

- [ ] Description. Its second paragraph is new since it was filled in (2026-12-29): paste the whole text once more.

```text
Know which morning the view is worth waking up for.

Cursive is a paid app: yearly, monthly, or lifetime, paid once. A short demo shows how it works before you choose.

Cursive finds places near you with a view: peaks, lookouts, beaches and quiet spots most people drive past. Each one comes with a real photo, or its land drawn from real heights, and the hour it looks best.

FIND A PLACE
- Search any peak, beach, lake or park by its name, anywhere in the world.
- Or ask in your own words: "above the clouds", "a peak for sunset", "somewhere to swim".
- Each place shows where the sun rises and sets over it. Drag along the sun path to see any hour of the day.
- What the sky will do at that hour, from Apple Weather, in one line.

IS THE TRAIL GOOD?
- One line answers it, with the best hours to go.
- Temperature as it feels, rain, wind and official warnings, by the hour and for ten days, from Apple Weather.
- The walk before you set off: how far, how steep, how long it takes, and the water to bring.

PLAN IT
- Pick the hour. Cursive works out when to leave and how long the walk in takes.
- One button opens the way there in Apple Maps or Google Maps. Add the plan to your calendar.

GO WITH FRIENDS
- Send a link. Friends join your plan free, and say in, maybe or can't.
- Every plan has its own group chat.

THE SKY, THE EVENING BEFORE
- Turn on "Sky alerts" for a place. When its forecast is good, a message comes the evening before: "East Peak, tomorrow 7:23 AM. Fog below, clear above. Leave by 5:55 AM."
- At most two messages in any seven days. A forecast is a chance, not a promise.

GO
- Start the outing when you get there. Cursive records the distance, time, pace, climb and your route, with the screen off.
- Or start a run, walk, hike or ride on its own: open, by distance or time, with intervals, or on a loop from where you stand.
- The Lock Screen and the Dynamic Island show the distance and time. Pause, resume and finish from there.
- If you stop to look at the view, it pauses by itself and goes on when you walk on.
- Heart rate from your Apple Watch, if you allow it. Finished outings can go to Apple Health as workouts.

REMEMBER IT
- Every outing on the land you crossed, in 3D, with the photos you took on the way.
- Splits, climbs, heart rate zones, and how this time compares with the last time you went there.
- A weekly goal, a streak that forgives a day or two off, and badges for real outings.
- A patch for each planned place you reach, with a card and a short film to share.

YOUR OUTINGS STAY ON YOUR PHONE
The routes, heart rate and photos of your outings are kept on your phone and are not sent to us. You sign in with Apple, Google or your email, and you can delete your account any time.

WHAT YOU PAY FOR
- Best mornings: the next 10 days ranked, near you or around any town you are traveling to.
- Trip watch: if the forecast turns bad for a trip you planned, a message says so, with a better time or place when there is one.
- Sky alerts for every place you want to watch, and the best three of each weekend.
- Everything above, with any number of plans and friends.

There is no free version; a friend you invite opens that one plan free. Yearly and monthly renew by themselves until you cancel, at least a day before the period ends, in the app under You, Settings, Membership, or in the iPhone's Settings > your name > Subscriptions. After that you keep Cursive until the last day you paid for. Lifetime is paid once and never renews.

Terms: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy: https://gocursive.vercel.app/privacy.html

Photos in the pictures, from Wikimedia Commons, cropped: "Mt San Jacinto from North" by Wattewyl (creativecommons.org/licenses/by/3.0), "San Gorgonio Mountain" by Doc Searls (creativecommons.org/licenses/by-sa/2.0), "Pisgah Crater (25-10-2014)" by Member (creativecommons.org/licenses/by-sa/4.0), "Yosemite 20 bg 090404" by Jon Sullivan (public domain).
```

- [x] Keywords:

```text
sunrise,sunset,viewpoint,hike,trail,peak,scenic,fog,above clouds,outdoors,walk,run,ride,lookout
```

- [ ] Support URL (filled in). Open it once: if it still says "Cursive Pro", the old pages are online: ask Rishith, as above.

```text
https://gocursive.vercel.app/support.html
```

- [x] Copyright: `2026` and your full name.
- [ ] **Build**: press + and choose the one you tested.
- [ ] **In-App Purchases and Subscriptions**: add all three: yearly, monthly and lifetime. The first ones must go in with the app, so do not skip this.
- [ ] **App Review Information**: Sign-in required on and user name `review@gocursive.vercel.app` are filled in. Missing: the password from Rishith, and your own name, phone and email.
- [ ] Review notes. The first three paragraphs are new since they were filled in (2026-12-29): paste the whole text once more.

```text
FIRST SCREENS: Cursive is a paid app with no free version, and the store page says so. First choose a language and tap "Continue". Then tap "Find my morning", choose a view, then "Use my location", or type a town, for example Oakland, and pick it. The prices come next, a page of their own. It has no cross, because nothing else opens without a membership. From then on the app starts there until one is bought. "See how it works" on the first screen, and "Demo" on the prices, play one made-up morning in 20 seconds.

PAYING: a membership is Monthly or Yearly, in one subscription group, or Lifetime, a one-time purchase, which is chosen when the page opens. There is no free trial. Price, renewal, Restore, Terms and Privacy are on that page. No account is needed to buy. Only Lifetime has a launch price, and it is real: it goes from $80 to $120 on April 1, 2027, and the app stops showing the offer that day. A member sees their plan and the next payment under You, Settings, Membership, and cancels from there on Apple's own page.

SIGN IN: after buying comes the page "Connect": "Continue" opens iOS's own question about Apple Health, which is optional. Then comes the sign-in page, then Home. In the field "Or your email" type review@gocursive.vercel.app and tap Continue. This address asks for a password (in the sign-in fields above) instead of sending a code, because you cannot read our mailbox. It is an ordinary account. The first time, it asks for a name: any name works. Everyone else signs in with Apple, Google or a six-digit code by email.

GROUP CHAT: make a plan, tap "Invite friends", then "Share link". On a second device with another account open the link, or tap "Enter invite code" on the first screen (once inside: Plans, the code sign at the top), and answer "I'm in". Someone who was invited opens that plan and its chat without paying; the rest of the app needs a membership.

USER CONTENT: hold a message to report it or block its sender. Friends have the same under "...". Slurs and threats are refused by the server. Reports are handled within 24 hours. Support: https://gocursive.vercel.app/support.html

DELETE ACCOUNT: You, Settings, Account and security, Delete your account. It is deleted from our server at once. Please test it with an account of your own: the review account would be gone for good. Someone signed in whose membership has ended finds "Delete account" under the prices. Deleting the account does not stop the payments, and the app says so.

LOCATION: used to find places near you, and in the background only while an outing is being recorded, so it goes on with the screen off. The blue indicator shows the whole time, and it stops when the outing is finished. To see it: tap "Start" at the foot of the screen, choose a sport, tap "Start" again, and walk or simulate a location. Lock the phone to see the Live Activity.

SOUND: with "Spoken cues" on, the steps, miles, turns and end of a workout are said aloud, also with the screen off. Background audio is only for that. The watch app has it because Apple asks it of workouts that tap the wrist.

HEALTH: optional, asked on one iOS page. Read: heart rate, judged by date of birth and resting heart rate, and past workouts with their route, distance and active energy, which are brought in only when the person asks for it. Written: each finished outing as a workout with its route, distance and, where a watch measured it, active energy. It is never sent to us.

NOTIFICATIONS: asked for once, after the first plan is made or a friend's plan is joined, or when "Sky alerts" is turned on for a place. Sky alerts come the evening before a good forecast, so there may be none during review.

SOURCES: Apple Weather, Apple Maps, OpenStreetMap, photos from Wikimedia Commons and Wikipedia with author and licence shown, elevation from AWS Terrain Tiles (open data), and aerial photos by the US Geological Survey (The National Map, public domain).
```

- [x] Version Release: **Manually release this version**, so you two choose the moment.

## 10. Submit
- [ ] Paid Apps is **Active**, and every box above is ticked.
- [ ] Sign in once more as the reviewer (step 7). Do this before **every** submission, also after a rejection: a reviewer who tries out "Delete your account" deletes that account for good. If the password is refused, make the same user again in Supabase, with the same password.
- [ ] Press **Add for Review**, look over the list (the app and all three purchases must be on it), then **Submit for Review**.
- [ ] When Apple approves it, first check that **Lifetime's price rise is planned** (the end of step 4). Then press **Release This Version**.

**Every day from the day you submit:** Rishith opens Supabase > Table Editor > `reports`. Nothing tells us when one comes in, and we promise Apple an answer within 24 hours. For a bad message or person: delete the message, then the folder with the account's id in Storage > `avatars`, then the account under Authentication > Users (Supabase keeps an account that still has files).

If Apple rejects it, that is common for a first app. Send Rishith the message from App Review, and we fix it and upload again with step 6.
