# Pruebas de los servicios nuevos de OSIS (QA) - colección del 12/12/2026
# Guarda cada respuesta en .\respuestas-osis-v2\NN-nombre.json (status, tiempo, request y response)
#
# Uso:
#   powershell -ExecutionPolicy Bypass -File .\probar-apis-osis-v2.ps1                  # todas (1 a 19)
#   powershell -ExecutionPolicy Bypass -File .\probar-apis-osis-v2.ps1 -SoloConsultas   # solo 1 a 8, no modifica nada
#   powershell -ExecutionPolicy Bypass -File .\probar-apis-osis-v2.ps1 -SinPedido       # omite 16, 17 y 19
#   powershell -ExecutionPolicy Bypass -File .\probar-apis-osis-v2.ps1 -SinErrores      # omite 18 y 19
#
# Funciona con Windows PowerShell 5.1 y con PowerShell 7. La clave se pide por consola y no se guarda.

param(
    [string]$BaseUrl = "https://apiqas.akdsysnet.com/api/",
    [string]$Usuario = "amsysqas",
    [string]$IdCia = "01",
    [string]$Anio = "2026",
    [string]$Mes = "12",
    [string]$NumeroOrden = "2026120004",
    [string]$Salida = ".\respuestas-osis-v2",
    [switch]$SoloConsultas,
    [switch]$SinPedido,
    [switch]$SinErrores
)

$ErrorActionPreference = "Stop"

function Salir([int]$codigo) {
    Read-Host "`nPresiona Enter para cerrar" | Out-Null
    exit $codigo
}

# Windows PowerShell 5.1 no usa TLS 1.2 por defecto
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

trap {
    Write-Host "`nERROR: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "En: $($_.InvocationInfo.PositionMessage)" -ForegroundColor Red
    Salir 1
}

New-Item -ItemType Directory -Force -Path $Salida | Out-Null
$hoy = (Get-Date).ToString("yyyy-MM-dd")

$secure = Read-Host "Clave de $Usuario" -AsSecureString
$clave = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
           [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))

function Invoke-Osis {
    param([string]$Metodo, [string]$Ruta, $Body = $null, [hashtable]$Headers = @{})
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $p = @{
        Uri = "$BaseUrl$Ruta"; Method = $Metodo; Headers = $Headers
        ContentType = "application/json; charset=utf-8"; UseBasicParsing = $true; TimeoutSec = 60
    }
    if ($PSVersionTable.PSVersion.Major -ge 7) { $p.SkipHttpErrorCheck = $true }
    $bodyJson = $null
    if ($null -ne $Body) {
        $bodyJson = if ($Body -is [string]) { $Body } else { $Body | ConvertTo-Json -Depth 20 }
        $p.Body = [Text.Encoding]::UTF8.GetBytes($bodyJson)
    }
    try {
        $r = Invoke-WebRequest @p
        $txt = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
        return [pscustomobject]@{ Status = [int]$r.StatusCode; Ms = $sw.ElapsedMilliseconds; Body = $txt; Request = $bodyJson }
    } catch [System.Net.WebException] {
        # Windows PowerShell 5.1: los 4xx/5xx llegan como excepción; se lee el cuerpo igual
        $resp = $_.Exception.Response
        if ($resp) {
            $sr = New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)
            $txt = $sr.ReadToEnd(); $sr.Close()
            return [pscustomobject]@{ Status = [int]$resp.StatusCode; Ms = $sw.ElapsedMilliseconds; Body = $txt; Request = $bodyJson }
        }
        return [pscustomobject]@{ Status = -1; Ms = $sw.ElapsedMilliseconds; Body = $_.Exception.Message; Request = $bodyJson }
    } catch {
        return [pscustomobject]@{ Status = -1; Ms = $sw.ElapsedMilliseconds; Body = $_.Exception.Message; Request = $bodyJson }
    }
}

function Guardar([string]$id, [string]$metodo, [string]$ruta, $res) {
    $parsed = $null
    try { $parsed = $res.Body | ConvertFrom-Json } catch { $parsed = $res.Body }
    $reqParsed = $null
    if ($res.Request) { try { $reqParsed = $res.Request | ConvertFrom-Json } catch { $reqParsed = $res.Request } }
    [ordered]@{
        prueba   = $id
        request  = "$metodo $ruta"
        body     = $reqParsed
        status   = $res.Status
        ms       = $res.Ms
        response = $parsed
    } | ConvertTo-Json -Depth 50 | Set-Content -Encoding utf8 (Join-Path $Salida "$id.json")
    "{0,-40} {1,4}  {2,6} ms" -f $id, $res.Status, $res.Ms | Write-Host
    return $parsed
}

function Run([string]$id, [string]$metodo, [string]$ruta, $body = $null) {
    $res = Invoke-Osis $metodo $ruta $body $script:auth
    return Guardar $id $metodo $ruta $res
}

