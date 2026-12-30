# The QR code as a card in Apple Wallet

`index.ts` asks our own server who is calling, reads that person's name and username with their own key, and answers with a
signed card (`application/vnd.apple.pkpass`). `pass.ts` makes the card. Nothing is kept or logged. On the card stand the
name, the username and the link `https://gocursive.vercel.app/add/NAME`; its number is the account's, so a new username takes
the place of the old card.

**It is not deployed.** Until it is, and until all three secrets are there, the app shows no button.

## Setting it up, once

It takes the Account Holder or an Admin of the Apple developer account, a Mac and about ten minutes.

1. Make a key and a request, in Terminal. The key never leaves this folder but for step 5.
   ```sh
   mkdir -p ~/cursive-pass && cd ~/cursive-pass && umask 077
   openssl req -new -newkey rsa:2048 -nodes -keyout pass.key -out pass.csr -subj "/CN=Cursive pass/C=US"
   ```
2. developer.apple.com, Certificates, Identifiers & Profiles, **Identifiers**, **+**, **Pass Type IDs**. Description
   `Cursive QR code`, identifier `pass.app.cursive.friend`. Register.
3. Open the new identifier (the list has a menu at its top right: Pass Type IDs), **Create Certificate**, choose `pass.csr`,
   and download `pass.cer`. Then:
   ```sh
   openssl x509 -inform der -in ~/Downloads/pass.cer -out pass.pem
   openssl x509 -in pass.pem -noout -issuer -enddate
   ```
4. The issuer names the certificate between ours and Apple's, `OU=G4` today. Download that one, Worldwide Developer Relations
   G4, from https://www.apple.com/certificateauthority/ and:
   ```sh
   openssl x509 -inform der -in ~/Downloads/AppleWWDRCAG4.cer -out wwdr.pem
   ```
5. Supabase dashboard, Edge Functions, Secrets. Each is the whole file, with its first and last line:

   | Secret | File |
   |---|---|
   | `PASS_CERT` | `pass.pem` |
   | `PASS_KEY` | `pass.key` |
   | `PASS_WWDR` | `wwdr.pem` |

   The team and the card's type are read out of the certificate, so there is nothing more to set.
6. Deploy it from `backend/`, without the check of the caller's key at the door, since the function does that itself:
   ```sh
   supabase functions deploy wallet-pass --no-verify-jwt
   ```
7. On a signed-in iPhone: You, Your QR code. "Add to Apple Wallet" is under the code. If it is not, the function's log in the
   dashboard says which of the three is wrong.
8. Put `pass.key` into a password manager and delete the folder. It must never be in git, in the app or in a message: whoever
   has it can make cards in our name. If it gets out, revoke the certificate on Apple's page.

## Once a year

The certificate runs out on the day that step 3 printed. From then on the button is gone, and the cards people have keep
working. Do steps 1 and 3 to 6 again, with the same Pass Type ID.

## Its test

```sh
node --test backend/supabase/functions/wallet-pass/pass_test.ts
```

It makes certificates of its own, and lets `openssl` and `unzip` judge the card. Only an iPhone can judge one that is signed
with the real certificate.
