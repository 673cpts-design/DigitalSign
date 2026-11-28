#requires -Version 7.0
[CmdletBinding()]
param([string]$WebRoot = (Split-Path -Parent $PSScriptRoot))

$ErrorActionPreference = 'Stop'
$cacheDirectory = Join-Path $WebRoot 'daily-observances'
$null = [IO.Directory]::CreateDirectory($cacheDirectory)
$today = [DateTime]::Today
$culture = [Globalization.CultureInfo]::InvariantCulture
$card = '(?is)<h2\b[^>]*>\s*<a\s+href="https://www\.checkiday\.com/[a-f0-9]{32}/[^"]+"[^>]*>(?<name>[^<]+)</a>\s*</h2>'
foreach ($offset in 0..6) {
    $date = $today.AddDays($offset)
    $key = $date.ToString('yyyy-MM-dd', $culture)
    $path = Join-Path $cacheDirectory "$key.json"
    $temp = "$path.$([guid]::NewGuid()).tmp"
    try {
        if (Test-Path -LiteralPath $path) {
            try {
                $cached = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
                if ($cached.date -eq $key -and $cached.names.Count -gt 0) { continue }
            } catch { Write-Verbose "Rebuilding invalid cache for $key" }
        }
        $uri = 'https://www.checkiday.com/' + $date.ToString('M/d/yyyy', $culture)
        $html = (Invoke-WebRequest -Uri $uri -TimeoutSec 20 -ErrorAction Stop).Content
        $heading = [regex]::Match($html, '(?is)<h1\b[^>]*>Holidays for ([^<]+)</h1>')
        $actualDate = $heading.Groups[1].Value -replace '(?<=\d)(st|nd|rd|th)\b',''
        if ($actualDate -ne $date.ToString('dddd, MMMM d, yyyy', $culture)) {
            throw "Unexpected date heading from $uri"
        }
        $dailySection = ($html -split '(?i)Multi-day Events Continuing on', 2)[0]
        $names = @([regex]::Matches($dailySection, $card) | ForEach-Object {
            [Net.WebUtility]::HtmlDecode($_.Groups['name'].Value).Trim()
        } | Select-Object -Unique)
        if (!$names.Count) { throw "No daily observances found at $uri" }
        $json = [ordered]@{ date = $key; source = $uri; names = $names } | ConvertTo-Json
        [IO.File]::WriteAllText($temp, $json)
        [IO.File]::Move($temp, $path, $true)
        Write-Host "$key - saved $($names.Count) observances."
    } catch {
        Write-Warning "Daily observances for $key could not be updated. $_"
        break
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}
