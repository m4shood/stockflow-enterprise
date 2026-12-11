param([string]$Email = 'admin@stockflow.local', [string]$ViewerEmail = '')
$ErrorActionPreference = 'Stop'
$base = 'http://127.0.0.1:4000/api'

function Login([string]$Address) {
    $secure = Read-Host "Website password for $Address" -AsSecureString
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try {
        $body = @{email=$Address; password=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)} | ConvertTo-Json -Compress
        Invoke-RestMethod "$base/auth/login" -Method Post -ContentType 'application/json' -Body $body
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
        Remove-Variable body -ErrorAction SilentlyContinue
    }
}
function Api([string]$Method, [string]$Path, $Body = $null) {
    $argsMap = @{Uri="$base/$Path"; Method=$Method; Headers=$headers}
    if ($null -ne $Body) {
        $argsMap.ContentType = 'application/json'
        $argsMap.Body = ConvertTo-Json -InputObject $Body -Depth 8 -Compress
    }
    $response = Invoke-RestMethod @argsMap
    $response
}
function Check([bool]$Condition, [string]$Label) {
    if (-not $Condition) { throw "FAIL: $Label" }
    Write-Host "PASS: $Label"
}
function Reject([string]$Method, [string]$Path, $Body, [int]$Status, [string]$Label) {
    try { $null = Api $Method $Path $Body }
    catch {
        if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq $Status) {
            Write-Host "PASS: $Label (HTTP $Status)"
            return
        }
        throw
    }
    throw "FAIL: $Label was accepted"
}
function Stock([int]$Warehouse) {
    $result = @(Api 'GET' "inventory?product_id=$productId&warehouse_id=$Warehouse")
    if ($result.Count -eq 0) { return 0 }
    return [int]$result[0].quantity
}
function AuditCount {
    $result = @(Api 'GET' 'audit?limit=500' | Where-Object { [int]$_.product_id -eq $productId })
    return $result.Count
}
function Adjust([int]$Warehouse, [string]$Direction, [int]$Quantity) {
    $null = Api 'POST' 'inventory/adjustments' @{product_id=$productId; warehouse_id=$Warehouse; direction=$Direction; quantity=$Quantity; reason="Integration test $stamp"}
}