# Busca recursivamente el primer valor de una propiedad (p. ej. "Item") en la respuesta
function Find-First($obj, [string]$prop) {
    if ($null -eq $obj) { return $null }
    if ($obj -is [System.Collections.IEnumerable] -and $obj -isnot [string]) {
        foreach ($x in $obj) { $v = Find-First $x $prop; if ($null -ne $v) { return $v } }
        return $null
    }
    if ($obj -is [pscustomobject]) {
        foreach ($p in $obj.PSObject.Properties) {
            if ($p.Name -eq $prop -and $null -ne $p.Value -and $p.Value -isnot [pscustomobject]) { return $p.Value }
        }
        foreach ($p in $obj.PSObject.Properties) { $v = Find-First $p.Value $prop; if ($null -ne $v) { return $v } }
    }
    return $null
}

# ---------- Login (flag 0) ----------
$login = Invoke-Osis POST "usuario/verifica" (@{ usuario = $Usuario; clave = $clave; flag = 0 })
$token = $null
try { $token = ($login.Body | ConvertFrom-Json).token } catch {}
if (-not $token) { Write-Warning "Login sin token (HTTP $($login.Status)): $($login.Body)"; Salir 1 }
$script:auth = @{ Authorization = $token }
Write-Host "Login OK`n"

$ot = "$IdCia/$Anio/$Mes/$NumeroOrden"

# ---------- 1. Consultas ----------
Run "01-materiales"                GET "compras/material/listar-paginado/$IdCia/1/10" | Out-Null
Run "02-materiales-solo-servicios" GET "compras/material/listar-paginado/$IdCia/1/10?SoloServicios=true" | Out-Null
Run "03-materiales-buscar-llave"   GET "compras/material/listar-paginado/$IdCia/1/10?Buscar=llave" | Out-Null
Run "04-stock"                     GET "almacenes/stock/consulta-paginado/$IdCia/01/2026/04/1/10" | Out-Null
Run "05-stock-filtros"             GET "almacenes/stock/consulta-paginado/$IdCia/01/2026/04/1/10?SoloConStock=true&Almacenes=3047" | Out-Null
Run "06-repuestos-listar-ejemplo"  GET "mantto/orden-mantenimiento-repuestos/listar/$IdCia/2017/10/2017100067" | Out-Null
Run "07-repuesto-mostrar-ejemplo"  GET "mantto/orden-mantenimiento-repuestos/mostrar/$IdCia/2017/10/2017100067/00006" | Out-Null
Run "08-repuesto-mostrar-no-existe" GET "mantto/orden-mantenimiento-repuestos/mostrar/$IdCia/2017/10/2017100067/99999" | Out-Null

if ($SoloConsultas) { Write-Host "`nListo (solo consultas). Adjunta los archivos de $((Resolve-Path $Salida).Path)."; Salir 0 }

# ---------- 2. Escritura sobre la OT de prueba ----------
$modificarOt = [ordered]@{
    IdCia = $IdCia; Anio = $Anio; Mes = $Mes; FechaEmision = "2026-12-04"; NumeroOrden = $NumeroOrden
    NivelMaquina = @{ Codigo = "10AKD05" }; CentroCosto = @{ Codigo = "100100" }
    Descripcion = "Cambio de filtro de aire"; Prioridad = @{ Codigo = "001" }
    SolicitadoPor = @{ Codigo = "00002915" }
    FechaInicioEstimada = "2026-12-05"; FechaInicioReal = "2026-12-05"
    CausaFalla = @{ Codigo = "001" }; Almacen = @{ Codigo = "0001" }
    Observacion = "Prueba modificar desde AMSYS"
    TipoMantenimiento = @{ Codigo = "001" }; ClaseOrden = @{ Codigo = "001" }
    NaturalezaFalla = @{ Codigo = "001" }; EquipoTrabajo = @{ Codigo = "001" }
    GrupoPlaneamiento = @{ Codigo = "001" }; ClasificacionNivel = @{ Codigo = "001" }
    Ubicacion = @{ Codigo = "033" }
    CostoEstimado = @{ ManoObra = 1; OtraManoObra = 1; Materiales = 1; Terceros = 1; Otros = 1; Varios = 1; Total = 1 }
}
Run "09-ot-modificar" PUT "mantto/orden-mantenimiento/modificar" $modificarOt | Out-Null

$masivo = [ordered]@{
    IdCia = $IdCia; Anio = $Anio; Mes = $Mes; NumeroOrden = $NumeroOrden
    Items = @(
        [ordered]@{ Material = @{ Codigo = "21001666" }; CantidadSolicitada = 1; Descripcion = "SET DE BROCAS 19 PZAS  PARA TALADRO 1/2"
                    NumeroParte = ""; DescripcionAdicional = "Prueba masiva AMSYS"; CostoEstimado = @{ Unitario = 0 } },
        [ordered]@{ Material = @{ Codigo = "21001685" }; CantidadSolicitada = 1; Descripcion = "LLAVE FRANCESA DE 12 pulg. STANLEY"
                    NumeroParte = ""; DescripcionAdicional = "Prueba masiva AMSYS"; CostoEstimado = @{ Unitario = 0 } }
    )
}
Run "10-repuestos-crear-masivo" POST "mantto/orden-mantenimiento-repuestos/crear-masivo" $masivo | Out-Null

