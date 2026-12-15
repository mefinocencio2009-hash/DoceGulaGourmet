# fix-encoding.ps1 - Corrige mojibake (double-encoded UTF-8) nos arquivos
$ErrorActionPreference = 'Stop'

function CorrigirArquivo($caminho) {
    $bytes = [System.IO.File]::ReadAllBytes($caminho)
    $resultado = New-Object System.Collections.Generic.List[byte]
    $i = 0
    $corrigido = $false

    while ($i -lt $bytes.Length) {
        # Padrao: C3 83 C2 XX -> C3 XX (chars U+00C0-U+00FF: A, E, I, O, U, C com acento)
        if ($i + 3 -lt $bytes.Length -and
            $bytes[$i] -eq 0xC3 -and
            $bytes[$i+1] -eq 0x83 -and
            $bytes[$i+2] -eq 0xC2) {
            $resultado.Add([byte]0xC3)
            $resultado.Add($bytes[$i+3])
            $i += 4
            $corrigido = $true
        }
        # Padrao: C3 82 C2 XX -> C2 XX (chars U+0080-U+00BF: simbolos)
        elseif ($i + 3 -lt $bytes.Length -and
                $bytes[$i] -eq 0xC3 -and
                $bytes[$i+1] -eq 0x82 -and
                $bytes[$i+2] -eq 0xC2) {
            $resultado.Add([byte]0xC2)
            $resultado.Add($bytes[$i+3])
            $i += 4
            $corrigido = $true
        }
        # Padrao: C3 A2 E2 82 AC E2 80 9D -> E2 80 94 (travessao —)
        elseif ($i + 8 -lt $bytes.Length -and
                $bytes[$i]   -eq 0xC3 -and $bytes[$i+1] -eq 0xA2 -and
                $bytes[$i+2] -eq 0xE2 -and $bytes[$i+3] -eq 0x82 -and
                $bytes[$i+4] -eq 0xAC -and
                $bytes[$i+5] -eq 0xE2 -and $bytes[$i+6] -eq 0x80 -and
                $bytes[$i+7] -eq 0x9D) {
            $resultado.Add([byte]0xE2); $resultado.Add([byte]0x80); $resultado.Add([byte]0x94)
            $i += 8
            $corrigido = $true
        }
        # Padrao: C3 A2 E2 82 AC E2 80 9C -> E2 80 9C (aspa “)
        elseif ($i + 8 -lt $bytes.Length -and
                $bytes[$i]   -eq 0xC3 -and $bytes[$i+1] -eq 0xA2 -and
                $bytes[$i+2] -eq 0xE2 -and $bytes[$i+3] -eq 0x82 -and
                $bytes[$i+4] -eq 0xAC -and
                $bytes[$i+5] -eq 0xE2 -and $bytes[$i+6] -eq 0x80 -and
                $bytes[$i+7] -eq 0x9C) {
            $resultado.Add([byte]0xE2); $resultado.Add([byte]0x80); $resultado.Add([byte]0x9C)
            $i += 8
            $corrigido = $true
        }
        # Padrao: C3 A2 E2 82 AC E2 80 9D -> E2 80 9D (aspa ”)
        elseif ($i + 8 -lt $bytes.Length -and
                $bytes[$i]   -eq 0xC3 -and $bytes[$i+1] -eq 0xA2 -and
                $bytes[$i+2] -eq 0xE2 -and $bytes[$i+3] -eq 0x82 -and
                $bytes[$i+4] -eq 0xAC -and
                $bytes[$i+5] -eq 0xE2 -and $bytes[$i+6] -eq 0x80 -and
                $bytes[$i+7] -eq 0x9C) {
            $resultado.Add([byte]0xE2); $resultado.Add([byte]0x80); $resultado.Add([byte]0x9C)
            $i += 8
            $corrigido = $true
        }
        else {
            $resultado.Add($bytes[$i])
            $i++
        }
    }

    if ($corrigido) {
        [System.IO.File]::WriteAllBytes($caminho, $resultado.ToArray())
        return $true
    }
    return $false
}

$publicDir = Join-Path (Get-Location) "public"
$srcDir = Join-Path (Get-Location) "src"
$corrigidos = 0
$total = 0

Write-Host ""
Write-Host "Escaneando arquivos..." -ForegroundColor Cyan
Write-Host ""

Get-ChildItem -Path $publicDir -Recurse -File -Include *.html,*.js,*.css,*.json | ForEach-Object {
    $total++
    if (CorrigirArquivo $_.FullName) {
        $rel = $_.FullName.Replace((Get-Location).Path + "\", "")
        Write-Host "  Corrigido: $rel" -ForegroundColor Green
        $corrigidos++
    }
}

Get-ChildItem -Path $srcDir -Recurse -File -Include *.js | ForEach-Object {
    $total++
    if (CorrigirArquivo $_.FullName) {
        $rel = $_.FullName.Replace((Get-Location).Path + "\", "")
        Write-Host "  Corrigido: $rel" -ForegroundColor Green
        $corrigidos++
    }
}

Write-Host ""
Write-Host "==================================" -ForegroundColor Cyan
Write-Host "Total de arquivos: $total" -ForegroundColor Yellow
Write-Host "Corrigidos: $corrigidos" -ForegroundColor $(if ($corrigidos -gt 0) { "Green" } else { "Yellow" })
Write-Host "==================================" -ForegroundColor Cyan
Write-Host ""

if ($corrigidos -eq 0) {
    Write-Host "Nenhum arquivo com mojibake detectado." -ForegroundColor Yellow
    Write-Host "Se ainda ve caracteres estranhos, me manda um exemplo." -ForegroundColor Yellow
} else {
    Write-Host "Pronto! Recarregue o site com Ctrl+Shift+R" -ForegroundColor Green
}