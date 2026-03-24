# New Local Wildcard Cert

PowerShell script to generate a self-signed wildcard certificate for a domain, trust it in the current user's Windows certificate stores, and export files ready for import into Nginx Proxy Manager.

## What it does

Given a base domain such as `home.arpa`, the script creates certificate coverage for:

- `*.home.arpa`
- `home.arpa`

It then:

- writes a PEM certificate file for Nginx Proxy Manager
- writes a PEM private key file for Nginx Proxy Manager
- writes `.cer` and `.pfx` exports
- writes the generated PFX password to a text file
- imports the certificate into:
  - `CurrentUser\Root`
  - `CurrentUser\My`

## Requirements

- Windows
- PowerShell 7 or later

## Files

- `New-LocalWildcardCert.ps1`
- `README.md`

## Usage

Open PowerShell 7 and run:

```powershell
.\New-LocalWildcardCert.ps1 -Domain home.arpa
```

Another example:

```powershell
.\New-LocalWildcardCert.ps1 -Domain domain.com
```

Optional parameters:

```powershell
.\New-LocalWildcardCert.ps1 `
  -Domain home.arpa `
  -OutputDir .\wildcard-cert `
  -YearsValid 3 `
  -FriendlyName "Local Wildcard Certificate"
```

## Parameters

### `-Domain`
Required. Base domain to issue the wildcard certificate for.

Examples:

- `home.arpa`
- `domain.com`

The script automatically creates:

- `*.DOMAIN`
- `DOMAIN`

### `-OutputDir`
Optional. Directory where exported files are written.

Default:

```text
.\wildcard-cert
```

### `-YearsValid`
Optional. Number of years the certificate should remain valid.

Default:

```text
3
```

### `-FriendlyName`
Optional. Friendly name written into the Windows certificate metadata.

Default:

```text
Local Wildcard Certificate
```

## Output files

For `-Domain home.arpa`, the script writes:

- `wildcard-home.arpa.crt`
- `wildcard-home.arpa.key`
- `wildcard-home.arpa.cer`
- `wildcard-home.arpa.pfx`
- `wildcard-home.arpa-password.txt`

## Nginx Proxy Manager import

In Nginx Proxy Manager:

1. Go to **SSL Certificates**
2. Choose **Add SSL Certificate**
3. Choose **Custom**
4. Paste the contents of:
   - `wildcard-<domain>.crt` into the certificate field
   - `wildcard-<domain>.key` into the private key field

Then assign that certificate to proxy hosts such as:

- `dockhand.home.arpa`
- `sonarr.home.arpa`
- `radarr.home.arpa`

## Notes

This creates a self-signed leaf certificate and trusts it locally by importing it into the current user's trust store.

That is suitable for a single machine or a tightly controlled lab setup. If you later want broader trust across multiple devices, a local certificate authority model is cleaner.

## Example workflow

1. Run:

```powershell
.\New-LocalWildcardCert.ps1 -Domain home.arpa
```

2. Add local DNS or hosts entries so names resolve to your Docker Desktop host
3. Import the generated `.crt` and `.key` into Nginx Proxy Manager
4. Assign the certificate to your local proxy hosts
5. Browse to:

```text
https://dockhand.home.arpa
```

## License

MIT
