# Prueba 1 del plan de pedidos (legacy/planes/PLAN-AKDRILLING-OSIS-ENVIO-OT.md, D9):
# ¿OSIS guarda AprobadoPor al CREAR la OT? ¿Con eso se genera el pedido de material? ¿Qué devuelve el pedido exitoso?
#
# Crea en QA UNA OT nueva, le carga 2 repuestos y genera su pedido (todo en QA, con el usuario técnico).
# Guarda cada respuesta en .\respuestas-osis-aprobador\NN-nombre.json (status, tiempo, request y response).
#
# Uso:
#   powershell -ExecutionPolicy Bypass -File .\probar-aprobador-pedido.ps1                         # aprobador 00001121
#   powershell -ExecutionPolicy Bypass -File .\probar-aprobador-pedido.ps1 -AprobadoPor 00002915   # otro aprobador
#   powershell -ExecutionPolicy Bypass -File .\probar-aprobador-pedido.ps1 -SinPedido              # se detiene antes del pedido
#
# Pasos:
#   01 tusersol: verifica que el aprobador y el solicitante existan (no crea nada si no existen)
#   02 crear OT CON AprobadoPor  -> ¿vuelve AprobadoPor con código y nombre?
#   03 mostrar-uuid              -> ¿quedó guardado?
#   04 (sólo si 02/03 no lo guardaron) modificar la OT con AprobadoPor -> ¿así se registra?
#   05 crear-masivo (2 repuestos)
#   06 generar-desde-ot          -> la respuesta exitosa que aún no conocemos
#   07 listar repuestos          -> ¿cambia CantidadPedida?
#   08 mostrar-uuid              -> ¿cambia Situacion?
#
# Funciona con Windows PowerShell 5.1 y con PowerShell 7. La clave se pide por consola y no se guarda.

param(
    [string]$BaseUrl = "https://apiqas.akdsysnet.com/api/",
    [string]$Usuario = "amsysqas",
    [string]$IdCia = "01",
    [string]$AprobadoPor = "00001121",
    [string]$SolicitadoPor = "00002915",
    [string]$NivelMaquina = "10AKD05",
    [string]$CentroCosto = "10MM6D0200",
    [string]$Almacen = "0001",
    [string]$Salida = ".\respuestas-osis-aprobador",
    [switch]$SinPedido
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
$ahora = Get-Date
$hoy = $ahora.ToString("yyyy-MM-dd")
$anio = $ahora.ToString("yyyy")
$mes = $ahora.ToString("MM")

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
    "{0,-36} {1,4}  {2,6} ms" -f $id, $res.Status, $res.Ms | Write-Host
    return [pscustomobject]@{ Status = $res.Status; Data = $parsed }
}

function Run([string]$id, [string]$metodo, [string]$ruta, $body = $null) {
    $res = Invoke-Osis $metodo $ruta $body $script:auth
    return Guardar $id $metodo $ruta $res
}

function Mensaje($r) {
    if ($r.Data -is [pscustomobject] -and $r.Data.PSObject.Properties['message']) { return $r.Data.message }
    return ""
}

function CodigoAprobador($ot) {
    if ($ot -is [pscustomobject] -and $ot.PSObject.Properties['AprobadoPor'] -and $ot.AprobadoPor) { return $ot.AprobadoPor.Codigo }
    return $null
}

$hallazgos = New-Object System.Collections.Generic.List[string]

# ---------- Login (flag 0) ----------
$login = Invoke-Osis POST "usuario/verifica" (@{ usuario = $Usuario; clave = $clave; flag = 0 })
$token = $null
try { $token = ($login.Body | ConvertFrom-Json).token } catch {}
if (-not $token) { Write-Warning "Login sin token (HTTP $($login.Status)): $($login.Body)"; Salir 1 }
$script:auth = @{ Authorization = $token }
Write-Host "Login OK`n"

