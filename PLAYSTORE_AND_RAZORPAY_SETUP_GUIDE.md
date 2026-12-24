# Panchayagnam: Razorpay KYC & Google Play Store Setup Guide

Everything in code is now wired and live-ready. Complete these two external onboarding steps to activate automated payments and publish on Google Play Store:

---

## Part 1: Razorpay Payment Gateway (Apply & Go Live)

1. **Register on Razorpay**
   - Go to **https://dashboard.razorpay.com/signup** using your business email (`customersupport@panchayagnam.com`) & phone (`9390076827`).
   - Website URL to enter: **`https://panchayagnam.com`**
   - Hosted compliance pages already live on your domain for Razorpay KYC verification:
     - **Privacy Policy:** `https://panchayagnam.com/privacy-policy.html`
     - **Terms, Pricing & Refund Policy:** `https://panchayagnam.com/terms-and-refunds.html`

2. **Submit Business KYC Documents**
   - PAN Card (Proprietorship / LLP / Pvt Ltd or Individual if proprietorship)
   - Bank Account details & cancelled cheque / statement (for payouts)
   - Aadhaar / Address proof & GST (if registered)
   - Describe Business Category: *Financial Software / SaaS Platform providing algorithmic & multi-broker portfolio automation tools (Subscription & wallet billing ₹500/account)*.

3. **Paste Keys onto Backend Server (No code changes needed)**
   - In **Razorpay Dashboard -> Settings -> API Keys**, generate **Test Keys** first (or **Live Keys** once KYC is approved):
     - `RAZORPAY_KEY_ID` (e.g. `rzp_live_...` or `rzp_test_...`)
     - `RAZORPAY_KEY_SECRET`
   - Set these 2 environment variables on your Hostinger / Java backend server (`panchayagnam-service`) and restart the Java service.
   - As soon as those two variables exist, **`Pay ₹... Instantly via Razorpay`** inside Wallet Recharge & Plans opens official Razorpay UPI/Cards/NetBanking checkout and credits client wallets automatically. (Manual UPI QR + UTR stays active as backup.)

---

## Part 2: Google Play Store Android App (`playstore-android-twa`)

Your Android Trusted Web Activity (TWA) app wraps `https://panchayagnam.com/` cleanly (`packageName`: `com.panchayagnam.trading`, Target SDK 35) so every website update reflects automatically inside the Play Store app without needing new APK uploads.

1. **Download Your `.aab` Bundle (Built Automatically by GitHub Actions)**
   - Whenever `playstore-android-twa/` changes or when you click **Actions -> Build Play Store Android AAB & APK -> Run workflow** on GitHub, it produces the **`Panchayagnam-PlayStore-AAB-APK`** zip containing:
     - `app-release.aab` (for Google Play Console)
     - `app-release.apk` (for direct Android phone testing)

2. **Create Permanent Upload Keystore & Set Full-Screen Domain Verification (`assetlinks.json`)**
   - Add 4 GitHub Repository Secrets (`Settings -> Secrets and variables -> Actions`):
     - `PLAYSTORE_KEYSTORE_BASE64` (base64 of your permanent `.jks` upload keystore)
     - `PLAYSTORE_STORE_PASSWORD`
     - `PLAYSTORE_KEY_ALIAS`
     - `PLAYSTORE_KEY_PASSWORD`
   - After Google Play App Signing generates your **App signing key certificate SHA-256** (found in **Play Console -> Setup -> App signing**), paste that SHA-256 into:
     - `panchayagnam-ui-main/web/.well-known/assetlinks.json`
   - Push to `main` so `https://panchayagnam.com/.well-known/assetlinks.json` removes the Chrome top address bar inside your Play Store app.

3. **Submit on Google Play Console**
   - Register at **https://play.google.com/console** (`\$25` one-time developer fee).
   - Create App -> **Panchayagnam** -> Package ID `com.panchayagnam.trading`.
   - Upload `app-release.aab` (Target SDK 35).
   - Set **Privacy Policy URL**: `https://panchayagnam.com/privacy-policy.html`.
   - Complete Data Safety & Financial Features declaration (Software/Analytics Platform — no lending/deposit taking) -> Submit for Closed Testing / Production review.