Write-Host 'This test creates a demo product and two orders in the local database.'
Write-Host 'Successful runs clear the test stock and deactivate the product, but keep history.'
Check ((Invoke-RestMethod "$base/health").database -eq 'connected') 'Database connected'
$login = Login $Email
Check ($login.user.role -in @('ADMIN','MANAGER')) 'Editor login'
$headers = @{Authorization="Bearer $($login.token)"}
$categories = @(Api 'GET' 'categories')
$warehouses = @(Api 'GET' 'warehouses')
$suppliers = @(Api 'GET' 'suppliers')
Check ($categories.Count -ge 1 -and $warehouses.Count -ge 2 -and $suppliers.Count -ge 1) 'Required sample data exists'
$from = [int]$warehouses[0].warehouse_id
$to = [int]$warehouses[1].warehouse_id
$stamp = [guid]::NewGuid().ToString('N').Substring(0,12)
$sku = "TEST-$stamp"
$product = @{sku=$sku; name="Integration test $stamp"; category_id=[int]$categories[0].id; unit_cost=100; selling_price=150; reorder_level=3; is_active=$true; description='Local integration test'}
$productId = [int](Api 'POST' 'products' $product).id
Write-Host "Test product ID: $productId ($sku)"
$product.name = "Integration test updated $stamp"
$null = Api 'PUT' "products/$productId" $product
$found = @(Api 'GET' "products?q=$sku" | Where-Object { [int]$_.id -eq $productId })
Check ($found.Count -eq 1 -and $found[0].name -eq $product.name) 'Create, edit and search product'
Reject 'POST' 'products' $product 409 'Duplicate SKU blocked'
Adjust $from 'IN' 20
Check ((Stock $from) -eq 20) 'Stock-in: 20 units'
Adjust $from 'OUT' 5
Check ((Stock $from) -eq 15) 'Stock-out: 15 units left'
$null = Api 'POST' 'transfers' @{product_id=$productId; from_warehouse=$from; to_warehouse=$to; quantity=5}
Check ((Stock $from) -eq 10 -and (Stock $to) -eq 5) 'Transfer: 10 source / 5 destination'
$beforeAudit = AuditCount
Reject 'POST' 'transfers' @{product_id=$productId; from_warehouse=$from; to_warehouse=$to; quantity=999999} 409 'Insufficient stock blocked'
Reject 'POST' 'transfers' @{product_id=$productId; from_warehouse=$from; to_warehouse=$from; quantity=1} 400 'Same warehouse blocked'
$missing = 2147483647
if (@($warehouses | Where-Object { [int]$_.warehouse_id -eq $missing }).Count -eq 0) {
    Reject 'POST' 'transfers' @{product_id=$productId; from_warehouse=$from; to_warehouse=$missing; quantity=1} 409 'Invalid destination blocked'
} else { throw 'Choose an unused warehouse ID for the rollback test' }
Check ((Stock $from) -eq 10 -and (Stock $to) -eq 5 -and (AuditCount) -eq $beforeAudit) 'Failed operations leave stock and audit unchanged'
$orderId = [int](Api 'POST' 'purchase-orders' @{supplier_id=[int]$suppliers[0].id; warehouse_id=$to}).id
Write-Host "Test order ID: $orderId"
$null = Api 'PUT' "purchase-orders/$orderId/items/$productId" @{quantity=7; unit_cost=100}
$null = Api 'POST' "purchase-orders/$orderId/status" @{action='ORDER'}
Check ((Api 'GET' "purchase-orders/$orderId").order.status -eq 'ORDERED') 'Purchase order placed'
$null = Api 'POST' "purchase-orders/$orderId/status" @{action='RECEIVE'}
$detail = Api 'GET' "purchase-orders/$orderId"
Check ($detail.order.status -eq 'RECEIVED' -and (Stock $to) -eq 12) 'Purchase order received and stock increased'
Check (@($detail.history).Count -eq 2) 'Order status history recorded'
Reject 'POST' "purchase-orders/$orderId/status" @{action='RECEIVE'} 409 'Duplicate receipt blocked'
Check ((Stock $to) -eq 12) 'Duplicate receipt did not increase stock'
$cancelId = [int](Api 'POST' 'purchase-orders' @{supplier_id=[int]$suppliers[0].id; warehouse_id=$to}).id
Write-Host "Cancellation test order ID: $cancelId"
$null = Api 'PUT' "purchase-orders/$cancelId/items/$productId" @{quantity=2; unit_cost=100}
$null = Api 'POST' "purchase-orders/$cancelId/status" @{action='CANCEL'}
Check ((Api 'GET' "purchase-orders/$cancelId").order.status -eq 'CANCELLED') 'Purchase order cancelled'
Reject 'POST' "purchase-orders/$cancelId/status" @{action='RECEIVE'} 409 'Cancelled order cannot be received'
Check ((Stock $to) -eq 12 -and (AuditCount) -ge 5) 'Inventory audit records and stock verified'
foreach ($path in @('dashboard','reports/rankings','reports/warehouse-values','reports/supplier-spending')) {
    $null = Api 'GET' $path
    Write-Host "PASS: $path"
}
if ($ViewerEmail) {
    $editorHeaders = $headers
    $viewer = Login $ViewerEmail
    Check ($viewer.user.role -eq 'VIEWER') 'Viewer login'
    $headers = @{Authorization="Bearer $($viewer.token)"}
    $null = Api 'GET' 'dashboard'
    Reject 'POST' 'products' @{} 403 'Viewer write blocked'
    Reject 'GET' 'audit' $null 403 'Viewer audit access blocked'
    $headers = $editorHeaders
} else { Write-Host 'SKIP: viewer checks (provide -ViewerEmail to test)' }
Adjust $from 'OUT' 10
Adjust $to 'OUT' 12
Check ((Stock $from) -eq 0 -and (Stock $to) -eq 0) 'Test stock cleared'
$null = Api 'PATCH' "products/$productId/active" @{is_active=$false}
$found = @(Api 'GET' "products?q=$sku")
Check ($found.Count -eq 1 -and -not [bool]$found[0].is_active) 'Test product deactivated'
Write-Host 'Integration tests passed. Historical test records remain in the database.'
