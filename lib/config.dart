/// Fill these in before a build that should send support mail.
/// Leave the placeholder text to keep support sending turned off.
const supportWebhookUrl = 'SUPPORT_WEBHOOK_URL';
const supportRepliesUrl = 'SUPPORT_REPLIES_URL';

const appVersion = '2.0.1';
const githubOwner = 'mayedlootah00-maker';
const githubRepo = 'mayed';
const releaseTagPrefix = 'beta-two-';
const minCapUsd = 50.0;

bool isConfiguredUrl(String value) {
  final text = value.trim();
  if (text.isEmpty) return false;
  if (text == 'SUPPORT_WEBHOOK_URL' || text == 'SUPPORT_REPLIES_URL') return false;
  final uri = Uri.tryParse(text);
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
}
