#!/bin/zsh
# Builds Cursive for the App Store and sends it to App Store Connect. The steps around it are in APPSTORE.md. From ios/:
#   scripts/appstore.sh check        build it unsigned and check it; needs no Apple account and sends nothing
#   scripts/appstore.sh TEAM_ID      build, sign, check and upload; TEAM_ID is on developer.apple.com, Account, Membership
# Uploading makes a TestFlight build. It does not submit the app for review: that is a button in App Store Connect.
set -u
cd "${0:A:h}/.."
stop() { print; print -r -- "STOPPED: $1"; exit 1 }
team=${1:-}
[[ $team == check || $team =~ '^[A-Z0-9]{10}$' ]] || stop "say 'check', or your 10-character Team ID: scripts/appstore.sh ABCDE12345"
xcodebuild -version >/dev/null 2>&1 || stop "Xcode is not set up. Install Xcode 27 from the App Store and open it once."
[[ $(xcodebuild -version | sed -nE 's/^Xcode ([0-9]+).*/\1/p') -ge 27 ]] || stop "this needs Xcode 27 or later."
grep -qE '^SUPABASE_URL *= *.+' Config/Backend.xcconfig 2>/dev/null && grep -qE '^SUPABASE_KEY *= *.+' Config/Backend.xcconfig ||
  stop "ios/Config/Backend.xcconfig is missing or empty. Rishith has it: without it the app cannot reach the server."

out=${TMPDIR:-/tmp}/cursive-appstore; mkdir -p $out
n=$(date +%y%m%d%H%M); archive=$out/Cursive-$n.xcarchive; log=$out/build-$n.log
if [[ $team == check ]]; then sign=(CODE_SIGNING_ALLOWED=NO); else sign=(-allowProvisioningUpdates DEVELOPMENT_TEAM=$team); fi
print "1 of 3  Building 1.0 ($n). This takes a few minutes."
xcodebuild archive -project Cursive.xcodeproj -scheme Cursive -configuration Release -destination generic/platform=iOS \
  -archivePath $archive $sign CURRENT_PROJECT_VERSION=$n > $log 2>&1 || { grep -E "error:" $log | sort -u | head; stop "the build failed. Full log: $log" }

print "2 of 3  Checking what would ship"
app=$archive/Products/Applications/Cursive.app
info() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Info.plist" 2>/dev/null }
[[ $(info $app CFBundleIdentifier) == app.cursive ]] || stop "the app is not app.cursive"
[[ $(info $app/PlugIns/*.appex(N[1]) CFBundleIdentifier) == app.cursive.widgets ]] || stop "the widgets are missing"
[[ $(info $app/PlugIns/*.appex(N[1]) CFBundleVersion) == $n ]] || stop "the app and its widgets have different build numbers"
[[ $(info $app CursivePlacesURL) == https://* && -n $(info $app CursivePlacesKey) ]] || stop "the server address did not get into the app: check ios/Config/Backend.xcconfig"
scripts/release-check.sh $app > $out/check.log 2>&1 || { grep FAIL $out/check.log; stop "the release check failed: $out/check.log" }
if [[ $team == check ]]; then print "\nAll good. Nothing was signed or sent."; exit 0; fi
rights=$(codesign -d --entitlements - --xml $app 2>/dev/null)
for r in healthkit weatherkit applesignin; do [[ $rights == *com.apple.developer.$r* ]] || stop "$r is not in the signed app: turn it on for app.cursive (APPSTORE.md, step 2)"; done

print "3 of 3  Uploading to App Store Connect"
cat > $out/options.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string><key>destination</key><string>upload</string>
<key>teamID</key><string>$team</string><key>signingStyle</key><string>automatic</string><key>uploadSymbols</key><true/>
</dict></plist>
P
xcodebuild -exportArchive -archivePath $archive -exportOptionsPlist $out/options.plist -exportPath $out/export-$n -allowProvisioningUpdates > $out/upload-$n.log 2>&1 ||
  { grep -iE "error" $out/upload-$n.log | sort -u | head; stop "the upload failed. Full log: $out/upload-$n.log" }
print "\nUploaded 1.0 ($n). It shows in App Store Connect, TestFlight, after Apple has processed it."
