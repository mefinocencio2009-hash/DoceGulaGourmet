# fix-sw-external.ps1
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

$path = "public\sw.js"
$c = [System.IO.File]::ReadAllText((Join-Path (Get-Location) $path), [System.Text.Encoding]::UTF8)

if ($c -notmatch 'url\.origin !== location\.origin') {
    $c = $c -replace "const \{ request \} = e;", "const { request } = e;`n  const url0 = new URL(request.url);`n  if (url0.origin !== location.origin) return;"
    [System.IO.File]::WriteAllText((Join-Path (Get-Location) $path), $c, $utf8)
    Write-Host "OK  sw.js: recursos externos nao serao interceptados" -ForegroundColor Green
} else {
    Write-Host "OK  sw.js ja tem a verificacao" -ForegroundColor Green
}