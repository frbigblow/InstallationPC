. $PSScriptRoot\outils.ps1
# 070-signature avec le generateur : page dans Edge, signature d'Outlook classique. CAS : page, exemple (page du depot), office
$c='C:\sources\InstallationPC'; $dn='C:\donnees'; [void](mkdir $c,$dn -Force); Copy-Item InstallationPCData $c -Recurse -Force
$env:IPC_RACINE=$c; $env:IPC_DONNEES=$dn; $env:IPC_RESSOURCES="$c\InstallationPCData"; $env:IPC_PHASE='5'; $env:IPC_ETAPE='070-signature'; $env:IPC_MODE='travail'
$f="$c\InstallationPCData\scripts\utilisateur\070-signature.ps1"; $sig="$env:APPDATA\Microsoft\Signatures"; $gen="$c\InstallationPCData\signature"
$e='HKLM:\SOFTWARE\Policies\Microsoft\Edge'; [void](New-Item $e -Force); Set-ItemProperty $e HideFirstRunExperience 1 -Type DWord
$ap='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\OUTLOOK.EXE'; $of='HKCU:\Software\Microsoft\Office\16.0'
Get-Process WWAHost,CloudExperienceHost*,UserOOBEBroker -EA 0|Stop-Process -Force
function Valeurs($o,$s){ [IO.File]::WriteAllText("$dn\valeurs.json",(@{Outlook=$o;Societe=$s}|ConvertTo-Json)) }
function Adresse { for($i=0;$i -lt 40;$i++){ $m=Get-CimInstance Win32_Process|?{$_.CommandLine -match '(http://127\.0\.0\.1:\d+/[0-9a-f]{32}/)'}|select -First 1; if($m){ [void]($m.CommandLine -match '(http://127\.0\.0\.1:\d+/[0-9a-f]{32}/)'); return $matches[1] }; Start-Sleep -m 500 } }
function Neuf { Get-Process msedge,OUTLOOK -EA 0|Stop-Process -Force -EA 0; Start-Sleep 1 }
Add-Type 'using System; using System.Collections.Generic; using System.Runtime.InteropServices; public static class V { delegate bool D(IntPtr h, IntPtr l); [DllImport("user32.dll")] static extern bool EnumWindows(D d, IntPtr l); [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h); [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint p); public static List<IntPtr> Toutes(){ var r=new List<IntPtr>(); EnumWindows((h,l)=>{ if(IsWindowVisible(h)) r.Add(h); return true; }, IntPtr.Zero); return r; } }'
Add-Type 'using System; using System.Runtime.InteropServices; public static class S { public struct R{public int L,T,Rr,B;} [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r); [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f); }'
function ImageF($h,$nom){ $r=New-Object S+R; [void][S]::GetWindowRect($h,[ref]$r); $b=New-Object Drawing.Bitmap ($r.Rr-$r.L),($r.B-$r.T); $g=[Drawing.Graphics]::FromImage($b); $dc=$g.GetHdc(); [void][S]::PrintWindow($h,$dc,2); $g.ReleaseHdc($dc); $m=New-Object IO.MemoryStream; $b.Save($m,'Png'); Write-Host "IMG $nom $([Convert]::ToBase64String($m.ToArray()))" }
function Page($url,$act,$soc,$k){ $env:NODE_PATH=(npm root -g); $r=(& node $PSScriptRoot\page.js $url $act $soc $k 2>&1|Out-String); Write-Host $r; $r }
[void](mkdir $gen -Force); Copy-Item $PSScriptRoot\generateur-signature.html $gen
npm i -g playwright-core 2>&1|select -Last 1
if($env:CAS -match 'page|exemple'){
Remove-Item $gen\generateur-signature.html; Valeurs $null 'Societe C'; Neuf; $r=Lancer 'exemple' $f 'travail' 'Ma signature' { param($h) $u=Adresse; $script:p=Page $u 'copier' '-' 0; Copy-Item page.png $dn; [void](Clic $h "J'ai termine") }
Write-Host "IMG exemple $([Convert]::ToBase64String([IO.File]::ReadAllBytes("$dn\page.png")))"; $r.Texte; Verif 'page d''exemple, sans la vraie' ($r.Code -eq 0 -and $r.Texte -match 'exemple.html' -and $p -match 'SOCIETE Soci.+ C BOUTONS' -and $p -match 'ERREURS \[\]')
Verif 'reglages lus : 4 modeles, mode sobre, pas d''avis' ($p -match 'MODELES 4 SOBRE true AVIS \r?\n')
if($env:CAS -eq 'exemple'){
$cj="$gen\generateur-signature-exemple-config.js"; $orig=[IO.File]::ReadAllText($cj); $mod=$orig -replace '("societe-c":.*?"modeles": )\[[^\]]*\]','$1[2]' -replace '"modeSobre": \{.*?\}','"modeSobre": false' -replace '("societe-c": +\{ "nom": )"[^"]*"','$1"Societe </script> é"'; [IO.File]::WriteAllText($cj,$mod,(New-Object Text.UTF8Encoding $true))
Neuf; $r=Lancer 'verrou' $f 'travail' 'Ma signature' { param($h) $script:p=Page (Adresse) 'copier' '-' 0; [void](Clic $h "J'ai termine") }; Verif 'modele verrouille par le fichier' ($r.Code -eq 0 -and $p -match 'MODELES 1 SOBRE false AVIS \r?\n' -and $p -match 'SOCIETE Societe </script>' -and $p -match 'ERREURS \[\]')
[IO.File]::WriteAllText($cj,($orig -replace '("modeSobre": \{.*?\}),','$1')); Neuf; $r=Lancer 'casse' $f 'travail' 'Ma signature' { param($h) $script:p=Page (Adresse) 'copier' '-' 0; [void](Clic $h "J'ai termine") }; Verif 'fichier casse : avis' ($p -match 'MODELES 4 SOBRE true AVIS .*erreur')
Remove-Item $cj; Neuf; $r=Lancer 'absent' $f 'travail' 'Ma signature' { param($h) $script:p=Page (Adresse) 'copier' '-' 0; [void](Clic $h "J'ai termine") }; $r.Texte; Verif 'fichier absent : avis' ($r.Texte -match 'pas lus' -and $p -match 'MODELES 4 SOBRE true AVIS Le fichier')
# meme chose depuis un serveur web
[IO.File]::WriteAllText($cj,$mod); $s=Start-Process python "-m http.server 8123 --bind 127.0.0.1 -d `"$gen`"" -PassThru -WindowStyle Hidden; for($i=0;$i -lt 60;$i++){ try{ [void](Invoke-WebRequest http://127.0.0.1:8123/ -UseBasicParsing -TimeoutSec 2); break }catch{ Start-Sleep -m 500 } }; $rj="$c\reglages.json"; '{"Signature":{"Url":"http://127.0.0.1:8123/generateur-signature-exemple.html"}}'|Set-Content $rj
Neuf; $r=Lancer 'web' $f 'travail' 'Ma signature' { param($h) $script:p=Page (Adresse) 'copier' '-' 0; [void](Clic $h "J'ai termine") }; $r.Texte; Verif 'page et reglages sur un serveur web' ($r.Texte -match 'lu a l.adresse' -and $p -match 'MODELES 1 SOBRE false AVIS \r?\n'); Stop-Process $s; Remove-Item $rj
}
if($env:CAS -eq 'exemple'){ "$echecs echec(s)"; exit $echecs }
Remove-Item $gen\*.html; Valeurs $null 'Holding'; Neuf; $r=Lancer 'sans-generateur' $f 'travail' $null $null; Verif 'sans generateur : comme avant' ($r.Code -eq 0 -and $r.Texte -match 'Page de signature ouverte'); Get-Process msedge -EA 0|Stop-Process -Force -EA 0
Copy-Item $PSScriptRoot\generateur-signature.html $gen
Neuf; $r=Lancer 'rien-fait' $f 'travail' 'Ma signature' { param($h) ImageF $h 'fenetre-sans-classique'; $u=Adresse; $script:p=Page $u 'copier' '-' 0; $u2=$u -replace '[0-9a-f]{32}',('0'*32); try{ Invoke-WebRequest $u2 -UseBasicParsing; $script:mauvais=$false }catch{ $script:mauvais=$_.Exception.Response.StatusCode -eq 'NotFound' }
 try{ Invoke-WebRequest "${u}signature" -Method Post -Body '{}' -UseBasicParsing; $script:origine=$false }catch{ $script:origine=$_.Exception.Response.StatusCode -eq 'NotFound' }; [void](Clic $h "J'ai termine") }
Verif 'sans Outlook classique : pas de bouton Ajouter' ($p -match 'BOUTONS 0' -and $p -match 'ERREURS \[\]'); Verif 'societe choisie d''avance' ($p -match 'SOCIETE Groupe Exemple'); Verif 'copie signalee' ($r.Code -eq 0 -and $r.Texte -match 'copiee par'); Verif 'mauvais jeton refuse' $mauvais; Verif 'autre origine refusee' $origine
Neuf; $r=Lancer 'fermee' $f 'travail' 'Ma signature' { param($h) [void](Clic $h "J'ai termine") }; Verif 'rien fait : avertissement' ($r.Code -eq 101)
# faux Outlook classique et faux profil
Add-Type -TypeDefinition 'class P{static void Main(){System.Threading.Thread.Sleep(20000);}}' -OutputAssembly $dn\OUTLOOK.EXE -OutputType WindowsApplication
[void](New-Item $ap -Force); Set-Item $ap "$dn\OUTLOOK.EXE"; Valeurs 'classique' 'Societe A'
Valeurs 'store' 'Societe A'; Neuf; $r=Lancer 'autre-outlook' $f 'travail' 'Ma signature' { param($h) $script:p3=Page (Adresse) 'copier' '-' 0; [void](Clic $h "J'ai termine") }; Verif 'autre Outlook choisi : pas de bouton Ajouter' ($p3 -match 'BOUTONS 0' -and $r.Texte -match 'copiee par'); Valeurs 'store' 'Societe A'; Neuf; $r=Lancer 'force' $f 'travail' 'Ma signature' { param($h) $script:p4=Page (Adresse) 'forcer' '-' 0; [void](Clic $h "J'ai termine") }; $r.Texte; Verif 'case cochee : ajoutee, Outlook classique ouvert' ($p4 -match 'BOUTONS 0' -and $p4 -match 'FORCE 4' -and $r.Code -eq 0 -and $r.Texte -match 'Outlook ouvert \(classique\)' -and (Get-ChildItem $sig -Filter 'Soci*.htm')); Remove-Item "$sig\*" -Recurse
Valeurs 'classique' 'Societe A'
Neuf; $r=Lancer 'sans-compte' $f 'travail' 'Ma signature' { param($h) $script:p=Page (Adresse) 'ajouter' '-' 0; [void](Clic $h "J'ai termine") }
Verif 'sans compte : creee, pas par defaut' ($p -match 'BOUTONS 4' -and $p -match 'SOCIETE Soci' -and $p -match 'pas encore de compte' -and $r.Code -eq 0 -and $r.Texte -match 'Outlook ouvert \(classique\)')
$htm=[IO.File]::ReadAllText((Get-ChildItem $sig -Filter 'Soci*.htm').FullName); Verif 'accents dans le nom et le texte' ($htm -match 'Zo&#233;' -and $htm -notmatch '[^\x00-\x7f]')
$cp="$of\Outlook\Profiles\Outlook\9375CFF0413111d3B88A00104B2A6676"; foreach($x in 1..3){ [void](New-Item "$cp\0000000$x" -Force) }; Set-ItemProperty "$of\Outlook" DefaultProfile 'Outlook'
Set-ItemProperty "$cp\00000001" 'Account Name' 'Outlook Address Book'; Set-ItemProperty "$cp\00000002" 'Account Name' 'zoe@exemple.fr'; Set-ItemProperty "$cp\00000003" 'Account Name' 'autre@exemple.fr'
[IO.File]::WriteAllText("$sig\Groupe Exemple.htm",'<html>faite a la main</html>')
Neuf; $r=Lancer 'defaut' $f 'travail' 'Ma signature' { param($h) $u=Adresse; $script:p=Page $u 'ajouter' 'Groupe Exemple' 0; Copy-Item page.png $dn; ImageF $h 'fenetre-ajoutee'; $script:p2=Page $u 'ajouter' 'Groupe Exemple' 1; [void](Clic $h "J'ai termine") }
Write-Host "IMG page $([Convert]::ToBase64String([IO.File]::ReadAllBytes("$dn\page.png")))"
Get-ChildItem $sig -Recurse|%{"$($_.FullName) $($_.Length)"}
$n='Groupe Exemple (generateur)'; $v=Get-ItemProperty "$cp\00000002"; $v|Out-String
Verif 'par defaut sur le bon compte' ($v.'New Signature' -ceq $n -and $v.'Reply-Forward Signature' -ceq $n -and -not (Get-ItemProperty "$cp\00000003").'New Signature' -and -not (Get-ItemProperty "$cp\00000001").'New Signature')
Verif 'signatures en ligne coupees' ((Get-ItemProperty "$of\Outlook\Setup").DisableRoamingSignatures -eq 1); Verif 'signature a la main gardee' ([IO.File]::ReadAllText("$sig\Groupe Exemple.htm") -match 'faite a la main')
$htm=[IO.File]::ReadAllText("$sig\$n.htm"); $im=[regex]::Matches($htm,'src="([^"]+)"')|%{[Uri]::UnescapeDataString($_.Groups[1].Value)}; $im; Verif 'images presentes' ($im.Count -ge 4 -and -not ($im|?{-not (Test-Path "$sig\$_")}) -and $htm -notmatch 'data:')
$g=Get-ChildItem "$sig\${n}_files" -Filter *.gif; $ig=[Drawing.Image]::FromFile($g.FullName); Verif 'GIF anime' ($ig.GetFrameCount([Drawing.Imaging.FrameDimension]::Time) -eq 14); $ig.Dispose(); Verif 'une seule signature apres 2 ajouts' (@(Get-ChildItem $sig -Filter 'Groupe*generateur*.htm').Count -eq 1)
$env:IPC_AUTO='30'; $m=[Diagnostics.Stopwatch]::StartNew(); Neuf; $r=Lancer 'auto' $f 'travail' 'Ma signature' { param($h) $script:p=Page (Adresse) 'ajouter' '-' 3 }; Verif 'mode automatique : se ferme seule' ($r.Code -eq 0 -and $m.Elapsed.TotalSeconds -gt 55); $env:IPC_AUTO=''
Verif 'compte du PC : rien de prerempli' ($p -match 'PREREMPLI \["","","","","","","1 rue de l.Exemple"')
# un domaine qui ne repond pas, puis une fiche posee dans la copie de test du script (pas de domaine ici)
$env:USERDOMAIN='EXEMPLE'; Neuf; $m=[Diagnostics.Stopwatch]::StartNew(); $r=Lancer 'domaine-absent' $f 'travail' 'Ma signature' { param($h) $script:p=Page (Adresse) 'copier' '-' 0; [void](Clic $h "J'ai termine") }; $r.Texte; Verif 'domaine absent : page vide, etape reussie' ($r.Code -eq 0 -and $r.Texte -match 'pas preremplie' -and $p -match 'PREREMPLI \["","","","","","","1 rue de l.Exemple"')
$z=[IO.File]::ReadAllText($f); $z2=$z.Replace('$fiche = [ADSI]"LDAP://<SID=$([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)>"','$fiche = @{Properties=@{givenName=@{Value="Ren"+[char]233};sn=@{Value="O''Test</script>"};title=@{Value="Achats"};mail=@{Value="rene@exemple.fr"};mobile=@{Value="06 00 00 00 01"};streetAddress=@{Value="2 rue du Site`r`nBat B"};postalCode=@{Value="11111"};l=@{Value="Autreville"};co=@{Value="France"}}}'); $z2=$z2.Replace('$fiche.psbase.RefreshCache()',''); if($z2 -eq $z){'REMPLACEMENT RATE'}; [IO.File]::WriteAllText($f,$z2,(New-Object Text.UTF8Encoding $true))
Neuf; $r=Lancer 'fiche' $f 'travail' 'Ma signature' { param($h) $script:p=Page (Adresse) 'copier' '-' 0; [void](Clic $h "J'ai termine") }; $r.Texte; Verif 'fiche AD dans la page' ($r.Code -eq 0 -and $p -match "O'Test</script>`",`"Achats`",`"rene@exemple.fr`",`"`",`"06 00 00 00 01`",`"2 rue du Site, Bat B`",`"11111 Autreville \(FRANCE\)" -and $p -match 'ERREURS \[\]')
}
if($env:CAS -eq 'office'){
$x="$env:TEMP\o.xml"; '<Configuration><Add OfficeClientEdition="64" Channel="Current"><Product ID="O365BusinessRetail"><Language ID="fr-fr"/><ExcludeApp ID="OutlookForWindows"/><ExcludeApp ID="PowerPoint"/><ExcludeApp ID="Excel"/><ExcludeApp ID="OneNote"/><ExcludeApp ID="Lync"/><ExcludeApp ID="Access"/><ExcludeApp ID="Publisher"/><ExcludeApp ID="OneDrive"/><ExcludeApp ID="Teams"/></Product></Add><Display Level="None" AcceptEULA="TRUE"/></Configuration>'|Set-Content $x
$ProgressPreference='SilentlyContinue'; Invoke-WebRequest https://officecdn.microsoft.com/pr/wsus/setup.exe -OutFile $env:TEMP\odt.exe -UseBasicParsing; $q=Start-Process $env:TEMP\odt.exe "/configure `"$x`"" -PassThru -Wait; "office $($q.ExitCode)"
Verif 'vrai Outlook installe' (Test-Path (Get-ItemProperty $ap).'(default)'.Trim('"')); Valeurs 'classique' 'Holding'
Neuf; $r=Lancer 'office' $f 'travail' 'Ma signature' { param($h) $u=Adresse; $script:p=Page $u 'ajouter' '-' 0; $script:p=Page $u 'ajouter' $([string][char]83+"oci$([char]233)t$([char]233) A") 1; [void](Clic $h "J'ai termine") }
Get-ChildItem $sig -Recurse|%{"$($_.FullName) $($_.Length)"}
# meme moteur qu'Outlook classique : Word ouvre la signature
try{ $w=New-Object -ComObject Word.Application; $w.DisplayAlerts=0; foreach($h in @(Get-ChildItem $sig -Filter *.htm)+@(Get-ChildItem $PSScriptRoot\word -Filter *.htm)){ $d=$w.Documents.Open($h.FullName,$false,$true); "$($h.Name) images $($d.InlineShapes.Count) : $(@($d.InlineShapes|%{"$($_.Type) $([int]$_.Width)x$([int]$_.Height)"}) -join ', ')"; $pdf="$dn\$($h.BaseName -replace '\W','').pdf"; $d.ExportAsFixedFormat($pdf,17); $d.Close($false); Write-Host "IMG $($h.BaseName -replace '\W','').pdf $([Convert]::ToBase64String([IO.File]::ReadAllBytes($pdf)))" }; $w.Quit() }catch{ "WORD $($_.Exception.Message)" }
# vrai Outlook, profil sans compte : nouveau message, signature par defaut
$o=(Get-ItemProperty $ap).'(default)'.Trim('"'); $p=Start-Process $o '/PIM essai' -PassThru; Start-Sleep 35; Get-Process StartMenuExperienceHost,WindowsTerminal,wsl -EA 0|Stop-Process -Force -EA 0; Image 'outlook-1'
try{ $ol=[Runtime.InteropServices.Marshal]::GetActiveObject('Outlook.Application') }catch{ "ACTIF $($_.Exception.Message)"; try{ $ol=New-Object -ComObject Outlook.Application }catch{ "COM $($_.Exception.Message)" } }
if($ol){ $m=$ol.CreateItem(0); $m.Display(); Start-Sleep 5; try{ $i=$m.GetInspector; $i.CommandBars.GetEnabledMso('SignatureInsertMenu'); $doc=$i.WordEditor; "AVANT images $($doc.InlineShapes.Count)"; $h=(Get-ChildItem $sig -Filter 'Groupe*.htm').FullName; $doc.Range(0,0).InsertFile($h); "APRES images $($doc.InlineShapes.Count)" }catch{ "MAIL $($_.Exception.Message)" }; Start-Sleep 3; Get-Process StartMenuExperienceHost,WindowsTerminal,wsl -EA 0|Stop-Process -Force -EA 0; Image 'outlook-mail' }
Get-ChildItem "$of\Outlook\Profiles" -Recurse -EA 0|?{$_.GetValue('Account Name')}|%{"$($_.Name) = $($_.GetValue('Account Name'))"}
}
if($env:CAS -eq 'coller'){
# vrai collage : bouton Copier dans Edge, puis Word (l'editeur de signature d'Outlook classique est Word) et la fenetre des signatures d'Outlook
$x="$env:TEMP\o.xml"; '<Configuration><Add OfficeClientEdition="64" Channel="Current"><Product ID="O365BusinessRetail"><Language ID="fr-fr"/><ExcludeApp ID="OutlookForWindows"/><ExcludeApp ID="PowerPoint"/><ExcludeApp ID="Excel"/><ExcludeApp ID="OneNote"/><ExcludeApp ID="Lync"/><ExcludeApp ID="Access"/><ExcludeApp ID="Publisher"/><ExcludeApp ID="OneDrive"/><ExcludeApp ID="Teams"/></Product></Add><Display Level="None" AcceptEULA="TRUE"/></Configuration>'|Set-Content $x
$ProgressPreference='SilentlyContinue'; Invoke-WebRequest https://officecdn.microsoft.com/pr/wsus/setup.exe -OutFile $env:TEMP\odt.exe -UseBasicParsing; $q=Start-Process $env:TEMP\odt.exe "/configure `"$x`"" -PassThru -Wait; "office $($q.ExitCode)"
$env:VISIBLE='1'; $u='file:///'+"$gen\generateur-signature.html".Replace('\','/')
try{ $w=New-Object -ComObject Word.Application; $w.DisplayAlerts=0
$w.Quit() }catch{ "WORD $($_.Exception.Message)" }
$o=(Get-ItemProperty $ap).'(default)'.Trim('"'); $p=Start-Process $o '/PIM essai' -PassThru; Start-Sleep 30
try{ $ol=[Runtime.InteropServices.Marshal]::GetActiveObject('Outlook.Application') }catch{ try{ $ol=New-Object -ComObject Outlook.Application }catch{ "COM $($_.Exception.Message)" } }
if($ol){ $m=$ol.CreateItem(0); $m.Display(); Start-Sleep 5
foreach($k in 0,2){ Page $u 'copier' '-' $k|Out-Null; $m=$ol.CreateItem(0); $m.BodyFormat=2; $m.Display(); Start-Sleep 3; try{ $d=$m.GetInspector.WordEditor; $d.Content.Paste(); Start-Sleep 2; "COLLE mail $k images $($d.InlineShapes.Count) ; espace apres $(@($d.Paragraphs|%{"$($_.SpaceAfter)/$($_.LineSpacing)"}|select -Unique) -join ' ')"; $pdf="$dn\mail$k.pdf"; $d.ExportAsFixedFormat($pdf,17); Write-Host "IMG mail$k.pdf $([Convert]::ToBase64String([IO.File]::ReadAllBytes($pdf)))" }catch{ "MAIL $($_.Exception.Message)" } }
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes; $vrai=[Windows.Automation.Condition]::TrueCondition
$j=Start-Job { $o=[Runtime.InteropServices.Marshal]::GetActiveObject('Outlook.Application'); $o.ActiveInspector().CommandBars.ExecuteMso('SignaturesStationeryDialog') }; Start-Sleep 10
foreach($h in [V]::Toutes()){ $i0=0; [void][V]::GetWindowThreadProcessId($h,[ref]$i0); if((Get-Process -Id $i0 -EA 0).Name -eq 'OUTLOOK'){ $e=[Windows.Automation.AutomationElement]::FromHandle($h); "FEN '$($e.Current.Name)' $($e.Current.ClassName)"; if($e.Current.Name -match '^Signature'){ "LIBELLES "+(@($e.FindAll('Descendants',$vrai)|%{$_.Current.Name}|?{$_}|select -Unique) -join ' ; '); ImageF $h 'dialogue' } } }; Receive-Job $j -EA 0; Image 'options' } }
"$echecs echec(s)"; exit $echecs
