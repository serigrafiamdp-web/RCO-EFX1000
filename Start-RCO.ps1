$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $env:TEMP
[Environment]::CurrentDirectory=$env:TEMP
try {
    $router = Join-Path $PSScriptRoot 'RCO-SILENT-ROUTER-TEST002B\Router.ps1'
    if (!(Test-Path -LiteralPath (Join-Path $PSScriptRoot 'index.html'))) { throw 'Falta index.html. Extrae el ZIP completo a una carpeta nueva.' }
    if (!(Test-Path -LiteralPath $router)) { throw 'Falta Router.ps1. Extrae el ZIP completo, no solo el BAT.' }
    & $router -LocalStart
} catch {
    $msg = $_.Exception.Message
    $log = Join-Path $PSScriptRoot 'RCO_STARTUP_ERROR.txt'
    try { ('{0} : {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg) | Out-File -LiteralPath $log -Encoding utf8 -Append } catch {}
    if ($msg -match 'ya esta abierto|mutex|already') {
        $msg += "`r`n`r`nCierra el RCO Silent Router anterior desde el icono de la bandeja: EXIT / RESTORE. Luego inicia esta version. No finalices el proceso a la fuerza."
    }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [void][Windows.Forms.MessageBox]::Show($msg + "`r`n`r`nRegistro: " + $log, 'RCO-EFX1000 TEST004G - STARTUP ERROR', [Windows.Forms.MessageBoxButtons]::OK, [Windows.Forms.MessageBoxIcon]::Error)
    } catch { Write-Error $msg }
    exit 1
}
