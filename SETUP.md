# Zaffa – setup (Windows)

Do these once, in order. Keep the project on the **C:** drive (e.g. `C:\dev\zaffa`)
so you don't hit the Kotlin "different roots" error again.

---

## 0. Install the tools

You already have Flutter, Android Studio and Git from the Masroufi assignment.
Add these:

1. **Node.js 22 LTS** – https://nodejs.org (keep the default options).
   Needed for the Firebase CLI and Cloud Functions.
2. Open a **new** PowerShell and install the CLIs:
   ```powershell
   npm install -g firebase-tools
   dart pub global activate flutterfire_cli
   ```
3. Add the FlutterFire CLI to your PATH:
   Start → "Edit the system environment variables" → Environment Variables →
   *User* `Path` → New → `%LOCALAPPDATA%\Pub\Cache\bin` → OK.
   Also add `%LOCALAPPDATA%\Android\Sdk\platform-tools` (for `adb`) if it isn't there.
4. Close and reopen VS Code / PowerShell, then check:
   ```powershell
   node -v            # v22.x
   firebase --version
   flutterfire --version
   flutter doctor
   ```

## 1. Unzip and generate the Android/iOS folders

```powershell
cd C:\dev
# unzip zaffa.zip here so you get C:\dev\zaffa
cd zaffa
flutter create . --org com.zaffa --project-name zaffa --platforms android,ios
dart tool/configure_android.dart
flutter pub get
```
`flutter create .` only adds the missing platform folders – it doesn't touch
`lib/`, `test/` or `pubspec.yaml`. The second command adds permissions
(location, camera, notifications), the push channel and a Gradle fix.

## 2. Create the Firebase project (browser)

1. https://console.firebase.google.com → **Create a project** → name `zaffa`
   → Google Analytics **off** → Create.
2. **Upgrade to Blaze** (bottom-left "Spark plan" → Upgrade). It needs a card,
   but at student usage it costs **$0**. Set a budget alert of $1 when asked.
   Cloud Functions (push notifications) won't deploy without it.
3. **Build → Authentication → Get started** → enable **Email/Password** and
   **Google** (pick your email as support email).
4. **Build → Firestore Database → Create database** → location
   **`nam5 (United States)`** → **Start in production mode**.
   (The Cloud Functions are set to `us-central1`, which matches nam5.)
5. **Build → Storage → Get started** → same US location → production mode.
6. **Build → AI Logic (Firebase AI Logic) → Get started** → choose the
   **Gemini Developer API** (free tier). This powers the AI look matcher.

## 3. Connect the app to Firebase

```powershell
firebase login
flutterfire configure --project=<your-project-id> --platforms=android
```
Pick the `zaffa` project. This writes `lib/firebase_options.dart`,
`android/app/google-services.json` and adds the Google Services Gradle plugin.

## 4. Google sign-in needs your SHA-1

```powershell
cd android
.\gradlew signingReport
cd ..
```
Copy the **SHA1** of `Variant: debug`. Firebase console → ⚙ Project settings →
*Your apps* → Android app → **Add fingerprint** → paste. Then run
`flutterfire configure` again so the updated `google-services.json` is downloaded.
Every teammate must add **their own** SHA-1 the same way.

## 5. Deploy the backend (rules, indexes, Cloud Functions)

```powershell
firebase use --add            # pick the project, alias: default
cd functions
npm install
cd ..
firebase deploy --only firestore,storage,functions
```
The first deploy takes a few minutes and may ask to enable some Google Cloud
APIs – answer **y**.

## 6. Run it

```powershell
flutter run
```
Sign up once as a **client** and once (in another emulator/phone or after
signing out) as an **artist**.

**Make yourself admin:** Firestore console → `users` → your document →
change `role` to `admin`. (The app's security rules never allow this from the app.)

## 7. Create the GitHub repo and push

1. github.com → **New repository** → name `zaffa` → **Private** → don't add a
   README/.gitignore/licence → Create.
2. In `C:\dev\zaffa`:
   ```powershell
   git init
   git add .
   git commit -m "Zaffa: project setup"
   git branch -M main
   git remote add origin https://github.com/<your-username>/zaffa.git
   git push -u origin main
   ```
3. Repo → Settings → Collaborators → add your 4 teammates.

`firebase_options.dart` and `google-services.json` **are committed on purpose**
(they're not secret, and teammates need them to build).

## Teammates

```powershell
git clone https://github.com/<owner>/zaffa.git C:\dev\zaffa
cd C:\dev\zaffa
flutter pub get
flutter run
```
They only need step 0 (tools) and step 4 (their own SHA-1, for Google sign-in).

## If something fails

| Problem | Fix |
|---|---|
| `Firebase is not configured yet` | You skipped step 3. |
| Google sign-in error 10 / "developer error" | SHA-1 missing (step 4). |
| `PERMISSION_DENIED` in the app | Rules not deployed (step 5). |
| Firestore "requires an index" error with a link | Click the link, or run `firebase deploy --only firestore:indexes`. |
| No push notifications | Functions not deployed, or notification permission denied on the phone. |
| `flutterfire` not recognized | PATH from step 0.3, then reopen the terminal. |