# ---------- 01. Aprobador y solicitante en tusersol (no se guarda la lista completa) ----------
$rUsers = Invoke-Osis GET "mantto/tusersol" $null $script:auth
$usuarios = @()
# ForEach-Object desenvuelve el arreglo: en PS 5.1 ConvertFrom-Json lo entrega como un solo objeto y el filtro de abajo
# devolvería la lista entera (el chequeo pasaba siempre)
try { $usuarios = @($rUsers.Body | ConvertFrom-Json | ForEach-Object { $_ }) } catch {}
$aprob = @($usuarios | Where-Object { $_.idUsersol -eq $AprobadoPor })
$solic = @($usuarios | Where-Object { $_.idUsersol -eq $SolicitadoPor })
[ordered]@{
    prueba = "01-tusersol"; status = $rUsers.Status; ms = $rUsers.Ms; total = $usuarios.Count
    aprobador = $aprob; solicitante = $solic
} | ConvertTo-Json -Depth 5 | Set-Content -Encoding utf8 (Join-Path $Salida "01-tusersol.json")
"{0,-36} {1,4}  {2,6} ms" -f "01-tusersol", $rUsers.Status, $rUsers.Ms | Write-Host
if ($aprob.Count -eq 0) { Write-Warning "El aprobador $AprobadoPor no está en tusersol. Usa -AprobadoPor <código>. No se creó nada."; Salir 1 }
if ($solic.Count -eq 0) { Write-Warning "El solicitante $SolicitadoPor no está en tusersol. Usa -SolicitadoPor <código>. No se creó nada."; Salir 1 }
Write-Host ("   Aprobador  {0} = {1}" -f $AprobadoPor, (($aprob | ForEach-Object { $_.descriUsersol }) -join " | "))
Write-Host ("   Solicitante {0} = {1}" -f $SolicitadoPor, (($solic | ForEach-Object { $_.descriUsersol }) -join " | "))

# ---------- 02. Crear OT con AprobadoPor ----------
$cabecera = [ordered]@{
    IdCia = $IdCia; Anio = $anio; Mes = $mes; FechaEmision = $hoy
    NivelMaquina = @{ Codigo = $NivelMaquina }; CentroCosto = @{ Codigo = $CentroCosto }
    Descripcion = "PRUEBA AMSYS - aprobador y pedido"
    Prioridad = @{ Codigo = "003" }
    SolicitadoPor = @{ Codigo = $SolicitadoPor }
    AprobadoPor = @{ Codigo = $AprobadoPor }
    FechaInicioEstimada = $hoy; FechaInicioReal = $hoy
    CausaFalla = @{ Codigo = "001" }; Almacen = @{ Codigo = $Almacen }
    TipoMantenimiento = @{ Codigo = "001" }
    Observacion = "Prueba de AMSYS: AprobadoPor al crear"
}
$crear = Run "02-ot-crear-con-aprobador" POST "mantto/orden-mantenimiento/crear" $cabecera
if ($crear.Status -ge 300 -or -not $crear.Data.NumeroOrden) {
    Write-Warning "No se creó la OT: $(Mensaje $crear)"
    $hallazgos.Add("Crear OT con AprobadoPor falló: HTTP $($crear.Status) $(Mensaje $crear)")
    Salir 1
}
$ot = $crear.Data
$numero = $ot.NumeroOrden; $uuid = $ot.Uuid; $anioOt = $ot.Anio; $mesOt = $ot.Mes
Write-Host "   OT creada: $numero (uuid $uuid)"
$hallazgos.Add("OT creada en QA: $numero, uuid $uuid")

$enCrear = CodigoAprobador $ot
$hallazgos.Add("AprobadoPor en la respuesta de crear: '$enCrear'")

# ---------- 03. ¿Quedó guardado? ----------
$mostrar = Run "03-ot-mostrar-uuid" GET "mantto/orden-mantenimiento/mostrar-uuid/$uuid"
$guardado = CodigoAprobador $mostrar.Data
$hallazgos.Add("AprobadoPor al volver a leer la OT: '$guardado'")

