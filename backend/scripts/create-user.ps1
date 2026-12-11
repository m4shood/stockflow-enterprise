param([string]$Email = 'admin@stockflow.local', [ValidateSet('ADMIN','MANAGER','VIEWER')][string]$Role = 'ADMIN')
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$secure = Read-Host "New website password for $Email (at least 12 characters)" -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
    $env:STOCKFLOW_NEW_USER_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
    npm run create-user -- $Email $Role
    if ($LASTEXITCODE -ne 0) { throw 'Could not create user' }
} finally {
    Remove-Item Env:STOCKFLOW_NEW_USER_PASSWORD -ErrorAction SilentlyContinue
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
}
