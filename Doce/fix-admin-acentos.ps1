# fix-admin-acentos.ps1 - Adiciona link admin + corrige mojibake + acentos
$ErrorActionPreference = 'Stop'
$utf8 = [System.Text.UTF8Encoding]::new($false)

# Chars de acento (ASCII no source, viram UTF-8 correto no arquivo)
$aa = [char]0x00E1  # a agudo
$at = [char]0x00E3  # a til
$cc = [char]0x00E7  # c cedilha
$ec = [char]0x00EA  # e circunflexo
$Uu = [char]0x00DA  # U agudo
$AA = [char]0x00C1  # A agudo
$Ee = [char]0x00C9  # E agudo
$Ua = [char]0x00FA  # u agudo
$Oa = [char]0x00F3  # o agudo
$Uo = [char]0x00F4  # o circunflexo
$Ca = [char]0x00C7  # C cedilha

function Read-File($p) {
    if (-not (Test-Path $p)) { return $null }
    return [System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8)
}
function Write-File($p, $c) {
    [System.IO.File]::WriteAllText($p, $c, $utf8)
}

# === 1. LINK "SOU ADMINISTRADOR" NO MODAL ===
Write-Host "=== 1. Adicionando link admin ao modal ===" -ForegroundColor Cyan

$idxPath = "public\index.html"
$c = Read-File $idxPath
if ($c -and -not $c.Contains('Sou administrador')) {
    $oldToggle = '<p class="login-toggle"><a href="#" id="toggle-cadastro">'
    # Encontrar linha completa do toggle-cadastro
    $linhaOld = '<p class="login-toggle"><a href="#" id="toggle-cadastro">Nao tem conta? Cadastre-se</a></p>'
    $linhaNew = '<p class="login-toggle"><a href="#" id="toggle-cadastro">Nao tem conta? Cadastre-se</a></p>
      <p class="login-toggle" style="margin-top:.75rem;padding-top:.75rem;border-top:1px solid var(--borda);font-size:.8rem"><a href="/admin/login.html" style="color:var(--texto-secundario)">Sou administrador</a></p>'
    if ($c.Contains($linhaOld)) {
        $c = $c.Replace($linhaOld, $linhaNew)
        Write-File $idxPath $c
        Write-Host "  OK  Link 'Sou administrador' adicionado" -ForegroundColor Green
    } elseif ($c.Contains('Nao tem conta? Cadastre-se')) {
        # fallback: insere depois do toggle existente
        $c = $c.Replace('Nao tem conta? Cadastre-se</a></p>',
            'Nao tem conta? Cadastre-se</a></p><p class="login-toggle" style="margin-top:.75rem;padding-top:.75rem;border-top:1px solid var(--borda);font-size:.8rem"><a href="/admin/login.html" style="color:var(--texto-secundario)">Sou administrador</a></p>')
        Write-File $idxPath $c
        Write-Host "  OK  Link adicionado (fallback)" -ForegroundColor Green
    } else {
        Write-Host "  SKIP - modal nao encontrado" -ForegroundColor Yellow
    }
} else {
    Write-Host "  OK  Link ja existe" -ForegroundColor DarkGray
}

# === 2. CORRIGIR MOJIBAKE ===
Write-Host ""
Write-Host "=== 2. Corrigindo mojibake ===" -ForegroundColor Cyan

function CorrigirMojibake($path) {
    $bytes = [System.IO.File]::ReadAllBytes($path)
    $r = New-Object System.Collections.Generic.List[byte]
    $i = 0
    $corrig = $false
    while ($i -lt $bytes.Length) {
        if ($i + 3 -lt $bytes.Length -and $bytes[$i] -eq 0xC3 -and $bytes[$i+1] -eq 0x83 -and $bytes[$i+2] -eq 0xC2) {
            $r.Add([byte]0xC3); $r.Add($bytes[$i+3]); $i += 4; $corrig = $true
        } elseif ($i + 3 -lt $bytes.Length -and $bytes[$i] -eq 0xC3 -and $bytes[$i+1] -eq 0x82 -and $bytes[$i+2] -eq 0xC2) {
            $r.Add([byte]0xC2); $r.Add($bytes[$i+3]); $i += 4; $corrig = $true
        } else { $r.Add($bytes[$i]); $i++ }
    }
    if ($corrig) {
        [System.IO.File]::WriteAllBytes($path, $r.ToArray())
        return $true
    }
    return $false
}