$crearItem = [ordered]@{
    IdCia = $IdCia; Anio = $Anio; Mes = $Mes; NumeroOrden = $NumeroOrden
    Material = @{ Codigo = "21001519" }; CantidadSolicitada = 2
    Descripcion = "LLAVE TORX JGOx8PZS T9-T40 STANLEY"; NumeroParte = ""
    DescripcionAdicional = "Prueba crear AMSYS"; CostoEstimado = @{ Unitario = 9.78 }
}
$creado = Run "11-repuesto-crear" POST "mantto/orden-mantenimiento-repuestos/crear" $crearItem

$lista = Run "12-repuestos-listar-ot-prueba" GET "mantto/orden-mantenimiento-repuestos/listar/$ot"

# Ítem a modificar: el que devolvió "crear"; si no, el primero de la lista
$item = Find-First $creado "Item"
if (-not $item) { $item = Find-First $lista "Item" }

if ($item) {
    Write-Host "Ítem a modificar: $item"
    $modItem = [ordered]@{
        IdCia = $IdCia; Anio = $Anio; Mes = $Mes; NumeroOrden = $NumeroOrden; Item = "$item"
        Material = [ordered]@{ Codigo = "21001519"; Descripcion = "LLAVE TORX JGOx8PZS T9-T40 STANLEY"; UnidadMedida = "SET" }
        Descripcion = "LLAVE TORX JGOx8PZS T9-T40 STANLEY"; NumeroParte = ""
        DescripcionAdicional = "Prueba modificar AMSYS"; CantidadSolicitada = 3
        CostoEstimado = [ordered]@{ Unitario = 9.78; Total = 19.56 }; Activo = $true
    }
    Run "13-repuesto-modificar-total" PUT "mantto/orden-mantenimiento-repuestos/modificar" $modItem | Out-Null
    $modItem.Activo = $false
    Run "14-repuesto-modificar-inactivo" PUT "mantto/orden-mantenimiento-repuestos/modificar" $modItem | Out-Null
    Run "15-repuestos-listar-despues" GET "mantto/orden-mantenimiento-repuestos/listar/$ot" | Out-Null
} else {
    Write-Warning "No se encontró un 'Item' en las respuestas 11/12; se omiten 13, 14 y 15."
}

if (-not $SinPedido) {
    $pedido = [ordered]@{
        IdCia = $IdCia
        OrdenMantenimiento = [ordered]@{ Anio = $Anio; Mes = $Mes; Numero = $NumeroOrden }
        FechaPedido = $hoy; Observacion = "Prueba pedido desde AMSYS"
    }
    Run "16-pedido-generar" POST "compras/pedido-material/generar-desde-ot" $pedido | Out-Null
    Run "17-pedido-generar-repetido" POST "compras/pedido-material/generar-desde-ot" $pedido | Out-Null
}

# ---------- 3. Errores ----------
if (-not $SinErrores) {
    $masivoError = [ordered]@{
        IdCia = $IdCia; Anio = $Anio; Mes = $Mes; NumeroOrden = $NumeroOrden
        Items = @(
            [ordered]@{ Material = @{ Codigo = "21001685" }; CantidadSolicitada = 1; Descripcion = "LLAVE FRANCESA DE 12 pulg. STANLEY"
                        NumeroParte = ""; DescripcionAdicional = "Prueba error masivo (valido)"; CostoEstimado = @{ Unitario = 0 } },
            [ordered]@{ Material = @{ Codigo = "XXXXX" }; CantidadSolicitada = 1; Descripcion = "MATERIAL INEXISTENTE"
                        NumeroParte = ""; DescripcionAdicional = "Prueba error masivo (invalido)"; CostoEstimado = @{ Unitario = 0 } }
        )
    }
    Run "18-repuestos-masivo-con-error" POST "mantto/orden-mantenimiento-repuestos/crear-masivo" $masivoError | Out-Null
    # Para ver si el ítem válido de la prueba 18 quedó grabado
    Run "18b-repuestos-listar-tras-error" GET "mantto/orden-mantenimiento-repuestos/listar/$ot" | Out-Null

    if (-not $SinPedido) {
        $pedidoError = [ordered]@{
            IdCia = $IdCia
            OrdenMantenimiento = [ordered]@{ Anio = $Anio; Mes = $Mes; Numero = "2026129999" }
            FechaPedido = $hoy; Observacion = "Prueba pedido OT inexistente"
        }
        Run "19-pedido-ot-inexistente" POST "compras/pedido-material/generar-desde-ot" $pedidoError | Out-Null
    }
}

Write-Host "`nListo. Adjunta los archivos de $((Resolve-Path $Salida).Path) en el chat."
Salir 0
