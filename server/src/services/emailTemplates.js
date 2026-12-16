const BRAND_PRIMARY = '#00426B';
const BRAND_SURFACE = '#F4F8FB';
const BRAND_BORDER = '#D9E5EE';
const TEXT_PRIMARY = '#102A43';
const TEXT_SECONDARY = '#486581';

function escapeHtml(value) {
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function normalizeDisplayName(displayName) {
  if (typeof displayName !== 'string') {
    return null;
  }
  const trimmed = displayName.trim();
  return trimmed.length > 0 ? trimmed : null;
}

/**
 * Pure renderer for Kheyal's password recovery OTP email.
 * Never logs or persists rendered content.
 */
function renderPasswordResetOtpEmail({ displayName, otp, expiresMinutes }) {
  if (typeof otp !== 'string' || otp.trim().length === 0) {
    throw new TypeError('A non-empty OTP string is required.');
  }
  if (!Number.isFinite(expiresMinutes) || expiresMinutes <= 0) {
    throw new TypeError('A positive expiresMinutes number is required.');
  }

  const safeName = normalizeDisplayName(displayName);
  const plainGreeting = safeName ? `Hi ${safeName},` : 'Hi there,';
  const htmlGreeting = safeName ? `Hi ${escapeHtml(safeName)},` : 'Hi there,';
  const minuteUnit = expiresMinutes === 1 ? 'minute' : 'minutes';
  const safeOtp = otp.trim();
  const htmlOtp = escapeHtml(safeOtp);

  const subject = 'Your Kheyal password reset code';

  const text = [
    plainGreeting,
    '',
    'We received a request to reset your Kheyal account password.',
    '',
    `Your 6-digit verification code is: ${safeOtp}`,
    '',
    `This code expires in ${expiresMinutes} ${minuteUnit} and can only be used once.`,
    '',
    'If you did not request a password reset, you can safely ignore this email. Your password will remain unchanged.',
    '',
    '— Kheyal',
    'Plan Smart. Move Forward.',
  ].join('\n');

  const html = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${escapeHtml(subject)}</title>
</head>
<body style="margin:0;padding:24px;background-color:${BRAND_SURFACE};font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;color:${TEXT_PRIMARY};">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:520px;margin:0 auto;background-color:#FFFFFF;border:1px solid ${BRAND_BORDER};border-radius:12px;overflow:hidden;">
    <tr>
      <td style="background-color:${BRAND_PRIMARY};padding:20px 28px;">
        <h1 style="margin:0;font-size:20px;line-height:1.3;color:#FFFFFF;font-weight:700;letter-spacing:0.2px;">Kheyal</h1>
        <p style="margin:4px 0 0;font-size:12px;color:#D9E5EE;">Plan Smart. Move Forward.</p>
      </td>
    </tr>
    <tr>
      <td style="padding:28px;">
        <p style="margin:0 0 16px;font-size:15px;line-height:1.5;color:${TEXT_PRIMARY};">${htmlGreeting}</p>
        <p style="margin:0 0 20px;font-size:15px;line-height:1.5;color:${TEXT_PRIMARY};">
          We received a request to reset your Kheyal account password. Enter the 6-digit verification code below to continue:
        </p>
        <div style="margin:24px 0;padding:18px 20px;background-color:${BRAND_SURFACE};border:1px solid ${BRAND_BORDER};border-radius:10px;text-align:center;">
          <span style="display:inline-block;font-size:32px;line-height:1.2;font-weight:700;letter-spacing:8px;color:${BRAND_PRIMARY};font-family:'Courier New',Courier,monospace;">${htmlOtp}</span>
        </div>
        <p style="margin:0 0 16px;font-size:14px;line-height:1.5;color:${TEXT_PRIMARY};">
          This code expires in <strong>${expiresMinutes} ${minuteUnit}</strong> and can only be used once.
        </p>
        <p style="margin:0;font-size:13px;line-height:1.5;color:${TEXT_SECONDARY};">
          If you did not request a password reset, you can safely ignore this email. Your password will remain unchanged.
        </p>
      </td>
    </tr>
  </table>
</body>
</html>`;

  return { subject, text, html };
}

module.exports = {
  BRAND_PRIMARY,
  escapeHtml,
  renderPasswordResetOtpEmail,
};