$totalMoj = 0
Get-ChildItem -Path "public" -Recurse -File -Include *.html,*.js,*.css,*.json | ForEach-Object {
    if (CorrigirMojibake $_.FullName) {
        Write-Host "  MOJIBAKE: $($_.Name)" -ForegroundColor Green
        $totalMoj++
    }
}
Get-ChildItem -Path "src" -Recurse -File -Include *.js | ForEach-Object {
    if (CorrigirMojibake $_.FullName) {
        Write-Host "  MOJIBAKE: $($_.Name)" -ForegroundColor Green
        $totalMoj++
    }
}
Write-Host "  Total: $totalMoj arquivo(s) corrigido(s)" -ForegroundColor Yellow

# === 3. ACENTOS FALTANDO ===
Write-Host ""
Write-Host "=== 3. Adicionando acentos faltando ===" -ForegroundColor Cyan

function Fix-Text($path, $from, $to) {
    $c = Read-File $path
    if (-not $c) { return }
    if ($c.Contains($from)) {
        Write-File $path ($c.Replace($from, $to))
        Write-Host "  OK  $path" -ForegroundColor Green
    }
}

# index.html
Fix-Text "public\index.html" '<h2 class="section-title">Cardapio</h2>' "<h2 class=`"section-title`">Card${aa}pio</h2>"
Fix-Text "public\index.html" '>Ver cardapio<' ">Ver card${aa}pio<"
Fix-Text "public\index.html" 'Nao tem conta' "N${at}o tem conta"

# 404.html
Fix-Text "public\404.html" 'Essa pagina fugiu' "Essa p${aa}gina fugiu"
Fix-Text "public\404.html" 'que voce tentou' "que voc${ec} tentou"
Fix-Text "public\404.html" 'nao existe ou foi' "n${at}o existe ou foi"
Fix-Text "public\404.html" 'Ver cardapio' "Ver card${aa}pio"
Fix-Text "public\404.html" 'Ver cardapio' "Ver card${aa}pio"

# footer.js
Fix-Text "public\js\footer.js" 'Area do administrador' "${AA}rea do administrador"
Fix-Text "public\js\footer.js" 'Horario' "Hor${aa}rio"
Fix-Text "public\js\footer.js" 'Sab e Dom' "S${aa}b e Dom"
Fix-Text "public\js\footer.js" 'Sao Paulo' "S${at}o Paulo"

# admin dashboard
Fix-Text "public\admin\index.html" 'Visao geral' "Vis${at}o geral"
Fix-Text "public\admin\index.html" 'Ultimos 7 dias' "${Uu}ltimos 7 dias"
Fix-Text "public\admin\index.html" 'Ultimos 30 dias' "${Uu}ltimos 30 dias"

# conta.html
Fix-Text "public\conta.html" '>Enderecos<' ">Endere${cc}os<"
Fix-Text "public\conta.html" '+ Novo endereco<' "+ Novo endere${cc}o<"
Fix-Text "public\conta.html" 'Nenhum endereco salvo' "Nenhum endere${cc}o salvo"

# admin/pedidos.html subtitulo
Fix-Text "public\admin\pedidos.html" 'subtitulo' 'subtitulo'  # no change

# admin/cozinha.html
Fix-Text "public\admin\cozinha.html" 'Carregando pedidos' 'Carregando pedidos'  # no change

# js/app.js
Fix-Text "public\js\app.js" 'Faca login primeiro' "Fa${cc}a login primeiro"
Fix-Text "public\js\app.js" 'Cadastro feito!' 'Cadastro feito!'  # no change
Fix-Text "public\js\app.js" 'Bem-vindo' 'Bem-vindo'  # no change
Fix-Text "public\js\app.js" 'Ola, ' "Ol${aa}, "
Fix-Text "public\js\app.js" 'adicionado!' 'adicionado!'  # no change

# js/admin-common.js
Fix-Text "public\js\admin-common.js" 'Faca login' "Fa${cc}a login"  # if exists

# js/carrinho.js
Fix-Text "public\js\carrinho.js" 'carrinho ta vazio' "carrinho t${aa} vazio"

# js/checkout.js
Fix-Text "public\js\checkout.js" 'Preencha todos' 'Preencha todos'  # no change
Fix-Text "public\js\checkout.js" 'Faca login primeiro' "Fa${cc}a login primeiro"
Fix-Text "public\js\checkout.js" 'Cupom aplicado' "Cupom aplicado"  # no change

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Fix completo aplicado!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Agora:" -ForegroundColor Yellow
Write-Host "  1) Ctrl+C no servidor e 'npm run dev' novamente" -ForegroundColor Yellow
Write-Host "  2) Abra http://localhost:3000/ e faca Ctrl+Shift+R" -ForegroundColor Yellow
Write-Host "  3) Clique em 'Entrar' - modal tem 'Sou administrador' no rodape" -ForegroundColor Yellow
Write-Host "  4) Veja: 'Cardapio' virou 'Cardapio' com acento, 'Area' virou 'Area' com acento" -ForegroundColor Yellow