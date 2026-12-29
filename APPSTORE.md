# Put Cursive on the App Store

For Mario. Do the steps in order and tick them off. Every text to paste is here, and GitHub puts a copy button on each box.
Your name is the seller's name if your developer account is a personal one, and Apple pays that account.

**Start step 1 first:** Apple takes the longest over it.

## 1. Agreement, bank and tax
- [ ] [App Store Connect](https://appstoreconnect.apple.com) > **Business** > **Agreements**. On the **Paid Apps** row press **View and Agree to Terms**. Only the Account Holder can.
- [ ] Add your bank account and fill in the tax forms on the same page.
- [ ] Join the [Small Business Program](https://developer.apple.com/app-store/small-business-program/): Apple then keeps 15% of sales, not 30%. It is free.
- [ ] Wait until Paid Apps says **Active**. Subscriptions cannot be sold or sent for review before that. You can do steps 2 to 6 meanwhile.

## 2. App IDs
[Identifiers](https://developer.apple.com/account/resources/identifiers/list) > **+** > App IDs > App, twice:
- [ ] Description `Cursive`, Explicit bundle ID `app.cursive`. Under **Capabilities** tick **HealthKit**, **Sign in with Apple** and **WeatherKit**. Then open the **App Services** tab and tick **WeatherKit** there too.
- [ ] Description `Cursive Widgets`, Explicit bundle ID `app.cursive.widgets`. Tick nothing.

If Apple says `app.cursive` is taken, stop and tell Rishith: the app has to be changed first.

## 3. Make the app
- [ ] App Store Connect > **Apps** > **+** > **New App**: iOS, name `Cursive`, language English (U.S.), bundle ID `app.cursive`, SKU `cursive`, Full Access.
- [ ] If the name is taken, use `Cursive: Views at Sunrise`.

## 4. Subscriptions
Your app > **Subscriptions** > **+**, group name `Cursive Pro`. Add the group's own localization too: English (U.S.), `Cursive Pro`. In it make these two. The Product IDs must match exactly and can never be changed.

| | Yearly | Monthly |
|---|---|---|
| Reference name | `Pro yearly` | `Pro monthly` |
| Product ID | `app.cursive.pro.yearly` | `app.cursive.pro.monthly` |
| Duration | 1 year | 1 month |
| Price (United States) | $29.99 | $4.99 |
| Display name | `Cursive Pro, yearly` | `Cursive Pro, monthly` |
| Description | `Best mornings, trip watch and every alert` | `Best mornings, trip watch and every alert` |

For each one:
- [ ] Set the duration, price, availability and an English (U.S.) localization from the table.
- [ ] **Subscription Prices** > **View all Subscription pricing** > **Set up Introductory Offer**: all countries you sell in, start today, no end date, **Free**, **1 week**.
- [ ] **Review Information**: upload [docs/store/pro-page.jpg](docs/store/pro-page.jpg). Save.
- [ ] It should now say **Ready to Submit**. If it says Missing Metadata, one of the lines above is empty.

## 5. Get the code onto your Mac
You need Xcode 27 or later, opened once, and this repo:

```sh
git clone https://github.com/rishith-c/duo-app.git cursive
```

```sh
cd cursive/ios
```

- [ ] Get the file `Backend.xcconfig` from Rishith by AirDrop and put it in `ios/Config/`. It is not on GitHub on purpose. Without it the app cannot reach the server.
- [ ] Xcode > **Settings** > **Accounts** > **+**: sign in with your developer Apple Account.
- [ ] Connect your iPhone by cable, tap Trust, and turn on Settings > Privacy & Security > **Developer Mode**. Apple needs one registered iPhone before it can sign the app.
- [ ] Open `Cursive.xcodeproj`. Click the blue Cursive project, then **Signing & Capabilities**, and choose your team for both **Cursive** and the widgets target. Pick your iPhone at the top and press **Run**. If it opens on the phone, signing works.
- [ ] Test that the project builds for the App Store. This sends nothing:

```sh
scripts/appstore.sh check
```

It should end with "All good".

## 6. Upload the build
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
- [ ] Buy Pro, delete the app, install it again, press Restore.
- [ ] Make a plan, send the link to the other phone, chat both ways.
- [ ] Record a short walk with the screen locked, then finish it from the app.
- [ ] Turn on an alert for a place.
- [ ] Delete an account you made with Apple. Cursive should then be gone from iPhone Settings > your name > Sign in with Apple.

## 9. Fill in the store page
**App Information**
- [ ] Subtitle, category **Travel**, second category **Health & Fitness**:

```text
The view, at the right hour
```

- [ ] Content Rights: yes, it shows third-party content, and yes, we have the rights.
- [ ] Age rating: **Yes** to user-generated content and to messaging and chat. **No** or **None** to everything else: the app has no open web browser, ads, gambling, violence or medical advice.

**Pricing and Availability**
- [ ] Price $0.00. Countries: I suggest only the **United States** for now, because the places in the app are there.

**App Privacy**
- [ ] Privacy Policy URL:

```text
https://gocursive.vercel.app/privacy.html
```

- [ ] "Yes, we collect data". Tick exactly these six: **Name**, **Email Address**, **Emails or Text Messages**, **Photos or Videos**, **Other User Content**, **User ID**. For each: used for **App Functionality** only, linked to the person **yes**, tracking **no**. Then press **Publish**.

**The 1.0 version page**
- [ ] Screenshots, iPhone 6.9-inch: `docs/store/1.jpg` to `7.jpg`, in that order. If it also asks for a smaller size, use `docs/store/6.3-inch/`.
- [ ] Promotional text:

```text
Find the places near you worth the trip, see where the sun will be, and leave at the right time. Then record the walk, run or ride, all on your phone.
```

- [ ] Description:

```text
Know which morning the view is worth waking up for.

Cursive finds places near you with a view: peaks, lookouts, beaches and quiet spots most people drive past. Each one comes with a real photo and the hour it looks best.

FIND A PLACE
- Places near you, with real photos and their authors.
- Ask in your own words: "above the clouds", "a peak for sunset", "somewhere to swim".
- Each place shows where the sun rises and sets over it. Drag along the sun path to see any hour of the day.
- The sky for that hour, from Apple Weather: low cloud, high cloud, rain and wind.

PLAN IT
- Pick the hour. Cursive works out when to leave and how long the walk in takes.
- Add it to your calendar.
- If the forecast for your plan turns bad, its page says so.

GO WITH FRIENDS
- Send a link. Friends say in, maybe or can't.
- Every plan has its own group chat, for who drives and who brings coffee.
- Add friends by username.

THE SKY, THE EVENING BEFORE
- Turn on "Tell me when the sky is good" for a place. When its forecast is good, a message comes the evening before: "East Peak, tomorrow 7:23 AM. Fog below, clear above. Leave by 5:55 AM."
- High places wait for fog below the summit. The others wait for a sunrise or sunset with some cloud to catch the light.
- At most two messages in any seven days. A forecast is a chance, not a promise: open the message and the plan is checked against the newest one.
- On Thursday evening, up to three places with a good sky that weekend.

GO
- Start the outing when you get there. Cursive records the distance, time, pace, climb and your route, with the screen off.
- The Lock Screen and the Dynamic Island show the distance and time. Pause, resume and finish from there.
- If you stop to look at the view, it pauses by itself and goes on when you walk on.
- Heart rate from your Apple Watch, if you allow it. Finished outings can go to Apple Health as workouts.

REMEMBER IT
- Every outing on the land you crossed, in 3D, with the photos you took on the way.
- Splits, climbs, and how this time compares with the last time you went there.
- A patch for each place you reach, and a card to share.

YOUR OUTINGS STAY ON YOUR PHONE
The routes, heart rate and photos of your outings are kept on your phone and are not sent to us. You sign in with Apple, Google or your email, and you can delete your account any time.

CURSIVE PRO
- Best mornings: the next 10 days ranked, near you or around any town you are travelling to.
- Trip watch: if the forecast turns bad for a trip you planned, a message says so, with a better time or place when there is one.
- Sky alerts for every place you want to watch.
- All three weekend picks, every Thursday evening.
- Also: unlimited plans, the light all day at every place, films without our name and every land style.
Free: the best of the coming mornings, sky alerts for one place, the first weekend pick and one plan a week with any number of friends. Joining a plan and its chat are always free.
7 days free, then monthly or yearly. Cancel any time in Settings at least a day before the trial ends.

Terms: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy: https://gocursive.vercel.app/privacy.html
```

- [ ] Keywords:

```text
sunrise,sunset,viewpoint,hike,trail,peak,scenic,fog,above clouds,outdoors,walk,run,ride,lookout
```

- [ ] Support URL:

```text
https://gocursive.vercel.app/support.html
```

- [ ] Copyright: `2026` and your full name.
- [ ] **Build**: press + and choose the one you tested.
- [ ] **In-App Purchases and Subscriptions**: add both subscriptions. The first ones must go in with the app, so do not skip this.
- [ ] **App Review Information**: Sign-in required on, user name `review@gocursive.vercel.app`, the password from Rishith, and your own name, phone and email.
- [ ] Review notes:

```text
SIGN IN: open Cursive and get to the sign-in page. Under "Or use your email" type review@gocursive.vercel.app and tap Continue. This address asks for a password (in the sign-in fields above) instead of sending a code, because you cannot read our mailbox. It is an ordinary account. The first time, it asks for a name: any name works. Everyone else signs in with Apple, Google or a six-digit code by email.

PRO: "Cursive Pro" is one auto-renewable subscription, monthly or yearly, with 7 days free. Open You, then Go Pro. Price, renewal, Restore, Terms and Privacy are on that page.

GROUP CHAT: make a plan, tap "Invite friends", then "Share link". On a second device with another account open the link, or tap Plans, "Join with a code", and answer "I'm in".

USER CONTENT: hold a message to report it or block its sender. Friends have the same under "...". Slurs and threats are refused by the server. Reports are handled within 24 hours. Support: https://gocursive.vercel.app/support.html

DELETE ACCOUNT: You, your name, Account and security, Delete your account. It is deleted from our server at once.

LOCATION: used to find places near you, and in the background only while an outing is being recorded, so it goes on with the screen off. The blue indicator shows the whole time. To see it: open a place, tap "Plan it", then "Start", and walk or simulate a location. Lock the phone to see the Live Activity.

HEALTH: reads heart rate during an outing and saves finished outings as workouts, only if allowed. Health data stays on the phone.

NOTIFICATIONS: sky alerts come the evening before a good forecast, so there may be none during review.

SOURCES: Apple Weather, OpenStreetMap, Apple Maps, and Wikimedia Commons photos with author and licence shown.
```

- [ ] Version Release: **Manually release this version**, so you two choose the moment.

## 10. Submit
- [ ] Paid Apps is **Active**, and every box above is ticked.
- [ ] Press **Add for Review**, look over the list (the app and both subscriptions must be on it), then **Submit for Review**.
- [ ] When Apple approves it, press **Release This Version**.

If Apple rejects it, that is common for a first app. Send Rishith the message from App Review, and we fix it and upload again with step 6.
