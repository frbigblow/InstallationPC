. $PSScriptRoot\outils.ps1
Add-Type 'using System; using System.Runtime.InteropServices; public static class B { public struct R{public int L,T,Rr,B;} [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r); [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f); [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h); [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr h); [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, System.Text.StringBuilder s, int n); }'
function ImageF($h,$nom){ $r=New-Object B+R; [void][B]::GetWindowRect($h,[ref]$r); $b=New-Object Drawing.Bitmap ([math]::Max(1,$r.Rr-$r.L)),([math]::Max(1,$r.B-$r.T)); $g=[Drawing.Graphics]::FromImage($b); $dc=$g.GetHdc(); [void][B]::PrintWindow($h,$dc,2); $g.ReleaseHdc($dc); $m=New-Object IO.MemoryStream; $b.Save($m,'Png'); Write-Host "IMG $nom $([Convert]::ToBase64String($m.ToArray()))" }
function Titre($x){ $s=New-Object Text.StringBuilder 2000; [void][B]::GetWindowTextW($x,$s,2000); "$s" }
function Enfants($h){ $x=[IntPtr]::Zero; while(($x=[W]::FindWindowExW($h,$x,[NullString]::Value,[NullString]::Value)) -ne 0){ $x; Enfants $x } }
function Bouton($h,$t){ foreach($x in Enfants $h){ if((Titre $x) -eq $t -and [B]::IsWindowVisible($x)){ return $x } }; [IntPtr]::Zero }
# Fenetre visible du programme qui contient un bouton
function Attend($bouton,$s=60){ for($k=0;$k -lt $s*3;$k++){ $x=[IntPtr]::Zero; while(($x=[W]::FindWindowExW(0,$x,[NullString]::Value,[NullString]::Value)) -ne 0){ if([B]::IsWindowVisible($x) -and ((Titre $x) -like 'InstallationPC*' -or (Titre $x) -like 'Configurer mon poste*') -and (Bouton $x $bouton) -ne 0){ return $x } }; Start-Sleep -m 300 }; Write-Host "pas de fenetre avec : $bouton"; Image "absente-$($bouton -replace '\W')"; [IntPtr]::Zero }
function Clique($h,$t){ [void][W]::PostMessageW((Bouton $h $t),0xF5,0,0); Start-Sleep -m 700 }
function Processus { @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | ?{$_.CommandLine -match 'InstallationPC\.ps1'}) }
function Ferme { Processus | %{ Stop-Process -Id $_.ProcessId -Force -EA 0 }; Start-Sleep 2 }
function Texte($h){ (Enfants $h | %{ Titre $_ }) -join "`n" }
$c='C:\sources\InstallationPC'; $dn="$c\InstallationPCData"; $d='C:\depot'; $u=New-Object Text.UTF8Encoding $true
$menu="$env:ProgramData\Microsoft\Windows\Start Menu\Programs"; $dem='C:\Users\Default\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\Configurer mon poste.lnk'; $wl='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
for($k=0;$k -lt 5;$k++){ Get-Process WWAHost,CloudExperienceHostBroker,UserOOBEBroker,WebExperienceHostApp -EA 0|Stop-Process -Force -EA 0; Start-Sleep 1 }
$base=[IO.File]::ReadAllText("$PWD\InstallationPC.ps1"); foreach($a in '"https://github.com/$GithubOwner/$GithubRepo"','"https://api.github.com/repos/$GithubOwner/$GithubRepo"'){ Verif 'adresse a remplacer' $base.Contains($a); $base=$base.Replace($a,'"http://127.0.0.1:8099/x/InstallationPC"') }
$vv=[regex]::Match($base,"\`$Version\s+= '([\d.]+)'").Groups[1].Value
function Publier($v){ [IO.File]::WriteAllText("$d\source\InstallationPC.ps1",($base -replace "(\`$Version\s+= ')[\d.]+'","`${1}$v'"),$u); $v|Set-Content "$d\version.txt" }
[void](mkdir "$d\source",C:\src1 -Force); Copy-Item "$PWD\InstallationPCData" "$d\source" -Recurse; Publier $vv; [IO.File]::WriteAllText('C:\src1\InstallationPC.ps1',$base,$u)
$srv=Start-Process python "$PSScriptRoot\serveur.py" -PassThru -WindowStyle Hidden; Start-Sleep 6
function Lance($f){ [void](Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File $f") }
function Parametres { $h=Attend 'Paramètres' 120; Start-Sleep 5; $i=[W]::FindWindowW([NullString]::Value,'InstallationPC - Identifiants'); foreach($t in 'Annuler','Plus tard'){ $x=[IntPtr]::Zero; while(($x=[W]::FindWindowExW(0,$x,[NullString]::Value,[NullString]::Value)) -ne 0){ if([B]::IsWindowVisible($x) -and $x -ne $h -and (Titre $x) -like 'InstallationPC*' -and (Bouton $x $t) -ne 0){ Clique $x $t } } }; Clique $h 'Paramètres'; Attend 'Reset complet' 20 }
function Liste($l){ (Enfants $l | ?{ $s=New-Object Text.StringBuilder 200; [void][W]::GetClassNameW($_,$s,200); "$s" -match 'LISTBOX' }) }
function Coche($l,$nom){ $x=Liste $l; $i=[int][W]::SendMessageW($x,0x18F,[IntPtr](-1),$nom); $h=[int][W]::SendMessageW($x,0x1A1,0,[NullString]::Value); $pos=[IntPtr]((($i*$h+[int]($h/2)) -shl 16) -bor 60); [void][W]::PostMessageW($x,0x201,1,$pos); [void][W]::PostMessageW($x,0x202,0,$pos); Start-Sleep -m 600; "coche $nom : ligne $i, hauteur $h" | Write-Host }
function Choisit($p,[string[]]$cases){ Clique $p 'Reset complet'; $l=Attend 'Continuer' 20; foreach($x in $cases){ Clique $l $x }; Clique $l 'Continuer' }
$mdp=ConvertTo-SecureString 'Essai-Un!2026x' -AsPlainText -Force; [void](New-LocalUser simple -Password $mdp); Add-LocalGroupMember -SID S-1-5-32-545 -Member simple -EA 0; $cred=New-Object Management.Automation.PSCredential("$env:COMPUTERNAME\simple",$mdp); $sid=(Get-LocalUser simple).SID.Value; $moi=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$ls='C:\Users\simple\AppData\Local\InstallationPC\InstallationPCData'
function PosteSimple { [void](Start-Process powershell "-NoProfile -ExecutionPolicy Bypass -STA -File $c\InstallationPC.ps1 -Relaunched -Utilisateur -SansMiseAJour" -Credential $cred -LoadUserProfile -WorkingDirectory C:\); for($k=0;$k -lt 40 -and -not (Test-Path "$ls\etat.json") -and -not (Test-Path "$ls\config.json");$k++){ Start-Sleep 1 }; Start-Sleep 5; Ferme }
function Etat { (Test-Path "$dn\etat.json") -and (Test-Path "$dn\journaux\journal.log") -and @(Get-ScheduledTask -TaskPath '\InstallationPC\' -EA 0).Count -eq 2 -and (Get-ItemProperty HKLM:\SOFTWARE\InstallationPC -EA 0).Dossier -eq $c }

# Installation, puis traces d'une preparation commencee
Lance C:\src1\InstallationPC.ps1; $f=Attend 'Installer dans ce dossier' 90; Clique $f 'Installer dans ce dossier'; $p=Parametres; Verif 'installe' (Etat); ImageF $p 'parametres'; Ferme
[void](mkdir "$dn\software\Perso","$dn\secrets",(Split-Path $dem) -Force); 'x'|Set-Content "$dn\software\Perso\mon-installateur.msi"; 'x'|Set-Content "$dn\secrets\identifiants.json"; '{}'|Set-Content "$c\reglages.json"; (Get-Item "$c\reglages.json").IsReadOnly=$true
'x'|Set-Content $dem; [void](mkdir "$env:LOCALAPPDATA\InstallationPC\InstallationPCData" -Force); 'garde'|Set-Content "$c\autre.txt"
$k=[Microsoft.Win32.Registry]::LocalMachine.CreateSubKey('SOFTWARE\InstallationPC\RedemarrageRequis',[Microsoft.Win32.RegistryKeyPermissionCheck]::Default,[Microsoft.Win32.RegistryOptions]::Volatile); $k.Dispose()
$old=Get-ItemProperty $wl; Set-ItemProperty $wl AutoAdminLogon '1'; Set-ItemProperty $wl DefaultUserName 'essai'

# 1. Refus : rien ne doit etre efface
Lance "$c\InstallationPC.ps1"; $p=Parametres
$autre=Start-Process powershell "-NoProfile -Command `"Start-Sleep 600 # $c\InstallationPC.ps1 -Utilisateur`"" -PassThru -WindowStyle Hidden; Start-Sleep 2
Choisit $p 'InstallationPC'; $m=Attend 'OK' 20; Verif 'ouvert ailleurs : refuse' ((Texte $m) -match 'ouvert ailleurs'); Clique $m 'OK'; Stop-Process -Id $autre.Id; Start-Sleep 1
Choisit $p 'InstallationPC'; $m=Attend "J'ai compris les conséquences" 30; $t=Texte $m; Verif 'a jour : pas de question de version' ($t -match "version $([regex]::Escape($vv))" -and $t -notmatch 'disponible'); Verif 'fichiers perso listes' ($t -match 'mon-installateur\.msi' -and $t -match 'reglages\.json' -and $t -notmatch 'camion'); Verif 'bouton bloque avant la case' (-not [B]::IsWindowEnabled((Bouton $m 'Reset complet'))); ImageF $m 'avertissement'; $t
Clique $m 'Annuler'; Verif 'annuler : rien change' (Etat)
$v=[IO.File]::Open("$dn\fonds-ecran\camion.jpg",'Open','Read','None'); Choisit $p 'InstallationPC'; $m=Attend 'OK' 30; Verif 'fichier ouvert : refuse' ((Texte $m) -match 'rien n.a .t. effac'); (Texte $m); Clique $m 'OK'; $v.Dispose(); Verif 'fichier ouvert : rien change' (Etat)
$v=[IO.File]::Open("$dn\journaux\journal.log",'Open','Read','ReadWrite'); Choisit $p 'InstallationPC'; $m=Attend "J'ai compris les conséquences" 30; Clique $m "J'ai compris les conséquences"; Clique $m 'Reset complet'; $m=Attend 'OK' 30; Verif 'journal ouvert : refuse' ((Texte $m) -match 'rien n.a .t. effac'); (Texte $m); ImageF $m 'refus'; Clique $m 'OK'; $v.Dispose(); Verif 'journal ouvert : rien change' (Etat)

# 2. Nouvelle version, somme de controle fausse, puis bonne
Publier '9.9.9'; 'x'|Set-Content "$d\faux_hash"
Choisit $p 'InstallationPC'; $m=Attend 'Installer la 9.9.9' 30; ImageF $m 'mise-a-jour'; Clique $m 'Installer la 9.9.9'; $m=Attend "J'ai compris les conséquences" 30; Verif 'avertissement : nouvelle version' ((Texte $m) -match 'version 9\.9\.9'); Clique $m "J'ai compris les conséquences"; Clique $m 'Reset complet'; $m=Attend 'OK' 30; Verif 'mauvais fichier : annule' ((Texte $m) -match 'somme de contr'); Clique $m 'OK'; Verif 'mauvais fichier : rien change' (Etat)
Remove-Item "$d\faux_hash"
Choisit $p 'InstallationPC'; $m=Attend 'Installer la 9.9.9' 30; Clique $m 'Installer la 9.9.9'; $m=Attend "J'ai compris les conséquences" 30; Clique $m "J'ai compris les conséquences"; Clique $m 'Reset complet'
$f=Attend 'Installer dans ce dossier' 60; Verif 'fenetre d installation ouverte' ($f -ne 0); Start-Sleep 3; ImageF $f 'apres-reset'; Image 'ecran-apres-reset'
Verif 'une seule copie ouverte' (@(Processus).Count -eq 1)
Verif 'version 9.9.9' ([IO.File]::ReadAllText("$c\InstallationPC.ps1") -match "Version\s+= '9\.9\.9'")
"reste : $((Get-ChildItem $c -Recurse -Force).FullName -join ' | ')"; Verif 'seuls le programme et le fichier inconnu restent' (((Get-ChildItem $c -Force).Name -join ',') -eq 'autre.txt,InstallationPC.ps1')
$s=New-Object -ComObject Schedule.Service; $s.Connect(); Verif 'dossier de taches efface' (-not @($s.GetFolder('\').GetFolders(0)|?{$_.Name -eq 'InstallationPC'}))
$ws=New-Object -ComObject WScript.Shell; foreach($l in "$menu\InstallationPC.lnk","$menu\Configurer mon poste.lnk",'C:\Users\Public\Desktop\InstallationPC.lnk'){ Verif "garde : $l" ((Test-Path $l) -and $ws.CreateShortcut($l).IconLocation -match 'powershell\.exe,0') }; Verif 'demarrage du profil Default efface' (-not (Test-Path $dem))
Verif 'utilisateur pas coche : avancement garde' (Test-Path "$env:LOCALAPPDATA\InstallationPC")
$r=Get-Item HKLM:\SOFTWARE\InstallationPC; Verif "registre ($($r.GetValueNames()) / $($r.GetSubKeyNames()))" (-not $r.GetValueNames() -and ($r.GetSubKeyNames() -join ',') -eq 'ResetComplet')
Verif 'ouverture automatique retiree' ((Get-ItemProperty $wl).AutoAdminLogon -eq '0')

# 3. La GPO passe pendant que la fenetre attend
Copy-Item "$d\source\InstallationPC.ps1" C:\Windows\InstallationPC.ps1; & powershell -NoProfile -ExecutionPolicy Bypass -STA -File C:\Windows\InstallationPC.ps1 -Relaunched -Silencieux; Verif "GPO : code $LASTEXITCODE, rien installe" ($LASTEXITCODE -eq 0 -and -not (Test-Path $dn) -and -not (Get-ChildItem C:\sources -Filter '*.ancien-*')); Remove-Item C:\Windows\InstallationPC.ps1
[void](Start-Process powershell "-NoProfile -ExecutionPolicy Bypass -STA -File $c\InstallationPC.ps1 -Relaunched -Utilisateur"); $m=Attend 'OK' 40; Verif 'Configurer mon poste avant installation : message' ((Texte $m) -match 'pas install'); Clique $m 'OK'; Start-Sleep 2
# 4. Reinstallation depuis cette fenetre
Clique $f 'Installer dans ce dossier'; $h=Attend 'Paramètres' 120; Start-Sleep 5; Verif 'reinstalle' (Etat); $e=Get-Content "$dn\etat.json" -Raw|ConvertFrom-Json; Verif 'phase 1, neuf' ($e.Phase -eq 1 -and -not $e.Termine -and $e.Version -eq '9.9.9'); Verif 'marque retiree' (-not (Test-Path HKLM:\SOFTWARE\InstallationPC\ResetComplet)); Verif 'icone remise' ($ws.CreateShortcut("$menu\InstallationPC.lnk").IconLocation -match 'InstallationPC\.ico' -and $ws.CreateShortcut("$menu\Configurer mon poste.lnk").IconLocation -match 'utilisateur\.ico' -and $ws.CreateShortcut('C:\Users\Public\Desktop\InstallationPC.lnk').IconLocation -match 'InstallationPC\.ico'); Verif 'scripts revenus' (Test-Path "$dn\scripts\_commun.ps1"); Image 'reinstalle'
# 4b. Utilisateurs seulement, depuis InstallationPC ; "simple" n'a aucun droit administrateur
Ferme; $A=[Windows.Automation.AutomationElement]; $lu="$env:LOCALAPPDATA\InstallationPC\InstallationPCData"; [void](mkdir $lu -Force); 'moi'|Set-Content "$lu\valeurs.json"; PosteSimple; Verif 'simple : poste ouvert' (Test-Path "$ls\config.json"); 'vieux'|Set-Content "$ls\valeurs.json"
Lance "$c\InstallationPC.ps1"; $p=Parametres; Clique $p 'Reset complet'; $l=Attend 'Continuer' 20; ImageF $l 'choix-depart'
Verif 'rien coche : Continuer bloque' (-not [B]::IsWindowEnabled((Bouton $l 'Continuer')))
Clique $l 'Tous les utilisateurs'; ImageF $l 'choix-tous'; Verif 'tous : Continuer possible' ([B]::IsWindowEnabled((Bouton $l 'Continuer'))); Clique $l 'Tous les utilisateurs'; Verif 'tous decoches : bloque' (-not [B]::IsWindowEnabled((Bouton $l 'Continuer')))
Coche $l 'simple'; ImageF $l 'choix-un'; Verif 'un seul : possible' ([B]::IsWindowEnabled((Bouton $l 'Continuer'))); Clique $l 'Continuer'
$m=Attend "J'ai compris les conséquences" 20; ImageF $m 'avertissement-utilisateurs'; Verif 'avertissement : seulement simple' ((Texte $m) -match '- simple' -and (Texte $m) -notmatch [regex]::Escape($env:USERNAME)); Clique $m "J'ai compris les conséquences"; Clique $m 'Reset complet'; $m=Attend 'OK' 20; ImageF $m 'utilisateurs-fait'; Clique $m 'OK'
$k=Get-Item HKLM:\SOFTWARE\InstallationPC\Resets; Verif 'registre : simple seulement' (($k.GetValueNames() -join ',') -eq $sid); Verif 'programme intact' (Etat); Ferme
PosteSimple; Verif 'simple : avancement efface a l ouverture' ((Test-Path "$ls\config.json") -and -not (Test-Path "$ls\valeurs.json")); 'neuf'|Set-Content "$ls\valeurs.json"; PosteSimple; Verif 'simple : une seule fois' (Test-Path "$ls\valeurs.json"); Verif 'autre compte garde' (Test-Path "$lu\valeurs.json")
# 4c. Reset par l'utilisateur, avec la roue dentee
Start-Process powershell "-NoProfile -ExecutionPolicy Bypass -STA -File $c\InstallationPC.ps1 -Relaunched -Utilisateur -SansMiseAJour"
function Grande { for($k=0;$k -lt 60;$k++){ $x=[IntPtr]::Zero; while(($x=[W]::FindWindowExW(0,$x,[NullString]::Value,'Configurer mon poste')) -ne 0){ $r=New-Object B+R; [void][B]::GetWindowRect($x,[ref]$r); if([B]::IsWindowVisible($x) -and $r.Rr-$r.L -gt 700){ return $x } }; Start-Sleep -m 500 }; [IntPtr]::Zero }
$h=Grande; Start-Sleep 4; ImageF $h 'poste'; $b=$A::FromHandle($h).FindFirst('Descendants',(New-Object Windows.Automation.PropertyCondition $A::NameProperty,'Paramètres')); Verif 'roue dentee' ($null -ne $b); $b.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
$m=Attend 'Reset complet' 20; ImageF $m 'poste-parametres'; Clique $m 'Reset complet'; $q=Attend 'Oui' 15; ImageF $q 'poste-confirmer'; Clique $q 'Non'; Verif 'non : avancement garde' (Test-Path "$lu\valeurs.json"); $id=@(Processus)[0].ProcessId; Clique $m 'Reset complet'; $q=Attend 'Oui' 15; Clique $q 'Oui'; Start-Sleep 12; $h2=Grande; Verif 'avancement efface et fenetre rouverte' ($h2 -ne 0 -and -not (Test-Path "$lu\valeurs.json") -and (Test-Path "$lu\config.json") -and @(Processus).Count -eq 1 -and @(Processus)[0].ProcessId -ne $id); Verif 'pas de reste' (@(Get-ChildItem "$env:LOCALAPPDATA\InstallationPC").Count -eq 1); Ferme
# 5. Depot injoignable : continuer quand meme
Ferme; Lance "$c\InstallationPC.ps1"; $p=Parametres; Stop-Process -Id $srv.Id -Force; Choisit $p 'InstallationPC','Tous les utilisateurs'; $m=Attend 'Oui' 40; Verif 'depot absent : question' ((Texte $m) -match 'Continuer le reset'); Clique $m 'Oui'; $m=Attend "J'ai compris les conséquences" 30; ImageF $m 'avertissement-tout'; Clique $m "J'ai compris les conséquences"; Clique $m 'Reset complet'; $f=Attend 'Installer dans ce dossier' 60; Verif 'depot absent : reset fait' ($f -ne 0 -and -not (Test-Path $dn)); Clique $f 'Annuler'; Start-Sleep 3; Verif 'annuler : ferme, rien installe' (-not (Processus) -and -not (Test-Path $dn))
$k=Get-Item HKLM:\SOFTWARE\InstallationPC\Resets; Verif 'tous les comptes notes apres le reset complet' (($k.GetValueNames() -contains $sid) -and ($k.GetValueNames() -contains $moi)); Verif 'dossiers des profils pas touches' ((Test-Path "$ls\valeurs.json") -and (Test-Path "$lu\config.json"))
"$script:echecs echec(s)"
