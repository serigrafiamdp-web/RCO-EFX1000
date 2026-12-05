param([switch]$LocalStart)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing,System.Web.Extensions
Add-Type -Path (Join-Path $PSScriptRoot 'RouterNative.cs')
Add-Type -Path (Join-Path $PSScriptRoot 'RouterBridge.cs')
$build = [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber
if ($build -lt 19044) { throw 'TEST001 requiere Windows 10 21H2 o Windows 11.' }
$dir = Join-Path $env:LOCALAPPDATA 'RCO-SilentRouter'
[void](New-Item -ItemType Directory -Force -Path $dir)
$journal = Join-Path $dir 'winamp-restore.json'
$mutex = New-Object System.Threading.Mutex($false,'Local\RCO-SilentRouter-TEST001')
$script:hasMutex=$false
function Lock-Router {
    if($script:hasMutex){return}
    try{$script:hasMutex=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$script:hasMutex=$true}
    if(!$script:hasMutex){throw 'Otro Silent Router tiene el control de audio. Cierra el anterior con EXIT / RESTORE y vuelve a intentar CONNECT APP AUDIO.'}
}
if(!$LocalStart){Lock-Router}
$script:appSession=''; $script:appExpires=[DateTime]::UtcNow.AddSeconds(120); $script:autoClosing=$false

$script:apps = @(); $script:devices = @()
function Get-Winamp {
    @(Get-Process -Name winamp,renoise -ErrorAction SilentlyContinue | ForEach-Object {
        try { [pscustomobject]@{ Id=$_.Id; Path=$_.Path; Started=$_.StartTime.ToUniversalTime().Ticks.ToString(); Label=($_.ProcessName+'  |  PID '+$_.Id+'  |  '+$_.MainWindowTitle) } } catch {}
    } | Where-Object { $_.Path })
}
function Get-Outputs {
    $root = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\Render'
    @(Get-ChildItem $root | ForEach-Object {
        $key=$_; $state=(Get-ItemProperty -LiteralPath $key.PSPath).DeviceState
        if ($state -eq 1) {
            $p=Get-ItemProperty -LiteralPath ($key.PSPath+'\Properties')
            $name=$p.'{a45c254e-df1c-4efd-8020-67d146a850e0},14'
            if (!$name) { $name=$p.'{a45c254e-df1c-4efd-8020-67d146a850e0},2' }
            if (!$name) { $name=$key.PSChildName }
            $id='{0.0.0.00000000}.'+$key.PSChildName
            [pscustomobject]@{Name=[string]$name; Id=$id; Packed=[RcoAudioPolicy]::Pack($id)}
        }
    } | Sort-Object Name)
}
function Log([string]$s) { $log.AppendText((Get-Date -Format HH:mm:ss)+'  '+$s+[Environment]::NewLine); $log.SelectionStart=$log.TextLength; $log.ScrollToCaret() }
function Refresh-UI {
    $prevApp=$null; $prevDevice=$null
    if($app.SelectedIndex -ge 0){$prevApp=$script:apps[$app.SelectedIndex].Id}
    if($device.SelectedIndex -ge 0){$prevDevice=$script:devices[$device.SelectedIndex].Id}
    $script:apps=@(Get-Winamp); $script:devices=@(Get-Outputs)
    $app.Items.Clear(); foreach($a in $script:apps){[void]$app.Items.Add($a.Label)}; if($app.Items.Count){$app.SelectedIndex=0}
    $device.Items.Clear(); foreach($d in $script:devices){[void]$device.Items.Add($d.Name+'  |  '+$d.Id)}
    # Never auto-apply. Only preselect an exact CABLE Input candidate when unique.
    $hits=@(for($i=0;$i -lt $script:devices.Count;$i++){if($script:devices[$i].Name -match '^CABLE Input(\s|$)'){ $i }})
    if($hits.Count -eq 1){$device.SelectedIndex=$hits[0]}
    for($i=0;$i -lt $script:apps.Count;$i++){if($script:apps[$i].Id -eq $prevApp){$app.SelectedIndex=$i;break}}
    for($i=0;$i -lt $script:devices.Count;$i++){if($script:devices[$i].Id -eq $prevDevice){$device.SelectedIndex=$i;break}}
    $pending=Test-Path -LiteralPath $journal
    $route.Enabled=!$pending; $restore.Enabled=$pending; $archive.Enabled=$pending
    Log ('Aplicaciones: '+$script:apps.Count+' / salidas activas: '+$script:devices.Count+' / Windows build '+$build)
    if($pending){Log 'Hay una restauracion pendiente. Restaurar antes de un nuevo ruteo.'}
}
function Resolve-App($saved) {
    $matches=@(Get-Winamp | Where-Object {$_.Path -eq $saved.Path})
    $same=@($matches | Where-Object {$_.Id -eq $saved.Id -and $_.Started -eq $saved.Started})
    if($same.Count -eq 1){return $same[0]}
    if($matches.Count -eq 1){return $matches[0]}
    throw 'Abri una sola instancia de la misma aplicacion para restaurar su salida.'
}
function Save-Journal($data) {
    $tmp=$journal+'.tmp'
    $serializer=New-Object System.Web.Script.Serialization.JavaScriptSerializer
    $record=New-Object 'System.Collections.Generic.Dictionary[string,object]'
    foreach($key in @('Id','Path','Started','Roles','Target')){$record.Add($key,$data[$key])}
    [System.IO.File]::WriteAllText($tmp,$serializer.Serialize($record),[System.Text.Encoding]::UTF8)
    Move-Item -LiteralPath $tmp -Destination $journal -Force
}
# TEST002A: read the original JSON without PowerShell pipeline enumeration.
# Windows PowerShell 5.1 may serialize a New-Object array as {value:[...],Count:3}.
function Read-Journal {
    $serializer=New-Object System.Web.Script.Serialization.JavaScriptSerializer
    $raw=[System.IO.File]::ReadAllText($journal)
    $data=$serializer.DeserializeObject($raw)
    if($data -isnot [System.Collections.IDictionary]){throw 'Backup invalido: raiz JSON. No se aplicaron cambios.'}
    foreach($key in @('Id','Path','Started','Roles','Target')){
        if(!$data.ContainsKey($key)){throw ('Backup invalido: falta '+$key+'. No se aplicaron cambios.')}
    }
    $values=$data['Roles']; $legacy=$false
    if($values -is [System.Collections.IDictionary]){
        if(!$values.ContainsKey('value') -or !$values.ContainsKey('Count') -or $values['Count'] -ne 3){throw 'Backup invalido: envoltorio Roles. No se aplicaron cambios.'}
        $values=$values['value']; $legacy=$true
    }
    if($values -isnot [System.Array] -or $values.Length -ne 3){throw 'Backup invalido: se requieren tres roles. No se aplicaron cambios.'}
    $roles=[string[]]@('','','')
    for($i=0;$i -lt 3;$i++){
        if($null -ne $values[$i] -and $values[$i] -isnot [string]){throw ('Backup invalido: tipo de rol '+$i+'. No se aplicaron cambios.')}
        $roles[$i]=[string]$values[$i]
    }
    if($data['Target'] -isnot [string] -or [string]::IsNullOrWhiteSpace($data['Target']) -or [string]::IsNullOrWhiteSpace([string]$data['Path'])){throw 'Backup invalido: identidad o destino. No se aplicaron cambios.'}
    $saved=[pscustomobject]@{Id=$data['Id'];Path=[string]$data['Path'];Started=[string]$data['Started'];Roles=$roles;Target=[string]$data['Target']}
    if($legacy){Log 'BACKUP LEGACY: formato value/Count recuperado.'}
    else{Log 'BACKUP: formato directo leido.'}
    Log 'BACKUP OK: tres roles, incluido DEFAULT si corresponde.'
    return $saved
}
function Same-Endpoint($a,$b) { return ([string]$a).Trim().Equals(([string]$b).Trim(),[StringComparison]::OrdinalIgnoreCase) }
function Show-Endpoint($value) {
    if([string]::IsNullOrWhiteSpace([string]$value)){return 'DEFAULT'}
    return [string]$value
}
function Archive-Journal {
    Lock-Router
    if(!(Test-Path -LiteralPath $journal)){Log 'No hay backup pendiente.';return}
    $answer=[Windows.Forms.MessageBox]::Show('Primero configura la aplicacion en Speaker o Default desde el mezclador de Windows y verifica que se escucha. Archivar el backup anterior NO cambia ninguna salida. Confirmas que ya se escucha normalmente?','RCO - archivar respaldo',[Windows.Forms.MessageBoxButtons]::YesNo,[Windows.Forms.MessageBoxIcon]::Warning)
    if($answer -ne [Windows.Forms.DialogResult]::Yes){return}
    $destination=Join-Path $dir ('winamp-restore-archived-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[Guid]::NewGuid().ToString('N')+'.json')
    Move-Item -LiteralPath $journal -Destination $destination -ErrorAction Stop
    $route.Enabled=$true; $restore.Enabled=$false; $archive.Enabled=$false
    Log ('BACKUP ARCHIVED: '+$destination)
    Log 'No se cambio ninguna salida. Listo para una prueba nueva.'
}
function Restore-Route {
    Lock-Router
    if(!(Test-Path -LiteralPath $journal)){Log 'No hay cambios pendientes.';return}
    $saved=Read-Journal
    $a=Resolve-App $saved
    $fail=@()
    for($r=0;$r -lt 3;$r++){
        try {
            $want=$saved.Roles[$r]; $current=[RcoAudioPolicy]::Get([uint32]$a.Id,$r)
            Log ('Rol '+$r+' ACTUAL: '+(Show-Endpoint $current))
            Log ('Rol '+$r+' ORIGINAL: '+(Show-Endpoint $want))
            Log ('Rol '+$r+' DESTINO: '+(Show-Endpoint $saved.Target))
            if(!(Same-Endpoint $current $want)) {
                if(!(Same-Endpoint $current $saved.Target)){throw 'La salida fue modificada externamente; no se sobrescribe.'}
                [RcoAudioPolicy]::Set([uint32]$a.Id,$r,$want)
            }
            $actual=[RcoAudioPolicy]::Get([uint32]$a.Id,$r)
            if(!(Same-Endpoint $actual $want)){throw 'La lectura no coincide con el backup.'}
            Log ('RESTORE rol '+$r+' OK')
        } catch { $fail+=('Rol '+$r+': '+$_.Exception.Message); Log $fail[-1] }
    }
    if($fail.Count){throw 'Restauracion incompleta. Backup conservado. '+($fail -join '; ')}
    Remove-Item -LiteralPath $journal; $route.Enabled=$true; $restore.Enabled=$false; $archive.Enabled=$false
    Log 'RESTORE OK. Comprueba que la aplicacion vuelve a sonar.'
}
function Apply-Route {
    Lock-Router
    if(Test-Path -LiteralPath $journal){throw 'Primero restaura el ruteo pendiente.'}
    if($app.SelectedIndex -lt 0 -or $device.SelectedIndex -lt 0){throw 'Selecciona una aplicacion y una salida silenciosa.'}
    $chosen=$script:apps[$app.SelectedIndex]; $d=$script:devices[$device.SelectedIndex]
    $a=Resolve-App $chosen
    if($a.Path -notmatch '(?i)[\\/](winamp|renoise)\.exe$'){throw 'Aplicacion no admitida en este test.'}
    if($a.Id -ne $chosen.Id -or $a.Started -ne $chosen.Started){throw 'La aplicacion se reinicio. Pulsa REFRESH.'}
    if(!(Get-Outputs | Where-Object {$_.Id -eq $d.Id})){throw 'La salida ya no esta activa. Pulsa REFRESH.'}
    if(!$script:pendingWeb){
        $confirm=[Windows.Forms.MessageBox]::Show(('Redirigir '+$a.Label+' a '+$d.Name+'? Verifica que Chrome no use esa salida.'),'RCO - confirmar',[Windows.Forms.MessageBoxButtons]::YesNo,[Windows.Forms.MessageBoxIcon]::Question)
        if($confirm -ne [Windows.Forms.DialogResult]::Yes){return}
    }
    $roles=[string[]]@('','','')
    for($r=0;$r -lt 3;$r++){$roles[$r]=[string][RcoAudioPolicy]::Get([uint32]$a.Id,$r)}
    if($roles.Count -ne 3){throw 'No se pudo leer la configuracion original completa.'}
    for($r=0;$r -lt 3;$r++){Log ('ORIGINAL rol '+$r+': '+ $(if($roles[$r]){$roles[$r]}else{'DEFAULT'}))}
    $saved=[ordered]@{Id=$a.Id; Path=$a.Path; Started=$a.Started; Roles=$roles; Target=$d.Packed}
    Save-Journal $saved; $route.Enabled=$false; $restore.Enabled=$true; $archive.Enabled=$true
    try {
        for($r=0;$r -lt 3;$r++){
            [RcoAudioPolicy]::Set([uint32]$a.Id,$r,$d.Packed)
            if(!(Same-Endpoint ([RcoAudioPolicy]::Get([uint32]$a.Id,$r)) $d.Packed)){throw ('La lectura no coincide para el rol '+$r)}
            Log ('ROUTE rol '+$r+' OK')
        }
        Log 'ROUTE OK (politica). Comprueba silencio y captura directa en RCO.'
    } catch { Log ('ERROR: '+$_.Exception.Message); try{Restore-Route}catch{Log ('RESTORE ERROR: '+$_.Exception.Message)}; throw }
}
$form=New-Object Windows.Forms.Form
$form.Text='RCO SILENT ROUTER - TEST002B'; $form.ClientSize=New-Object Drawing.Size(760,554); $form.StartPosition='CenterScreen'; $form.MinimumSize=$form.Size; $form.BackColor=[Drawing.Color]::FromArgb(30,32,35); $form.ForeColor=[Drawing.Color]::White; $form.Font=New-Object Drawing.Font('Segoe UI',10)
function Label($s,$x,$y,$w,$h){$c=New-Object Windows.Forms.Label; $c.Text=$s;$c.SetBounds($x,$y,$w,$h);$form.Controls.Add($c);return $c}
function Combo($x,$y,$w){$c=New-Object Windows.Forms.ComboBox;$c.DropDownStyle='DropDownList';$c.SetBounds($x,$y,$w,32);$form.Controls.Add($c);return $c}
function Button($s,$x,$y,$w){$c=New-Object Windows.Forms.Button;$c.Text=$s;$c.SetBounds($x,$y,$w,36);$c.FlatStyle='Flat';$c.BackColor=[Drawing.Color]::FromArgb(61,65,71);$form.Controls.Add($c);return $c}
$heading=Label 'RCO SILENT ROUTER  /  WEB BRIDGE TEST002B' 18 14 700 32; $heading.Font=New-Object Drawing.Font('Segoe UI',15,[Drawing.FontStyle]::Bold);$heading.ForeColor=[Drawing.Color]::Orange
[void](Label 'Aplicacion (Winamp / Renoise (experimental))' 20 55 710 24); $app=Combo 20 80 720
[void](Label 'Destino silencioso existente (no cambia la salida global)' 20 115 710 24);$device=Combo 20 140 720
$refresh=Button 'REFRESH' 20 180 100
$route=Button 'ROUTE TO SILENT OUTPUT' 128 180 242
$restore=Button 'RESTORE ORIGINAL' 378 180 176
$archive=Button 'ARCHIVE BACKUP' 562 180 178
[void](Label 'No procesa audio. Usa CONNECT APP AUDIO en la efectera. Monitoriza el resultado.' 20 226 720 38)
[void](Label 'WEB LINK - copia el codigo en la efectera. No lo compartas.' 20 264 720 24)
$pair=New-Object Windows.Forms.TextBox;$pair.ReadOnly=$true;$pair.SetBounds(20,292,560,30);$form.Controls.Add($pair)
$copy=Button 'COPY CODE' 588 288 152
$bridgeStatus=Label 'WEB LINK OFF' 20 328 500 25
$openWeb=Button 'OPEN LOCAL WEB' 548 324 192
$openWeb.Enabled=$false
$openWeb.Add_Click({Open-Web})
$log=New-Object Windows.Forms.TextBox;$log.Multiline=$true;$log.ReadOnly=$true;$log.ScrollBars='Vertical';$log.SetBounds(20,362,720,170);$log.BackColor=[Drawing.Color]::FromArgb(17,19,21);$log.ForeColor=[Drawing.Color]::LightGreen;$form.Controls.Add($log)
$script:bridge=$null; $script:owner=''; $script:expires=[DateTime]::MinValue; $script:pendingWeb=$null
function Open-Web {
    if($script:bridge){Start-Process ('http://127.0.0.1:'+$script:bridge.Port+'/#rco-local='+$script:bridge.Token)}
}
function Show-Router {
    $form.Show(); $form.WindowState='Normal'; $form.ShowInTaskbar=$true; $form.Activate()
    # Request foreground without forcing permanent always-on-top.
    $form.TopMost=$true; $form.TopMost=$false; $form.BringToFront()
}
function Cancel-Web([string]$reason){
    if($script:pendingWeb){$q=$script:pendingWeb;$script:pendingWeb=$null;$route.Text='ROUTE TO SILENT OUTPUT';$q.Complete(409,(Bridge-JSON @{error=$reason}));Log ('WEB CANCEL: '+$reason)}
}
function Confirm-Web {
    $q=$script:pendingWeb
    if(!$q){Apply-Route;return}
    try{
        if([DateTime]::UtcNow -gt $q.Deadline){throw 'Solicitud vencida. Vuelve a conectar desde la web.'}
        Apply-Route
        if(!(Test-Path -LiteralPath $journal)){throw 'Ruteo cancelado en el portable.'}
        if([DateTime]::UtcNow -gt $q.Deadline){Restore-Route;throw 'Solicitud vencida. Salida restaurada.'}
        $script:owner=$q.Session;$script:expires=[DateTime]::UtcNow.AddSeconds(45)
        $bridgeStatus.Text='WEB LINK ACTIVE - restauracion por desconexion';Log 'WEB ROUTE OK'
        $state=Bridge-State;$state['owned']=$true;$q.Complete(200,(Bridge-JSON $state));$form.Hide()
    }catch{$q.Complete(409,(Bridge-JSON @{error=$_.Exception.Message}));throw}
    finally{$script:pendingWeb=$null;$route.Text='ROUTE TO SILENT OUTPUT'}
}
$serializer=New-Object System.Web.Script.Serialization.JavaScriptSerializer
function Bridge-JSON($obj){return $serializer.Serialize($obj)}
function Bridge-State {
    $a='';$d='';if($app.SelectedIndex -ge 0){$a=$script:apps[$app.SelectedIndex].Label};if($device.SelectedIndex -ge 0){$d=$script:devices[$device.SelectedIndex].Name}
    return @{version='TEST002B';application=$a;destination=$d;pending=[bool](Test-Path -LiteralPath $journal);managed=[bool]$script:owner}
}
function Clear-Owner { $script:owner='';$script:expires=[DateTime]::MinValue;$bridgeStatus.Text='WEB LINK READY' }
function Bridge-Handle($q) {
    if([DateTime]::UtcNow -gt $q.Deadline){$q.Complete(504,'{}');return}
    try {
        switch($q.Command){
            '/status' {}
            '/app-open' {
                if(!$LocalStart){throw 'No es una sesion local.'}
                if($script:appSession -and $script:appSession -ne $q.Session){throw 'Otra pagina local ya esta vinculada.'}
                $script:appSession=$q.Session;$script:appExpires=[DateTime]::UtcNow.AddSeconds(100)
            }
            '/app-ping' {
                if(!$LocalStart -or $script:appSession -ne $q.Session){throw 'Sesion local no vinculada.'}
                $script:appExpires=[DateTime]::UtcNow.AddSeconds(100)
            }
            '/app-close' {
                if(!$LocalStart -or $script:appSession -ne $q.Session){throw 'Sesion local no vinculada.'}
                $script:appExpires=[DateTime]::UtcNow.AddSeconds(3)
            }
            '/route' {
                Lock-Router
                if($script:owner -and $script:owner -eq $q.Session){$script:expires=[DateTime]::UtcNow.AddSeconds(45)}
                else {
                    if(Test-Path -LiteralPath $journal){throw 'Ruteo pendiente. Restaura desde el portable.'}
                    if($script:pendingWeb){throw 'Otra solicitud de ruteo pendiente.'}
                    Refresh-UI
                    $script:pendingWeb=$q;$route.Text='CONFIRM WEB ROUTE'
                    Log 'WEB REQUEST - selecciona la misma app y una salida silenciosa que el navegador no use. CONFIRM WEB ROUTE aplica el cambio.'
                    Show-Router
                    return
                }
            }
            '/heartbeat' {
                if(!$script:owner -or $script:owner -ne $q.Session -or !(Test-Path -LiteralPath $journal)){throw 'La pagina no tiene un ruteo activo.'}
                $script:expires=[DateTime]::UtcNow.AddSeconds(45)
            }
            '/restore' {
                if($script:pendingWeb -and $script:pendingWeb.Session -eq $q.Session){Cancel-Web 'Captura desconectada';$form.Hide()}
                if($script:owner -and $script:owner -ne $q.Session){throw 'El ruteo pertenece a otra sesion.'}
                if($script:owner -eq $q.Session){Restore-Route;Clear-Owner;Log 'WEB RESTORE OK'}
                elseif(Test-Path -LiteralPath $journal){throw 'Restauracion manual pendiente en el portable.'}
            }
        }
        $state=Bridge-State;$state['owned']=($script:owner -eq $q.Session);$q.Complete(200,(Bridge-JSON $state))
    }catch{Log ('WEB ERROR: '+$_.Exception.Message);$q.Complete(409,(Bridge-JSON @{error=$_.Exception.Message}))}
}
$copy.Add_Click({if($pair.Text){[Windows.Forms.Clipboard]::SetText($pair.Text)}})
$timer=New-Object Windows.Forms.Timer;$timer.Interval=180
$timer.Add_Tick({
    $timer.Stop()
    try {
        if($script:pendingWeb -and [DateTime]::UtcNow -gt $script:pendingWeb.Deadline){Cancel-Web 'Tiempo de confirmacion agotado'}
        if($script:owner -and (!(Test-Path -LiteralPath $journal))){Clear-Owner}
        if($script:owner -and [DateTime]::UtcNow -gt $script:expires){
            Log 'WEB TIMEOUT - restaurando salida original.'
            try{Restore-Route;Clear-Owner}catch{Log ('RESTORE ERROR: '+$_.Exception.Message);Clear-Owner;$bridgeStatus.Text='RESTORE pendiente - revisa el respaldo'}
        }
        if($script:bridge){$q=$script:bridge.Next();if($q){Bridge-Handle $q}}
        if($LocalStart -and [DateTime]::UtcNow -gt $script:appExpires){
            $script:autoClosing=$true;$script:exitRequested=$true;$form.Close()
        }
    }finally{if(!$form.IsDisposed){$timer.Start()}}
})
function Run-UI($action){$was=$timer.Enabled;$timer.Stop();try{& $action}catch{Log ('ERROR: '+$_.Exception.Message);if(!$LocalStart){[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'RCO TEST002B')}}finally{if($was){$timer.Start()}}}
$refresh.Add_Click({Run-UI {Refresh-UI}});$route.Add_Click({Run-UI {Confirm-Web}});$restore.Add_Click({Run-UI {Restore-Route;Clear-Owner}});$archive.Add_Click({Run-UI {Archive-Journal;if(!(Test-Path -LiteralPath $journal)){Clear-Owner}}})
$script:exitRequested=$false
$form.Add_FormClosing({param($sender,$e)
    if(!$script:exitRequested -and $e.CloseReason -eq [Windows.Forms.CloseReason]::UserClosing){$e.Cancel=$true;Cancel-Web 'Ventana cerrada';$form.Hide();return}
    Cancel-Web 'Router cerrado';$timer.Stop();if($script:hasMutex -and (Test-Path -LiteralPath $journal)){try{Restore-Route}catch{Log ('RESTORE ERROR: '+$_.Exception.Message);if($script:autoClosing){try{Add-Content -LiteralPath (Join-Path $dir 'restore-error.log') -Value ((Get-Date -Format o)+' '+$_.Exception.Message) -Encoding UTF8}catch{};return};$answer=[Windows.Forms.MessageBox]::Show('No se pudo restaurar. El backup sigue guardado. Cerrar igualmente?','RCO - restauracion pendiente',[Windows.Forms.MessageBoxButtons]::YesNo,[Windows.Forms.MessageBoxIcon]::Warning);if($answer -ne [Windows.Forms.DialogResult]::Yes){$e.Cancel=$true;$timer.Start()}}}})
# Modeless tray service: no visible form before an explicit APP AUDIO request.
$tray=New-Object Windows.Forms.NotifyIcon
$tray.Icon=[Drawing.SystemIcons]::Application;$tray.Text='RCO Silent Router TEST002B';$tray.Visible=$true
$menu=New-Object Windows.Forms.ContextMenuStrip
$showItem=$menu.Items.Add('OPEN RCO ROUTER');$showItem.Add_Click({Run-UI {if(!(Test-Path -LiteralPath $journal)){Refresh-UI};Show-Router}})
$webItem=$menu.Items.Add('OPEN LOCAL WEB');$webItem.Add_Click({Open-Web})
$exitItem=$menu.Items.Add('EXIT / RESTORE');$exitItem.Add_Click({$script:exitRequested=$true;$form.Close();if(!$form.IsDisposed){$script:exitRequested=$false}})
$tray.ContextMenuStrip=$menu;$tray.Add_DoubleClick({Show-Router})
$form.Add_FormClosed({[Windows.Forms.Application]::ExitThread()})
try {
    [void]$form.Handle
    Run-UI {Refresh-UI}
    try{$webRoot=Split-Path -Parent $PSScriptRoot;$script:bridge=New-Object RcoBridge -ArgumentList $webRoot,([bool]$LocalStart);$openWeb.Enabled=(Test-Path -LiteralPath (Join-Path $webRoot 'index.html'));$pair.Text=$script:bridge.Token;$bridgeStatus.Text=('WEB LINK READY - 127.0.0.1:'+$script:bridge.Port);Log 'WEB LINK READY';$timer.Start()}catch{Log ('WEB LINK ERROR: '+$_.Exception.Message);$bridgeStatus.Text='WEB LINK OFF - modo manual disponible'}
    if($LocalStart){if(!$script:bridge -or !$openWeb.Enabled){throw 'No se pudo iniciar el servidor local.'};Open-Web}else{Show-Router}
    [Windows.Forms.Application]::Run()
} finally { $tray.Visible=$false;$tray.Dispose();$menu.Dispose();$timer.Stop();$timer.Dispose();if($script:bridge){$script:bridge.Dispose()};if($script:hasMutex){$mutex.ReleaseMutex()};$mutex.Dispose() }
