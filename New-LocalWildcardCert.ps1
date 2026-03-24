param(
    [Parameter(Mandatory = $true)]
    [string]$Domain,

    [string]$OutputDir = ".\wildcard-cert",
    [int]$YearsValid = 3,
    [string]$FriendlyName = "Local Wildcard Certificate"
)

$ErrorActionPreference = "Stop"

function New-RandomPassword {
    param([int]$Length = 24)

    $chars = 'abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789!@$%*+-_=?'
    -join ((1..$Length) | ForEach-Object { $chars[(Get-Random -Minimum 0 -Maximum $chars.Length)] })
}

function Write-PemFile {
    param(
        [string]$Path,
        [string]$Header,
        [string]$Footer,
        [byte[]]$Bytes
    )

    $base64 = [Convert]::ToBase64String($Bytes)
    $lines = ($base64 -split '(.{1,64})' | Where-Object { $_ -and $_.Trim() -ne '' })

    $content = @(
        $Header
        $lines
        $Footer
    ) -join [Environment]::NewLine

    [IO.File]::WriteAllText($Path, $content, [Text.Encoding]::ASCII)
}

if ([string]::IsNullOrWhiteSpace($Domain)) {
    throw "Domain cannot be empty."
}

$Domain = $Domain.Trim().TrimStart('*.')
if ($Domain -match '^\.$' -or $Domain -notmatch '^[A-Za-z0-9.-]+$') {
    throw "Invalid domain value: $Domain"
}

$resolvedOutputDir = [IO.Path]::GetFullPath($OutputDir)
New-Item -ItemType Directory -Path $resolvedOutputDir -Force | Out-Null

$wildcard = "*.$Domain"
$dnsNames = @($wildcard, $Domain) | Select-Object -Unique

$notBefore = [DateTimeOffset]::UtcNow.AddMinutes(-5)
$notAfter = $notBefore.AddYears($YearsValid)

$rsa = [Security.Cryptography.RSA]::Create(3072)

$dn = [Security.Cryptography.X509Certificates.X500DistinguishedName]::new("CN=$wildcard")
$req = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
    $dn,
    $rsa,
    [Security.Cryptography.HashAlgorithmName]::SHA256,
    [Security.Cryptography.RSASignaturePadding]::Pkcs1
)

$ku = [Security.Cryptography.X509Certificates.X509KeyUsageExtension]::new(
    [Security.Cryptography.X509Certificates.X509KeyUsageFlags]::DigitalSignature -bor
    [Security.Cryptography.X509Certificates.X509KeyUsageFlags]::KeyEncipherment,
    $true
)
$req.CertificateExtensions.Add($ku)

$ekuOids = [Security.Cryptography.OidCollection]::new()
[void]$ekuOids.Add([Security.Cryptography.Oid]::new("1.3.6.1.5.5.7.3.1")) # Server Authentication
$eku = [Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension]::new($ekuOids, $true)
$req.CertificateExtensions.Add($eku)

$san = [Security.Cryptography.X509Certificates.SubjectAlternativeNameBuilder]::new()
foreach ($name in $dnsNames) {
    $san.AddDnsName($name)
}
$req.CertificateExtensions.Add($san.Build())

$basic = [Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new($false, $false, 0, $true)
$req.CertificateExtensions.Add($basic)

$ski = [Security.Cryptography.X509Certificates.X509SubjectKeyIdentifierExtension]::new($req.PublicKey, $false)
$req.CertificateExtensions.Add($ski)

$cert = $req.CreateSelfSigned($notBefore, $notAfter)

$pfxPassword = New-RandomPassword
$pfxBytes = $cert.Export([Security.Cryptography.X509Certificates.X509ContentType]::Pfx, $pfxPassword)

$flags = [Security.Cryptography.X509Certificates.X509KeyStorageFlags]::Exportable -bor `
         [Security.Cryptography.X509Certificates.X509KeyStorageFlags]::PersistKeySet

$cert = [Security.Cryptography.X509Certificates.X509Certificate2]::new($pfxBytes, $pfxPassword, $flags)
if ($FriendlyName) {
    $cert.FriendlyName = $FriendlyName
}

$baseName = "wildcard-$Domain"
$crtPath = Join-Path $resolvedOutputDir "$baseName.crt"
$keyPath = Join-Path $resolvedOutputDir "$baseName.key"
$cerPath = Join-Path $resolvedOutputDir "$baseName.cer"
$pfxPath = Join-Path $resolvedOutputDir "$baseName.pfx"
$pwdPath = Join-Path $resolvedOutputDir "$baseName-password.txt"

$certBytes = $cert.Export([Security.Cryptography.X509Certificates.X509ContentType]::Cert)
[IO.File]::WriteAllBytes($cerPath, $certBytes)

Write-PemFile -Path $crtPath `
    -Header "-----BEGIN CERTIFICATE-----" `
    -Footer "-----END CERTIFICATE-----" `
    -Bytes $certBytes

$rsaPrivate = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert)
if (-not $rsaPrivate) {
    throw "Failed to export the RSA private key."
}
$keyBytes = $rsaPrivate.ExportPkcs8PrivateKey()

Write-PemFile -Path $keyPath `
    -Header "-----BEGIN PRIVATE KEY-----" `
    -Footer "-----END PRIVATE KEY-----" `
    -Bytes $keyBytes

[IO.File]::WriteAllBytes($pfxPath, $pfxBytes)
[IO.File]::WriteAllText($pwdPath, $pfxPassword, [Text.Encoding]::UTF8)

$root = New-Object Security.Cryptography.X509Certificates.X509Store("Root","CurrentUser")
$root.Open("ReadWrite")
$root.Add($cert)
$root.Close()

$my = New-Object Security.Cryptography.X509Certificates.X509Store("My","CurrentUser")
$my.Open("ReadWrite")
$my.Add($cert)
$my.Close()

Write-Host ""
Write-Host "Certificate created for:"
$dnsNames | ForEach-Object { Write-Host "  $_" }

Write-Host ""
Write-Host "Files written to:"
Write-Host "  $resolvedOutputDir"

Write-Host ""
Write-Host "NPM import files:"
Write-Host "  Certificate: $crtPath"
Write-Host "  Private key: $keyPath"

Write-Host ""
Write-Host "Additional files:"
Write-Host "  CER: $cerPath"
Write-Host "  PFX: $pfxPath"
Write-Host "  PFX password file: $pwdPath"

Write-Host ""
Write-Host "Trusted stores updated:"
Write-Host "  CurrentUser\\Root"
Write-Host "  CurrentUser\\My"

Write-Host ""
Write-Host "Thumbprint: $($cert.Thumbprint)"
Write-Host "Valid until: $($cert.NotAfter)"
