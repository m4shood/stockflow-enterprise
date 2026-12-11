$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
if (Test-Path '.env') { throw '.env already exists. Keep it or rename it before running setup again.' }
$secure = Read-Host 'MySQL stockflow_app password (not root)' -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
    $plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
    if ([string]::IsNullOrEmpty($plain)) { throw 'Password is empty' }
    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($plain))
    $secret = node -e "process.stdout.write(require('crypto').randomBytes(48).toString('hex'))"
    if ($LASTEXITCODE -ne 0 -or $secret.Length -lt 32) { throw 'Could not generate JWT secret' }
    @(
      'PORT=4000', 'DB_HOST=127.0.0.1', 'DB_PORT=3306',
      'DB_NAME=stockflow_enterprise', 'DB_USER=stockflow_app',
      "DB_PASSWORD_B64=$encoded", "JWT_SECRET=$secret",
      'FRONTEND_ORIGIN=http://localhost:5173'
    ) | Set-Content -LiteralPath '.env' -Encoding ASCII
    Write-Host 'Created backend/.env. Do not commit this file.'
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
    Remove-Variable plain, encoded, secret -ErrorAction SilentlyContinue
}
