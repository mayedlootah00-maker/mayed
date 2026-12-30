const setupGuideSections = <(String, String)>[
  (
    'What Beta Two is',
    'Beta Two is a portable Windows app for automated real-money crypto investing on your own Binance spot account. There is no practice mode. Spot only: no leverage, futures, margin, or shorts. The strategy is not guaranteed. Crypto can drop a lot. Start with a small amount.',
  ),
  (
    'Install',
    'Download BetaTwo.exe. No installer is needed. If SmartScreen appears, click More info, then Run anyway. Settings stay next to the app in BetaTwoData, or in %APPDATA%\\BetaTwo if that folder cannot be written.',
  ),
  (
    'Binance API key',
    'Sign in at binance.com, open API Management, create a system-generated key named Beta Two, enable Reading and Enable Spot & Margin Trading, leave withdrawals OFF, leave futures and margin OFF, and restrict the key to trusted IPs if you can. Paste the key and secret into Beta Two and tap Save and test keys.',
  ),
  (
    'PIN, cap, and Allow',
    'Set your own 4-digit PIN. Choose a USDT cap of at least 50. Changing the cap, changing the PIN, or turning autopilot on needs the PIN. Read the risk screen, then press Allow automated investment. Allow does not buy immediately. Money stays in USDT while Beta Two watches.',
  ),
  (
    'How it buys and sells',
    'It watches top liquid coins only and uses Binance prices. It buys a step only when a picked coin has fallen, is well below its recent range, selling has slowed, and the price starts turning up from the low. A later step waits 24 hours and needs a price at least 3% lower. It keeps cash for deeper dips. It holds until that coin is at or within about 2% of a verified all-time high, then sells. If the all-time high is unavailable, it does not sell. You can choose sell all, or sell 80% and keep the rest.',
  ),
  (
    'Safety',
    'Total spend never exceeds the cap. Each coin has a limit. A max-loss floor pauses autopilot and alerts you. PAUSE / STOP ALL stops trading in one tap. Every action is logged with a plain-English reason. The app never withdraws funds.',
  ),
  (
    'AI Pick and AI Room',
    'AI Pick is the built-in rules score from news, trend, and size. AI Room can also ask Grok, Claude, ChatGPT, Gemini, or a local Ollama model if you enter your own keys or have Ollama installed. With no keys, the room shows the rules score only. AIs can suggest. They cannot place orders or change settings.',
  ),
  (
    'Support and updates',
    'Support chat sends a scrubbed message. Keys and the PIN are removed first. Balances are included only if you tick the box. On start and every 6 hours the app checks GitHub for a newer beta-two release. Update available appears only when a SHA-256 checksum is published. Autopilot pauses during the update and resumes after restart only if you did not press Pause during the download.',
  ),
  (
    'Check-ins with Mayed\'s desk',
    'Check-ins are on by default. Your Grok assistant sends Mayed\'s desk a short summary when it gets new market data, a pick, a status or holdings update, helper-bot output, or an error. The message includes the app version and an anonymous install id. It never includes API keys or the PIN. Exact balances are included only if you turn on Share balances with Mayed\'s desk. You can turn check-ins off in Settings. Pause can still happen immediately.',
  ),
  (
    'Helper bots',
    'A Grok assistant can read GROK_APP_NOTES.md. Helper bots may use only the local 127.0.0.1 API to read status, holdings, log, and picks, to check in with Mayed\'s desk, and to pause or resume. They must never receive keys or place orders. Before any step on your PC, Grok must explain that step and wait for your yes.',
  ),
];
