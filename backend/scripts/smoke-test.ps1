param([string]$Email = 'admin@stockflow.local')
$ErrorActionPreference = 'Stop'
$base = 'http://127.0.0.1:4000/api'
$health = Invoke-RestMethod "$base/health"
if ($health.database -ne 'connected') { throw 'Health check failed' }
Write-Host 'PASS: database connected'
$secure = Read-Host "Website password for $Email" -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
    $body = @{email=$Email; password=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)} | ConvertTo-Json -Compress
    $login = Invoke-RestMethod "$base/auth/login" -Method Post -ContentType 'application/json' -Body $body
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
    Remove-Variable body -ErrorAction SilentlyContinue
}
if (-not $login.token) { throw 'Login did not return a token' }
$headers = @{Authorization="Bearer $($login.token)"}
Write-Host "PASS: login ($($login.user.role))"
foreach ($path in @('auth/me','dashboard','products','categories','suppliers','warehouses','inventory','inventory/adjustments','transfers','purchase-orders','reports/rankings','reports/warehouse-values','reports/supplier-spending')) {
    $null = Invoke-RestMethod "$base/$path" -Headers $headers
    Write-Host "PASS: $path"
}
if ($login.user.role -in @('ADMIN','MANAGER')) {
    $null = Invoke-RestMethod "$base/audit" -Headers $headers
    Write-Host 'PASS: audit'
}
try {
    $null = Invoke-RestMethod "$base/products"
    throw 'Unauthenticated access was not blocked'
} catch {
    if (-not $_.Exception.Response -or [int]$_.Exception.Response.StatusCode -ne 401) { throw }
    Write-Host 'PASS: unauthenticated access blocked'
}
Write-Host 'Read-only smoke tests passed.'
