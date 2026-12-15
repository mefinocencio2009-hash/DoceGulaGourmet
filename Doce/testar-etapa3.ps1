# testar-etapa3.ps1 - Testa automaticamente as rotas da Etapa 3
$BaseUrl = "http://localhost:3000/api"
$script:ok = 0
$script:falhou = 0
$script:token = $null

function Testar($nome, $bloco) {
    try {
        $resultado = & $bloco
        Write-Host "[OK]     $nome" -ForegroundColor Green
        $script:ok++
        return $resultado
    } catch {
        $msg = $_.Exception.Message
        if ($_.ErrorDetails.Message) {
            $msg = $_.ErrorDetails.Message
        }
        Write-Host "[FALHOU] $nome" -ForegroundColor Red
        Write-Host "         $msg" -ForegroundColor DarkGray
        $script:falhou++
        return $null
    }
}

function PostJson($url, $body, $token) {
    $headers = @{ "Content-Type" = "application/json" }
    if ($token) { $headers["Authorization"] = "Bearer $token" }
    return Invoke-RestMethod -Uri $url -Method Post -Headers $headers -Body ($body | ConvertTo-Json)
}

function GetJson($url, $token) {
    $headers = @{}
    if ($token) { $headers["Authorization"] = "Bearer $token" }
    return Invoke-RestMethod -Uri $url -Method Get -Headers $headers
}

function PatchJson($url, $body, $token) {
    $headers = @{ "Content-Type" = "application/json" }
    if ($token) { $headers["Authorization"] = "Bearer $token" }
    if ($body) {
        return Invoke-RestMethod -Uri $url -Method Patch -Headers $headers -Body ($body | ConvertTo-Json)
    }
    return Invoke-RestMethod -Uri $url -Method Patch -Headers $headers
}

Write-Host ""
Write-Host "=== TESTES DA ETAPA 3 ===" -ForegroundColor Cyan
Write-Host ""

# --- Teste 1: Login do admin ---
$login = Testar "1. Login do admin" {
    PostJson "$BaseUrl/auth/login" @{ email = "admin@docegula.com"; senha = "admin123" }
}
if ($login) {
    $script:token = $login.token
    if ($login.user.role -ne "admin") {
        Write-Host "         AVISO: usuario nao e admin!" -ForegroundColor Yellow
    }
}

if (-not $script:token) {
    Write-Host ""
    Write-Host "ABORTANDO: nao foi possivel obter token de admin." -ForegroundColor Red
    Write-Host "Rode 'npm run seed:admin' primeiro." -ForegroundColor Yellow
    exit 1
}

# --- Teste 2: Criar categorias ---
$cat1 = Testar "2. Criar categoria 'Lanches'" {
    PostJson "$BaseUrl/categorias" @{ nome = "Lanches"; ordem = 1 } $script:token
}
$cat2 = Testar "3. Criar categoria 'Doces'" {
    PostJson "$BaseUrl/categorias" @{ nome = "Doces"; ordem = 2 } $script:token
}
$cat3 = Testar "4. Criar categoria 'Bebidas'" {
    PostJson "$BaseUrl/categorias" @{ nome = "Bebidas"; ordem = 3 } $script:token
}

# --- Teste 5: Listar categorias publicas (sem token) ---
$cats = Testar "5. Listar categorias publicas (sem token)" {
    GetJson "$BaseUrl/categorias"
}
if ($cats) {
    Write-Host "         Encontradas: $($cats.categorias.Count)" -ForegroundColor DarkGray
}

# --- Teste 6: Criar produto sem imagem ---
$catId = if ($cat1) { $cat1.categoria.id } else { 1 }
$prod1 = Testar "6. Criar produto 'X-Burger' (JSON, sem imagem)" {
    PostJson "$BaseUrl/produtos" @{
        nome = "X-Burger Doce Gula"
        descricao = "Pao brioche, hamburguer 180g, cheddar e bacon"
        preco = 28.90
        categoria_id = $catId
        estoque = 20
    } $script:token
}

# --- Teste 7: Listar produtos publicos ---
$prods = Testar "7. Listar produtos publicos" {
    GetJson "$BaseUrl/produtos"
}
if ($prods) {
    Write-Host "         Encontrados: $($prods.produtos.Count)" -ForegroundColor DarkGray
}

# --- Teste 8: Filtrar produtos por categoria ---
Testar "8. Filtrar produtos por categoria_id" {
    $r = GetJson "$BaseUrl/produtos?categoria_id=$catId"
    if ($r.produtos.Count -eq 0) { throw "Nenhum produto retornado" }
    return $r
} | Out-Null

# --- Teste 9: Buscar produto por termo ---
Testar "9. Buscar produtos por termo 'burger'" {
    $r = GetJson "$BaseUrl/produtos?busca=burger"
    if ($r.produtos.Count -eq 0) { throw "Nenhum produto encontrado" }
    return $r
} | Out-Null

# --- Teste 10: Ajustar estoque ---
if ($prod1) {
    $produtoId = $prod1.produto.id    
        Testar "10. Ajustar estoque do produto #$produtoId para 50" {
        $r = PatchJson "$BaseUrl/produtos/$produtoId/estoque" @{ estoque = 50 } $script:token
        if ($r.estoque -ne 50) { throw "Estoque nao atualizou" }
        return $r
    } | Out-Null

    # --- Teste 11: Desativar produto ---
        Testar "11. Desativar produto #$produtoId" {
        $r = PatchJson "$BaseUrl/produtos/$produtoId/ativo" $null $script:token
        if ($r.ativo -ne 0) { throw "Produto nao foi desativado" }
        return $r
    } | Out-Null

    # --- Teste 12: Produto inativo nao aparece na lista publica ---
    Testar "12. Produto inativo sumiu da lista publica" {
        $r = GetJson "$BaseUrl/produtos"
               $ainda = $r.produtos | Where-Object { $_.id -eq $produtoId }
        if ($ainda) { throw "Produto inativo ainda aparece" }
        return $r
    } | Out-Null
}

# --- Teste 13: Rota admin SEM token deve dar 401 ---
Testar "13. Rota admin sem token retorna 401" {
    try {
        GetJson "$BaseUrl/produtos/admin/todos" $null | Out-Null
        throw "Nao deu 401 (deveria)"
    } catch {
        $status = $_.Exception.Response.StatusCode.value__
        if ($status -ne 401) { throw "Status esperado 401, recebeu $status" }
        return $true
    }
} | Out-Null

# --- Teste 14: Categoria inexistente deve dar 400 ---
Testar "14. Produto com categoria inexistente retorna 400" {
    try {
        PostJson "$BaseUrl/produtos" @{
            nome = "Produto teste"
            preco = 10
            categoria_id = 99999
        } $script:token | Out-Null
        throw "Nao deu 400 (deveria)"
    } catch {
        $status = $_.Exception.Response.StatusCode.value__
        if ($status -ne 400) { throw "Status esperado 400, recebeu $status" }
        return $true
    }
} | Out-Null

# --- Teste 15: Listar todos (admin) com token ---
Testar "15. Listar todos os produtos (admin, com token)" {
    $r = GetJson "$BaseUrl/produtos/admin/todos" $script:token
    return $r
} | Out-Null

# --- Resumo ---
Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
$total = $script:ok + $script:falhou
Write-Host "RESUMO: $($script:ok)/$total testes passaram" -ForegroundColor $(if ($script:falhou -eq 0) { "Green" } else { "Yellow" })
if ($script:falhou -gt 0) {
    Write-Host "        $($script:falhou) teste(s) falharam" -ForegroundColor Red
}
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""