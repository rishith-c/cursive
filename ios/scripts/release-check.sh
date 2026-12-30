#!/bin/zsh
# Builds Cursive for release and checks what would ship. From ios/:
#   scripts/release-check.sh                 build Release (unsigned, for iPhone) and check it
#   scripts/release-check.sh path/to/X.app   check an app that is already built, such as a Debug build, to see it fail
# It lists every web host found in the app and its widget, then fails on any of:
#   - a debug host: a local address, a tunnel, or a service used only in debug builds (Open-Meteo, non-commercial) or
#     one the brief takes out of release builds (Overpass, brief-v1.md slice A item 2)
#   - a test switch: the debug-only types that read launch arguments, or a long switch or test variable left in as text;
#     and the test build's pretend purchase
#   - a key other than the publishable one (secret, service-role, private or live payment keys). Keys are never printed.
#   - an empty support or privacy address in Cursive/Screens/About.swift
#   - an Apple Watch app inside: Cursive is for the iPhone alone
# Swift keeps strings under 16 bytes inside the code, not as text, so short switches are checked through their types.
set -u
cd "${0:A:h}/.."
fail=0
bad() { print -r -- "FAIL  $1"; fail=1 }

if [[ $# -ge 1 ]]; then
  APP=$1
else
  DD=${TMPDIR:-/tmp}/cursive-release
  print "Building Release into $DD ..."
  xcodebuild -project Cursive.xcodeproj -scheme Cursive -configuration Release -sdk iphoneos -destination generic/platform=iOS \
    -derivedDataPath $DD CODE_SIGNING_ALLOWED=NO build > $DD.log 2>&1 || { print "FAIL  the Release build failed: $DD.log"; exit 1 }
  APP=$DD/Build/Products/Release-iphoneos/Cursive.app
fi
[[ -d $APP ]] || { print "FAIL  no app at $APP"; exit 1 }

# Every file that ships, as text. Pictures and fonts carry no addresses.
files=("${(@f)$(find $APP -type f ! -name '*.png' ! -name '*.jpg' ! -name '*.heic' ! -name '*.ttf' ! -name '*.car' ! -name '_CodeSignature' )}")
text=$(for f in $files; do strings -a -n 6 "$f" 2>/dev/null | sed "s|^|${f#$APP/}	|"; done)

print "\nWeb hosts in $APP:t:"
hosts=$(print -r -- "$text" | grep -oE 'https?://[A-Za-z0-9.-]+' | sed -E 's#^https?://##' | tr 'A-Z' 'a-z' | sort -u)
print -r -- "$hosts" | sed 's/^/  /'

# Not hosts the app talks to: licence texts, XML namespaces, Apple's own legal page.
for h in ${(f)hosts}; do
  case $h in
    localhost|127.0.0.1|0.0.0.0|*.local|*.ngrok.io|*.ngrok-free.app|*.trycloudflare.com|*.loca.lt) bad "debug host $h" ;;
    api.open-meteo.com|*.open-meteo.com) bad "debug host $h (Open-Meteo is for debug builds only)" ;;
    overpass-api.de|overpass.private.coffee|*.overpass-api.de) bad "host $h must leave release builds (brief slice A item 2)" ;;
  esac
done

print "\nTest switches:"
for t in OutingFixture Dump OpenMeteoSky OpenMeteoTrail FixedSky FixedTrail XCTestConfigurationFilePath -osmfixture -planfixture -skyfixture "Nothing is charged"; do
  if print -r -- "$text" | grep -q -- "$t"; then bad "test switch or debug type '$t' is in the build"; else print "  none: $t"; fi
done

print "\nKeys (kind and file only):"
keys() { print -r -- "$text" | grep -E -- "$1" | cut -f1 | sort -u }
for pat kind in \
  'sb_secret_[A-Za-z0-9_-]{8,}' 'Supabase secret key' \
  'service_role' 'Supabase service-role key or its name' \
  '-----BEGIN [A-Z ]*PRIVATE KEY-----' 'private key' \
  'AKIA[0-9A-Z]{16}' 'AWS access key' \
  'sk_(live|test)_[A-Za-z0-9]{8,}' 'payment secret key' \
  'xox[abpr]-[A-Za-z0-9-]{10,}' 'Slack token' \
  'gh[pousr]_[A-Za-z0-9]{30,}' 'GitHub token' \
  'AIza[0-9A-Za-z_-]{35}' 'Google API key'; do
  where=$(keys "$pat")
  if [[ -n $where ]]; then bad "$kind in: ${(f)where}"; fi
done
# A JWT is allowed only when it is the publishable (anon) one. Only its role is read; the key is never printed.
for jwt in ${(f)"$(print -r -- "$text" | grep -oE 'eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}' | sort -u)"}; do
  [[ -z $jwt ]] && continue
  role=$(print -r -- "${jwt#*.}" | cut -d. -f1 | tr '_-' '/+' | base64 -D 2>/dev/null | grep -oE '"role" *: *"[a-z_]+"' | grep -oE '[a-z_]+"$' | tr -d '"')
  [[ $role == anon ]] && print "  publishable (anon) key: allowed" || bad "a key with role '${role:-unknown}'"
done
n=$(print -r -- "$text" | grep -cE 'sb_publishable_')
(( n > 0 )) && print "  publishable key: allowed"

print "\nLanguages:"
# The first page offers every code in Tongue.all; without its folder a language would silently stay English.
codes=(${(f)"$(sed -n '/static let all = \[/,/\]/p' Cursive/Core/Tongue.swift | grep -oE '"[A-Za-z0-9-]+"' | tr -d '"')"})
gone=(); for c in $codes; do [[ -s $APP/$c.lproj/Localizable.strings ]] || gone+=$c; done
(( $#codes )) || bad "no languages found in Cursive/Core/Tongue.swift"
if (( $#gone )); then bad "languages that are offered but have no texts: $gone"; else print "  all $#codes are there"; fi

print "\nParts:"
if [[ -e $APP/Watch ]]; then bad "an Apple Watch app is inside: take its target out of the project"; else print "  no watch app"; fi

print "\nAddresses:"
for name in support privacy; do
  value=$(grep -E "static let $name = " Cursive/Screens/About.swift | sed -E 's/.*= "(.*)".*/\1/')
  if [[ -z $value ]]; then bad "About.$name is empty: set the $name address in Cursive/Screens/About.swift"
  elif [[ $value != https://* ]]; then bad "About.$name is not an https address"
  else print "  $name: $value"; fi
done

print ""
(( fail )) && { print "Release check FAILED"; exit 1 }
print "Release check passed"