# ---------- 04. Si no lo guardó, probar con modificar ----------
if ($guardado -ne $AprobadoPor) {
    $mod = [ordered]@{}
    foreach ($k in $cabecera.Keys) { $mod[$k] = $cabecera[$k] }
    $mod.Anio = $anioOt; $mod.Mes = $mesOt; $mod.NumeroOrden = $numero
    $mod.Observacion = "Prueba de AMSYS: AprobadoPor al modificar"
    $rMod = Run "04-ot-modificar-con-aprobador" PUT "mantto/orden-mantenimiento/modificar" $mod
    $tras = Run "04b-ot-mostrar-tras-modificar" GET "mantto/orden-mantenimiento/mostrar-uuid/$uuid"
    $guardado = CodigoAprobador $tras.Data
    $hallazgos.Add("Crear NO guardó AprobadoPor. Modificar: HTTP $($rMod.Status) $(Mensaje $rMod); AprobadoPor después: '$guardado'")
}

# ---------- 05. Repuestos ----------
$masivo = [ordered]@{
    IdCia = $IdCia; Anio = $anioOt; Mes = $mesOt; NumeroOrden = $numero
    Items = @(
        [ordered]@{ Material = @{ Codigo = "21001519" }; CantidadSolicitada = 2; Descripcion = "LLAVE TORX JGOx8PZS T9-T40 STANLEY"
                    NumeroParte = ""; DescripcionAdicional = "Prueba pedido AMSYS"; CostoEstimado = @{ Unitario = 9.78 } },
        [ordered]@{ Material = @{ Codigo = "21001685" }; CantidadSolicitada = 1; Descripcion = "LLAVE FRANCESA DE 12 pulg. STANLEY"
                    NumeroParte = ""; DescripcionAdicional = "Prueba pedido AMSYS"; CostoEstimado = @{ Unitario = 0 } }
    )
}
$rRep = Run "05-repuestos-crear-masivo" POST "mantto/orden-mantenimiento-repuestos/crear-masivo" $masivo
$hallazgos.Add("Repuestos: HTTP $($rRep.Status) $(Mensaje $rRep)")

# ---------- 06. Pedido ----------
if (-not $SinPedido) {
    $pedido = [ordered]@{
        IdCia = $IdCia
        OrdenMantenimiento = [ordered]@{ Anio = $anioOt; Mes = $mesOt; Numero = $numero }
        FechaPedido = $hoy; Observacion = "Prueba de AMSYS: pedido con aprobador"
    }
    $rPed = Run "06-pedido-generar" POST "compras/pedido-material/generar-desde-ot" $pedido
    $hallazgos.Add("Pedido: HTTP $($rPed.Status) $(Mensaje $rPed)")

    Run "07-repuestos-listar-tras-pedido" GET "mantto/orden-mantenimiento-repuestos/listar/$IdCia/$anioOt/$mesOt/$numero" | Out-Null
    $final = Run "08-ot-mostrar-tras-pedido" GET "mantto/orden-mantenimiento/mostrar-uuid/$uuid"
    if ($final.Data -is [pscustomobject] -and $final.Data.PSObject.Properties['Situacion']) {
        $hallazgos.Add("Situacion de la OT: al crear '$($ot.Situacion)', tras el pedido '$($final.Data.Situacion)'")
    }
} else {
    $hallazgos.Add("Pedido omitido (-SinPedido)")
}

# ---------- Resumen ----------
Write-Host "`n===== Resumen =====" -ForegroundColor Cyan
$hallazgos | ForEach-Object { Write-Host " - $_" }
$hallazgos | Set-Content -Encoding utf8 (Join-Path $Salida "00-resumen.txt")
Write-Host "`nListo. Adjunta los archivos de $((Resolve-Path $Salida).Path) en el chat."
Salir 0
