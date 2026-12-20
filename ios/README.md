# Install Cursive on your iPhone

For an iPhone 17 Pro, from your own Mac, with a free or a paid Apple ID.

You need Xcode 27 with its iOS platform (the project was built with 27.3), iOS 27 on the iPhone, and a cable. Nothing else has to be installed: no packages and no Metal Toolchain.

## 1. Get the code

```sh
git clone -b rishith-ios https://github.com/rishith-c/duo-app.git
cd duo-app
open ios/Cursive.xcodeproj
```

If you already have the repo: `git fetch`, then `git switch rishith-ios` and `git pull`.

## 2. Prepare the iPhone

1. Connect it by cable, unlock it and tap **Trust** for this computer.
2. Open Settings > Privacy & Security > **Developer Mode** and turn it on. The iPhone restarts; unlock it and confirm.
   If Developer Mode is not listed, open Xcode > Window > Devices and Simulators with the iPhone connected, then look again.

## 3. Sign with your own account

1. Xcode > Settings > Accounts: add your Apple ID.
2. Click the blue **Cursive** project, then the **Cursive** target, then **Signing & Capabilities**.
3. Leave **Automatically manage signing** on. Choose your **Team**. A free account is shown as "Personal Team".
4. Change **Bundle Identifier** to one of your own that nobody else uses, such as `com.yourname.cursive`. Keep the same one every time, so updates replace the app and keep its data.

**Only if signing fails with an error about HealthKit:** open **Build Settings**, search for **Code Signing Entitlements** and clear the value for both Debug and Release. The app still works; it just has no heart rate, sleep or past workouts from Health.

## 4. Install

1. Choose your iPhone at the top of the Xcode window and press **Run** (Command-R).
2. The first time, the iPhone may refuse to open the app. Go to Settings > General > **VPN & Device Management**, tap your Apple ID under Developer App, and tap **Trust**. This needs internet.
3. Open Cursive. After this it works without the cable.

## 5. How long it lasts

- **Free Apple ID:** 7 days, then the app stops opening. Connect the iPhone and press Run again. Do not delete the app first, or your runs are deleted with it. A free account can also have only 3 such apps on one iPhone.
- **Paid Apple Developer account:** up to a year.

## Do not commit your signing

Step 3 changes `ios/Cursive.xcodeproj/project.pbxproj` with your team and bundle id. Keep those changes on your Mac. Before you pull, throw them away (this undoes every local change to that file):

```sh
git restore ios/Cursive.xcodeproj/project.pbxproj
```

Then pull and repeat step 3 with the same bundle id.
