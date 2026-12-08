<#
.SYNOPSIS
  Run on a CTERA Portal server (Windows) or any Windows machine on the Portal's
  network: proves that this network reaches the Insight platform the way the
  Portal will.

.DESCRIPTION
  Names resolve, port 443 answers, the served certificate chain verifies against
  your CA, and the sign-on endpoint answers as the platform. Read-only. Exit code
  0 when every check passes, 1 otherwise. Paste the whole output to the person
  installing the platform.

.EXAMPLE
  .\portal-side-check.ps1 -AdminHost insight-admin.example.gov -UserHost insight.example.gov -CaBundle ca-bundle.pem
#>
param(
  [Parameter(Mandatory = $true)][string]$AdminHost,
  [Parameter(Mandatory = $true)][string]$UserHost,
  [string]$CaBundle = ""
)

if ($PSVersionTable.PSVersion.Major -lt 7) {
  Write-Host "ERROR: this script needs PowerShell 7 or later (pwsh); on Windows PowerShell 5.1 use the bash script from WSL or any Linux host on the Portal's network"
  exit 2
}
$ErrorActionPreference = "Continue"
$script:Failed = $false
function Pass($m) { Write-Host "PASS  $m" -ForegroundColor Green }
function Fail($m) { Write-Host "FAIL  $m" -ForegroundColor Red; $script:Failed = $true }
function Note($m) { Write-Host "      $m" }

if ($CaBundle -and -not (Test-Path $CaBundle)) { Write-Host "ERROR: $CaBundle is not a file"; exit 2 }

$caCerts = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2Collection
if ($CaBundle) {
  $caCerts.ImportFromPemFile((Resolve-Path $CaBundle)) | Out-Null
}

Write-Host "== this machine"
$src = $null
try {
  $src = (Get-NetRoute -DestinationPrefix "0.0.0.0/0" | Sort-Object RouteMetric | Select-Object -First 1 |
          ForEach-Object { (Get-NetIPAddress -InterfaceIndex $_.InterfaceIndex -AddressFamily IPv4 | Select-Object -First 1).IPAddress })
} catch { }
if (-not $src) { $src = "unknown" }
Write-Host "   source address: $src   (the platform's load balancer must admit the range this machine's traffic arrives from)"
Write-Host "   date: $((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'))  (a wrong clock fails certificate checks)"

foreach ($h in @($AdminHost, $UserHost)) {
  Write-Host ""
  Write-Host "== $h"
  $addrs = @()
  try {
    $addrs = [System.Net.Dns]::GetHostAddresses($h) | Where-Object { $_.AddressFamily -eq "InterNetwork" } | ForEach-Object { $_.ToString() }
  } catch { }
  if (-not $addrs) {
    Fail "$h does not resolve from this machine: the DNS records must name the platform's load balancer address (both names, same address)"
    continue
  }
  Pass "$h resolves to $($addrs -join ' ')"
  $first = $addrs[0]

  $client = New-Object System.Net.Sockets.TcpClient
  $task = $client.ConnectAsync($first, 443)
  $done = $false
  try { $done = $task.Wait(8000) } catch { }
  if ($done -and $client.Connected) {
    Pass "port 443 on $first accepts connections"
  } elseif ($task.IsFaulted) {
    Fail "port 443 on ${first}: connection refused. The address answers and nothing accepts: the load balancer's listener or its targets"
    $client.Close(); continue
  } else {
    Fail "port 443 on ${first}: no answer (timeout). Packets are dropped: the load balancer's security group does not admit $src's range, or there is no route from this network to $first"
    $client.Close(); continue
  }

  # Served chain: handshake with SNI = the host name; the callback keeps the leaf and
  # the certificates the server SENT (the chain's extra store), not what Windows can fetch.
  $script:leaf = $null
  $script:sent = @()
  $callback = [System.Net.Security.RemoteCertificateValidationCallback]{
    param($sender, $cert, $chain, $errors)
    $script:leaf = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($cert)
    $script:sent = @($chain.ChainPolicy.ExtraStore | ForEach-Object { $_ })
    $true
  }
  try {
    $ssl = New-Object System.Net.Security.SslStream($client.GetStream(), $false, $callback)
    $ssl.AuthenticateAsClient($h)
    $ssl.Dispose()
  } catch {
    Fail "TLS handshake with $h failed: $($_.Exception.Message)"
    $client.Close(); continue
  }
  $client.Close()
  Note "certificates the server sent: $(1 + $script:sent.Count) (the leaf and $($script:sent.Count) more)"
  Note "$($script:leaf.Subject)  <-  $($script:leaf.Issuer)"
  foreach ($c in $script:sent) { Note "$($c.Subject)  <-  $($c.Issuer)" }
  if (-not $CaBundle) {
    Note "no CA file given: the chain was not verified (pass -CaBundle ca-bundle.pem)"
  } else {
    $chain = New-Object System.Security.Cryptography.X509Certificates.X509Chain
    $chain.ChainPolicy.TrustMode = [System.Security.Cryptography.X509Certificates.X509ChainTrustMode]::CustomRootTrust
    $chain.ChainPolicy.CustomTrustStore.AddRange($caCerts)
    $chain.ChainPolicy.RevocationMode = [System.Security.Cryptography.X509Certificates.X509RevocationMode]::NoCheck
    $chain.ChainPolicy.DisableCertificateDownloads = $true
    foreach ($c in $script:sent) { [void]$chain.ChainPolicy.ExtraStore.Add($c) }
    if ($chain.Build($script:leaf)) {
      Pass "the certificates the server sent verify against $CaBundle"
    } else {
      $why = ($chain.ChainStatus | ForEach-Object { $_.StatusInformation.Trim() }) -join "; "
      Fail "the certificates the server sent do not verify against ${CaBundle}: $why. If the server sent only the leaf, the intermediates are missing from tls.crt (cteraops cert prepare builds it)"
    }
  }
}

Write-Host ""
Write-Host "== sign-on endpoint"
try {
  $r = Invoke-RestMethod -Uri "https://$AdminHost/dex/.well-known/openid-configuration" -TimeoutSec 15
  if ($r.issuer -eq "https://$AdminHost/dex") {
    Pass "https://$AdminHost/dex answers with its own issuer"
  } else {
    Fail "https://$AdminHost/dex answered with issuer $($r.issuer), expected https://$AdminHost/dex"
  }
} catch {
  Fail "https://$AdminHost/dex/.well-known/openid-configuration did not answer as the platform: $($_.Exception.Message)"
}

Write-Host ""
if (-not $script:Failed) {
  Write-Host "ALL PASSED: this network reaches the platform the way the Portal will."
  exit 0
}
Write-Host "FAILED: send this whole output to the person installing the platform."
exit 1
