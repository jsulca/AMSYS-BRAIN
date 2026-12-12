# Prueba del login OSIS (QA) y de las 14 tablas maestras de mantenimiento.
# Guarda cada respuesta en .\respuestas-osis\<nombre>.json
# Uso:  pwsh .\probar-apis-osis.ps1            (pide la clave por consola)
#       pwsh .\probar-apis-osis.ps1 -Flag 0

param(
    [string]$BaseUrl = "https://apiqas.akdsysnet.com/api/",
    [string]$Usuario = "amsysqas",
    [int]$Flag = 1,
    [string]$IdCia = "01",
    [string]$Salida = ".\respuestas-osis"
)

$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force -Path $Salida | Out-Null

$secure = Read-Host "Clave de $Usuario" -AsSecureString
$clave  = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
            [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))

function Invoke-Osis {
    param([string]$Metodo, [string]$Ruta, [hashtable]$Headers = @{}, [string]$Body = $null)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $p = @{ Uri = "$BaseUrl$Ruta"; Method = $Metodo; Headers = $Headers; ContentType = "application/json"; SkipHttpErrorCheck = $true }
        if ($Body) { $p.Body = $Body }
        $r = Invoke-WebRequest @p
        return [pscustomobject]@{ Status = [int]$r.StatusCode; Ms = $sw.ElapsedMilliseconds; Body = $r.Content }
    } catch {
        return [pscustomobject]@{ Status = -1; Ms = $sw.ElapsedMilliseconds; Body = $_.Exception.Message }
    }
}

function Guardar($nombre, $metodo, $ruta, $res) {
    $parsed = $null
    try { $parsed = $res.Body | ConvertFrom-Json } catch { $parsed = $res.Body }
    [ordered]@{
        request  = "$metodo $ruta"
        status   = $res.Status
        ms       = $res.Ms
        response = $parsed
    } | ConvertTo-Json -Depth 20 | Set-Content -Encoding utf8 (Join-Path $Salida "$nombre.json")
    "{0,-22} {1,4}  {2,6} ms" -f $nombre, $res.Status, $res.Ms
}

# 1. Login
$loginBody = @{ usuario = $Usuario; clave = $clave; flag = $Flag } | ConvertTo-Json
$login = Invoke-Osis POST "usuario/verifica" -Body $loginBody
$token = $null
try { $token = ($login.Body | ConvertFrom-Json).token } catch {}

# Se guarda la respuesta del login con el token recortado (no queda completo en disco)
$loginGuardado = $login.PSObject.Copy()
if ($token) { $loginGuardado.Body = $login.Body.Replace($token, $token.Substring(0, 20) + "...(recortado)") }
Guardar "00-login" "POST" "usuario/verifica (flag=$Flag)" $loginGuardado

if (-not $token) { Write-Warning "El login no devolvió token; revisa respuestas-osis\00-login.json"; exit 1 }

# Claims del token (sin firma)
$payload = $token.Split('.')[1].Replace('-', '+').Replace('_', '/')
$payload += '=' * ((4 - $payload.Length % 4) % 4)
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) |
    Set-Content -Encoding utf8 (Join-Path $Salida "00-login-claims.json")

# 2. Tablas maestras
$auth = @{ Authorization = $token }
$tablas = [ordered]@{
    "maquinasnivel" = "mantto/maquinasnivel/$IdCia"
    "centrocosto"   = "mantto/centrocosto/$IdCia"
    "maquinas"      = "mantto/maquinas/$IdCia"
    "talmacen"      = "mantto/talmacen/$IdCia"
    "tubicacion"    = "mantto/tubicacion/$IdCia"
    "tprioridad"    = "mantto/tprioridad"
    "tcaufalla"     = "mantto/tcaufalla"
    "tnatfalla"     = "mantto/tnatfalla"
    "tclasnivel"    = "mantto/tclasnivel"
    "tequipotrab"   = "mantto/tequipotrab"
    "tgrupoplan"    = "mantto/tgrupoplan"
    "tclaseot"      = "mantto/tclaseot"
    "tusersol"      = "mantto/tusersol"
    "tipomantto"    = "mantto/tipomantto"
}
foreach ($t in $tablas.GetEnumerator()) {
    Guardar $t.Key "GET" $t.Value (Invoke-Osis GET $t.Value -Headers $auth)
}

# 3. Prueba sin token (para documentar el error 401)
Guardar "99-sin-token" "GET" "mantto/tprioridad (sin Authorization)" (Invoke-Osis GET "mantto/tprioridad")

Write-Host "`nListo. Adjunta los archivos de $Salida en el chat."
