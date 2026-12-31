$script:echecs=0
function Verif($nom,$ok){ if($ok){"OK    $nom"|Write-Host}else{"ECHEC $nom"|Write-Host;$script:echecs++} }
$c='C:\sources\InstallationPC'; $dn="$c\InstallationPCData"; $menu="$env:ProgramData\Microsoft\Windows\Start Menu\Programs"; $st='AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup'; $lp='Configurer mon poste.lnk'
$as='HKLM:\SOFTWARE\Microsoft\Active Setup\Installed Components'; $wl='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'; $pe='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization'; $csp='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'
$moi=$env:USERPROFILE; $script=Join-Path $PWD 'docs\DESINSTALLATION.ps1'; [void](mkdir C:\res,C:\ailleurs -Force); [void](icacls C:\res /grant '*S-1-1-0:(OI)(CI)F'); 'garde'|Set-Content C:\ailleurs\precieux.txt
$mdp=ConvertTo-SecureString 'Essai-Un!2026x' -AsPlainText -Force
foreach($n in 'simple','lien','ouvert'){ [void](New-LocalUser $n -Password $mdp); Add-LocalGroupMember -SID S-1-5-32-545 -Member $n -EA 0; $cr=New-Object Management.Automation.PSCredential("$env:COMPUTERNAME\$n",$mdp); Start-Process cmd '/c exit' -Credential $cr -LoadUserProfile -WorkingDirectory C:\ -Wait; if($n -eq 'ouvert'){ $crOuvert=$cr } }
Start-Sleep 5
function Installer { $p=Start-Process powershell "-NoProfile -ExecutionPolicy Bypass -STA -File C:\Windows\InstallationPC.ps1 -Relaunched -Silencieux" -Wait -PassThru; "installation : code $($p.ExitCode)" }
function Poser {
  Copy-Item "$PWD\InstallationPC.ps1" C:\Windows; Installer
  $env:IPC_RACINE=$c; $env:IPC_DONNEES=$env:IPC_RESSOURCES=$dn; $env:IPC_ECRAN_VERROUILLAGE='verrouillage-modele.jpg'
  foreach($e in 'phase3\035-menu-clic-droit','phase3\045-ecran-verrouillage','phase4\012-fond-ecran','phase4\014-eclairage-nocturne'){ powershell -NoProfile -ExecutionPolicy Bypass -File "$dn\scripts\$e.ps1"|Select -Last 1 }
  Get-ChildItem env:IPC_*|Remove-Item
  Get-ScheduledTask -TaskPath '\InstallationPC\'|select -First 1|%{ Register-ScheduledTask 'Reprise de la preparation' -TaskPath '\InstallationPC\' -Action $_.Actions[0] -Force|Out-Null }
  foreach($n in 'Deploiement InstallationPC',"InstallationPC-$([guid]::NewGuid())"){ [void](Register-ScheduledTask $n -Action (New-ScheduledTaskAction -Execute cmd.exe -Argument '/c exit')) }
  '{}'|Set-Content "$c\reglages.json"; (Get-Item "$c\reglages.json").IsReadOnly=$true; 'x'|Set-Content "$c\InstallationPC.ps1.bak"; [void](mkdir "$c\softwares","$c\InstallationPCData.efface-20261231-120000","$dn\lecture seule" -Force); 'x'|Set-Content "$dn\lecture seule\l.txt"; (Get-Item "$dn\lecture seule\l.txt").IsReadOnly=$true
  cmd /c mklink /J "$dn\software\lien" C:\ailleurs|Out-Null
  [void](mkdir C:\Windows\Setup\Scripts,C:\Windows\InstallationPC-temp -Force); 'x'|Set-Content C:\Windows\Setup\Scripts\PremiereSession.cmd; 'x'|Set-Content C:\Windows\Temp\InstallationPC-x.txt; 'x'|Set-Content "$env:PUBLIC\Desktop\InstallationPC.lnk"
  foreach($r in $moi,'C:\Users\simple','C:\Users\ouvert'){ [void](mkdir "$r\AppData\Local\InstallationPC\InstallationPCData","$r\$st","$r\Desktop" -Force); 'x'|Set-Content "$r\AppData\Local\InstallationPC\InstallationPCData\etat.json"; 'x'|Set-Content "$r\$st\$lp"; 'x'|Set-Content "$r\Desktop\$lp" }
  [void](mkdir 'C:\Users\simple\OneDrive - Societe\Bureau' -Force); 'x'|Set-Content "C:\Users\simple\OneDrive - Societe\Bureau\$lp"
}
function Fond { cmd /c 'reg load HKU\VERIF C:\Users\Default\NTUSER.DAT >nul 2>&1'; $a=[string](Get-ItemProperty 'Registry::HKEY_USERS\VERIF\Software\Policies\Microsoft\Windows\Personalization' -EA 0).ThemeFile; $b=[string](Get-ItemProperty 'Registry::HKEY_USERS\VERIF\Control Panel\Desktop').Wallpaper; [GC]::Collect(); [GC]::WaitForPendingFinalizers(); cmd /c 'reg unload HKU\VERIF >nul 2>&1'; "$a|$b" }
function Taches { @(Get-ScheduledTask|?{ $_.TaskName -match 'InstallationPC' -or $_.TaskPath -match 'InstallationPC' }).Count }
function Pose($t){ $l=[ordered]@{ '4 taches ou plus'=(Taches) -ge 4; 'cle registre'=(Get-ItemProperty HKLM:\SOFTWARE\InstallationPC -EA 0).Dossier -eq $c; 'active setup'=(Test-Path "$as\InstallationPC-EclairageNocturne") -and (Test-Path "$as\InstallationPC-MenuClassique"); 'verrouillage'=[bool](Get-ItemProperty $pe -EA 0).LockScreenImage; 'menu'=(Test-Path "$menu\$lp") -and (Test-Path "$menu\InstallationPC.lnk"); 'default'=Test-Path "C:\Users\Default\$st\$lp"; 'fond'=(Fond) -match 'InstallationPCData.*\|.*InstallationPCData' }; foreach($k in $l.Keys){ Verif "$t, pose : $k" $l[$k] } }
function Nettoye($t){
  Verif "$t : seul le .ps1 reste ($((Get-ChildItem $c -Force).Name -join ', '))" (((Get-ChildItem $c -Force).Name -join ',') -eq 'InstallationPC.ps1')
  Verif "$t : taches" ((Taches) -eq 0 -and -not (Test-Path C:\Windows\System32\Tasks\InstallationPC))
  Verif "$t : registre" (-not (Test-Path HKLM:\SOFTWARE\InstallationPC) -and -not (Test-Path "$as\InstallationPC-*"))
  Verif "$t : verrouillage" (-not (Get-ItemProperty $pe -EA 0).LockScreenImage -and -not (Get-ItemProperty $csp -EA 0).LockScreenImagePath)
  Verif "$t : raccourcis" (-not (Test-Path "$menu\$lp") -and -not (Test-Path "$menu\InstallationPC.lnk") -and -not (Test-Path "$env:PUBLIC\Desktop\InstallationPC.lnk") -and -not (Test-Path "C:\Users\Default\$st\$lp"))
  Verif "$t : C:\Windows" (-not (Test-Path C:\Windows\InstallationPC*) -and -not (Test-Path C:\Windows\Setup\Scripts\PremiereSession.cmd))
  $f=Fond; Verif "$t : fond par defaut ($f)" ($f -match '^\|.*img0\.jpg$'); Verif "$t : lien suivi par personne" (Test-Path C:\ailleurs\precieux.txt)
}
function Profil($r){ (Test-Path "$r\AppData\Local\InstallationPC") -or (Test-Path "$r\$st\$lp") -or (Test-Path "$r\Desktop\$lp") }
function Lance($o='-Oui'){ $s=powershell -NoProfile -ExecutionPolicy Bypass -File $script $o 2>&1|Out-String; Write-Host "--- code $LASTEXITCODE`n$s"; @{Code=$LASTEXITCODE;Texte=$s} }

