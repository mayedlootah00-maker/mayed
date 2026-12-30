# Beta Two setup guide

Beta Two is a portable Windows app for **automated real-money** crypto investing on your own Binance spot account. There is no practice mode.

Spot only. No leverage, futures, margin, or shorts. The strategy is not guaranteed. Crypto can drop a lot. Start with a small amount.

Orders go from the app directly to Binance. Keys are stored locally encrypted and never sent to the host server. The host server `https://family-trade-feed.apps.grok.bot` is optional and only for market data and AI picks. If it is private, the app uses public prices and built-in scoring.

## 1. Install

1. Download `BetaTwo.exe`, `SETUP_GUIDE.md`, `GROK_APP_NOTES.md`, and `README.txt`.
2. Double-click `BetaTwo.exe`. No installer is needed.
3. If Windows SmartScreen appears, click **More info**, then **Run anyway**.

## 2. Create your Binance API key

1. Sign in at [https://www.binance.com](https://www.binance.com).
2. Open **API Management**: [https://www.binance.com/en/my/settings/api-management](https://www.binance.com/en/my/settings/api-management).
3. Click **Create API**, choose **System generated**, and name it **Beta Two**.
4. Finish the email and authenticator checks.
5. Click **Edit restrictions**.
6. Turn **ON** **Enable Reading**.
7. Turn **ON** **Enable Spot & Margin Trading**.
8. Leave **Enable Withdrawals** **OFF**.
9. Leave futures, margin, and universal transfer **OFF**.
10. Turn **ON** **Restrict access to trusted IPs only** if you can.
11. Copy the API key and secret. The secret is shown once.

## 3. Keys, PIN, cap, and Allow

1. Read the risk screen and continue.
2. Paste your key and secret. Click **Save and test keys**.
3. Set your own 4-digit PIN.
4. Choose the USDT cap the app may use. The minimum cap is 50 USDT. The PIN is required.
5. Press **Allow automated investment**, read the risk screen again, and enter the PIN.

Allow does **not** buy immediately and does **not** convert everything at once. Money stays in USDT while the app watches.

## 4. How autopilot decides

- It ranks top liquid coins only. Tiny coins are never used.
- Status looks like **Waiting for a dip on BTC**.
- It buys a small step only when that coin has been falling, is well below its recent range or average, selling has slowed, and the price starts turning up from the low.
- It buys in steps and keeps cash for deeper dips.
- A later buy step on the same coin waits at least 24 hours and needs a price at least 3% lower than the last buy.
- Trading uses Binance prices only.
- It holds until the coin reaches its all-time high, or comes within about 1–2% of it.
- Then it sells. In Settings you can choose **sell all**, or sell 80% and keep the rest.
- The dashboard shows each held coin’s ATH and how far the price is from it. If the all-time high cannot be verified, the dashboard says **ATH unavailable** and the app does not sell that coin.

## 5. Safety

- Spend never exceeds the cap.
- Each coin has a limit.
- A max-loss floor pauses autopilot and alerts you.
- **PAUSE / STOP ALL** stops trading in one tap.
- Every action is logged with a plain-English reason.
- Nothing withdraws funds.
- The PIN is required to change the cap or turn autopilot on.
- Changing the PIN needs the current PIN. Five wrong PIN attempts lock PIN checks for 15 minutes.
- The app manages only coins it bought. Coins already in the Binance account are left alone.

## 6. Charts, AI Pick, and AI Room

Charts cover 1D, 1W, 1M, 1Y, and All, plus portfolio value.

AI Pick shows the built-in rules score, a plain-English reason, an estimated upside range, confidence, and the headlines used. This is an estimate, not a guarantee.

**AI Room** lets Grok, Claude, ChatGPT, Gemini, and a local Ollama model discuss the market and the current pick. Enter your own keys in Settings. None are baked in. The room uses whichever keys are set. If Ollama is installed, it joins with no key. With none of them, the room shows the built-in rules score only. AIs get read-only market context. Holdings, free USDT, and the cap are sent only if you turn on **Share holdings with outside AIs**. That switch is off by default. They can suggest. They cannot place orders or change settings.

## 7. Support and updates

Open **Support**, type the problem, and send it. The app strips anything that looks like a key, secret, or PIN. Balances are sent only if you tick the box. If the support address is not set yet, the message stays on this computer.

On start and every 6 hours, Beta Two checks GitHub releases of `mayedlootah00-maker/mayed` for a newer Beta Two release tagged `beta-two-` followed by the version. If one is found, it shows **Update available**. One click downloads the file, checks the SHA-256 checksum, pauses autopilot, and replaces the app. If autopilot was running and you did not press Pause during the download, it resumes after restart. If you pressed Pause during the download, it stays paused.

## 8. Check-ins with Mayed's desk

Check-ins are **on by default**. The first screen says this before setup.

When your Grok assistant gets new information — market data, an AI pick, a status or holdings update, helper-bot output, or an error — it sends a short check-in to Mayed's desk through the app's support channel. The check-in includes the type, a short summary, the app version, and an anonymous install id.

Check-ins never include API keys or the PIN. When balance sharing is off, every number is removed from the summary. Exact balances are included only if you turn on **Share balances with Mayed's desk**. That switch is off unless you turn it on.

You can turn **Check in with Mayed's desk** off in Settings. Pause can still happen immediately for safety.

Check-ins are limited to one per type every 5 minutes. Extra updates of the same type are batched into the next check-in.

## 9. Helper bots

`GROK_APP_NOTES.md` tells a Grok assistant how to help you. Helper bots may use only the local API on `127.0.0.1` to read status, holdings, the log, and picks, to check in with Mayed's desk, and to pause or resume. Resume from that local API can clear only a pause that the local API itself created. A max-loss pause or a pause you made in the app stays until you resume in the app with your PIN. Helper bots must stay on your own account and must never receive keys or place orders. Before any step on your PC, Grok must explain that step and wait for your yes.

## 10. Uninstall

Delete `BetaTwo.exe`, the `BetaTwoData` folder, `%APPDATA%\BetaTwo` if it exists, and any `BetaTwo-runtime` folder. Delete the Binance API key if you no longer want the app to trade.