# 1. Refus : programme ouvert, puis fichier utilise
Poser; Pose 'script'
[void](mkdir 'C:\Users\lien\AppData\Local' -Force); cmd /c mklink /J 'C:\Users\lien\AppData\Local\InstallationPC' C:\ailleurs|Out-Null
$p=Start-Process powershell "-NoProfile -Command `"Start-Sleep 300 # $c\InstallationPC.ps1`"" -PassThru -WindowStyle Hidden; Start-Sleep 3; $r=Lance; Verif 'ouvert : refuse' ($r.Code -eq 1 -and $r.Texte -match 'est ouvert' -and (Taches) -ge 4); Stop-Process -Id $p.Id
$v=[IO.File]::Open("$dn\fonds-ecran\camion.jpg",'Open','Read','None'); $r=Lance; Verif 'fichier utilise : refuse' ($r.Code -eq 1 -and (Taches) -ge 4 -and (Test-Path "$dn\scripts")); $v.Dispose()
# 2. En compte systeme : la session ouverte est celle d'un autre. "ouvert" a son profil charge mais pas de session. Ouverture automatique en attente.
$po=Start-Process powershell '-NoProfile -Command Start-Sleep 900' -Credential $crOuvert -LoadUserProfile -WorkingDirectory C:\ -PassThru; Start-Sleep 5
$j=Get-Content "$dn\etat.json" -Raw|ConvertFrom-Json; $j.Phase=2; $j|ConvertTo-Json -Depth 9|Set-Content "$dn\etat.json"; $avant=Get-ItemProperty $wl; Set-ItemProperty $wl AutoAdminLogon '1'; Set-ItemProperty $wl DefaultUserName 'essai'
[void](Register-ScheduledTask 'Essai systeme' -Action (New-ScheduledTaskAction -Execute cmd.exe -Argument "/c powershell -NoProfile -ExecutionPolicy Bypass -File `"$script`" -Oui > C:\res\s.txt 2>&1") -Principal (New-ScheduledTaskPrincipal -UserId S-1-5-18 -LogonType ServiceAccount -RunLevel Highest) -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries))
Start-ScheduledTask 'Essai systeme'; Start-Sleep 3; for($k=0;$k -lt 150 -and (Get-ScheduledTask 'Essai systeme').State -eq 'Running';$k++){ Start-Sleep 1 }; Get-Content C:\res\s.txt; $code=(Get-ScheduledTaskInfo 'Essai systeme').LastTaskResult; Unregister-ScheduledTask 'Essai systeme' -Confirm:$false
Nettoye 'systeme'; Verif 'code 1, des restes' ($code -eq 1); Verif 'utilisateur connecte : efface avec son compte' (-not (Profil $moi)); Verif 'utilisateur deconnecte : efface' (-not (Profil 'C:\Users\simple')); Verif 'Bureau OneDrive' (-not (Test-Path "C:\Users\simple\OneDrive - Societe\Bureau\$lp"))
Verif 'profil occupe : annonce' ((Profil 'C:\Users\ouvert') -and (Get-Content C:\res\s.txt -Raw) -match 'ouvert\\AppData.*fermer la session'); Verif 'lien dans un profil : pas suivi' ((Test-Path 'C:\Users\lien\AppData\Local\InstallationPC') -and (Get-Content C:\res\s.txt -Raw) -match "lien\\AppData.*c'est un lien")
Verif 'ouverture automatique coupee' ((Get-ItemProperty $wl).AutoAdminLogon -eq '0')
# 3. Relance en administrateur, session fermee entre-temps
Stop-Process -Id $po.Id -Force; Start-Sleep 8; [IO.Directory]::Delete('C:\Users\lien\AppData\Local\InstallationPC'); $r=Lance; Verif 'relance : code 0, plus rien' ($r.Code -eq 0 -and -not (Profil 'C:\Users\ouvert'))
# 4. Commandes a la main de la doc, dans l'ordre (la 2 : cas particulier, deja vu)
Poser; Pose 'a la main'
$doc=[IO.File]::ReadAllText("$PWD\docs\DESINSTALLATION.md"); $doc=$doc.Substring($doc.IndexOf('## Commandes')); $blocs=[regex]::Matches($doc,'(?s)```powershell\r?\n(.*?)```')|%{$_.Groups[1].Value}; Verif '10 blocs' ($blocs.Count -eq 10)
(@($blocs[0])+$blocs[2..8]) -join "`r`n"|Set-Content C:\res\main.ps1 -Encoding UTF8; powershell -NoProfile -ExecutionPolicy Bypass -File C:\res\main.ps1 2>&1|Out-String
Remove-Item C:\Windows\Temp\InstallationPC-x.txt -EA 0; Nettoye 'a la main'; Verif 'a la main : mon profil' (-not (Profil $moi))
"FIN, $script:echecs echec(s)"
