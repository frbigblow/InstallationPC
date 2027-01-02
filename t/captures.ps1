# Captures pour f et pour le mail : 9 societes et 13 etapes, noms neutres. Les vrais noms et logos sont poses ensuite, hors de GitHub (captures-vrais-noms.py)
. $PSScriptRoot\outils.ps1
Add-Type 'using System; using System.Runtime.InteropServices; public static class S { public struct R{public int L,T,Rr,B;} [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r); [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y); [DllImport("user32.dll")] public static extern void mouse_event(uint f,int x,int y,int d,int e); [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr h); [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int l, int t, uint f); }'
function Attendre($t,$s=40){ for($k=0;$k -lt $s*5;$k++){ $h=[IntPtr]::Zero; while(($h=[W]::FindWindowExW(0,$h,[NullString]::Value,$t)) -ne 0){ $c0=New-Object Text.StringBuilder 200; [void][W]::GetClassNameW($h,$c0,200); if("$c0" -like 'WindowsForms*'){ return $h } }; Start-Sleep -m 200 }; [IntPtr]::Zero }
Add-Type 'using System; using System.Runtime.InteropServices; public static class B { [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f); [DllImport("user32.dll")] public static extern IntPtr SendMessageW(IntPtr h, uint m, IntPtr w, IntPtr l); [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, System.Text.StringBuilder s, int n); }'
function ImageF($h,$nom){ $r=New-Object S+R; [void][S]::GetWindowRect($h,[ref]$r); $b=New-Object Drawing.Bitmap ($r.Rr-$r.L),($r.B-$r.T); $g=[Drawing.Graphics]::FromImage($b); $dc=$g.GetHdc(); [void][B]::PrintWindow($h,$dc,2); $g.ReleaseHdc($dc); $m=New-Object IO.MemoryStream; $b.Save($m,'Png'); Write-Host "IMG $nom $([Convert]::ToBase64String($m.ToArray()))" }
function Appui($b){ if($b -eq 0){'ECHEC bouton introuvable'|Write-Host}; [void][W]::PostMessageW($b,0xF5,0,0); Start-Sleep 1 }
function Devant($h){ [void][S]::SetWindowPos($h,[IntPtr](-1),0,0,0,0,3) }
function Bouton($h,$t){ [W]::FindWindowExW($h,0,[NullString]::Value,$t) }
function Elt($nom){ [Windows.Automation.AutomationElement]::FromHandle($script:h).FindFirst('Descendants',(New-Object Windows.Automation.PropertyCondition ([Windows.Automation.AutomationElement]::NameProperty),$nom)) }
function Voir($nom,$s=12){ for($k=0;$k -lt $s*4;$k++){ if(Elt $nom){ return $true }; Start-Sleep -m 250 }; $false }
function Presser($nom){ if(-not (Voir $nom)){ Write-Host "ECHEC bouton absent : $nom"; $script:echecs++; return }; $x=[Windows.Automation.AutomationElement]::FromHandle($script:h).FindAll('Descendants',(New-Object Windows.Automation.PropertyCondition ([Windows.Automation.AutomationElement]::NameProperty),$nom))|?{$_.Current.ControlType.ProgrammaticName -eq 'ControlType.Button'}|select -First 1; $x.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep 1 }
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Z {
 [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] public struct DM { [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string n; public short sv,dv,size,extra; public int fields,px,py,orient,fix; public short color,duplex,yres,tt,collate; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string form; public short log; public int bpp,w,h,flags,freq,a,b,c,d,e,f,g,i; }
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern bool EnumDisplaySettingsW(string d,int m,ref DM x);
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int ChangeDisplaySettingsW(ref DM x,int f);
 public static string Ecran(int w,int h){ DM x=new DM(); x.size=(short)Marshal.SizeOf(typeof(DM)); EnumDisplaySettingsW(null,-1,ref x); string a=x.w+"x"+x.h; x.w=w;x.h=h;x.fields=0x180000; return a+" -> "+ChangeDisplaySettingsW(ref x,0); }
 [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint f,out uint p,out uint m);
 [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint f,ref uint p,byte[] pa,ref uint m,byte[] ma,IntPtr z);
 [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(byte[] b);
 [DllImport("user32.dll")] static extern int DisplayConfigSetDeviceInfo(byte[] b);
 public static string Zoom(int pct){ uint p,m; GetDisplayConfigBufferSizes(2,out p,out m); byte[] pa=new byte[72*p], ma=new byte[64*m]; int r=QueryDisplayConfig(2,ref p,pa,ref m,ma,IntPtr.Zero); if(r!=0||p==0) return "query "+r+" chemins "+p;
  byte[] g=new byte[32]; BitConverter.GetBytes(-3).CopyTo(g,0); BitConverter.GetBytes(32).CopyTo(g,4); Array.Copy(pa,0,g,8,12); r=DisplayConfigGetDeviceInfo(g); if(r!=0) return "get "+r;
  int min=BitConverter.ToInt32(g,20),cur=BitConverter.ToInt32(g,24),max=BitConverter.ToInt32(g,28); int[] v={100,125,150,175,200,225,250,300,350}; int rec=-min; int but=Array.IndexOf(v,pct)-rec;
  byte[] s=new byte[24]; BitConverter.GetBytes(-4).CopyTo(s,0); BitConverter.GetBytes(24).CopyTo(s,4); Array.Copy(pa,0,s,8,12); BitConverter.GetBytes(but).CopyTo(s,20); r=DisplayConfigSetDeviceInfo(s); return "min "+min+" cur "+cur+" max "+max+" but "+but+" -> "+r; }
 [DllImport("user32.dll")] public static extern int GetDpiForWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
 [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
}
"@
$zoom=[int]('0'+($env:ZOOM -replace '\D')); if($zoom){ $l,$ha=$env:ECRAN -split 'x'
"ecran : $([Z]::Ecran($l,$ha))"; Start-Sleep 2; "zoom : $([Z]::Zoom($zoom))"; Start-Sleep 3; [void][Z]::SetThreadDpiAwarenessContext([IntPtr](-4)) }
$c='C:\sources\InstallationPC'; [void](mkdir $c -Force); Copy-Item InstallationPCData,InstallationPC.ps1 $c -Recurse
$rj="$c\InstallationPCData\scripts\reglages.json"; $j=[IO.File]::ReadAllText($rj)|ConvertFrom-Json; $l0=@($j.Societes.Liste)
$b=New-Object Drawing.Bitmap 350,168; [Drawing.Graphics]::FromImage($b).Clear([Drawing.Color]::White); $b.Save("$c\InstallationPCData\icones\societes\plaque.png"); $k=0
$j.Societes.Liste=@(foreach($d in 'pièces voiture','fonctions support','poids lourds','outillage de garage','pièces voiture','pièces voiture','pièces et industrie','logistique','pièces et industrie'){ $k++; [pscustomobject]@{Nom="Societe $k";Description=$d;FondEcran='camion.jpg';Icone='plaque';Signature=''} })
[IO.File]::WriteAllText($rj,($j|ConvertTo-Json -Depth 9),(New-Object Text.UTF8Encoding $false))
$u="$c\InstallationPCData\scripts\utilisateur"; $m=[IO.File]::ReadAllText("$u\070-signature.ps1")
foreach($e in @('065-un','Etape un'),@('090-deux','Etape deux')){ [IO.File]::WriteAllText("$u\$($e[0]).ps1",($m -replace '(?m)^# Nom .*$',"# Nom         : $($e[1])`r" -replace '(?m)^# Groupe .*$',"# Groupe      : Mon travail`r" -replace '(?m)^# Image .*$',"# Image       : defaut`r"),(New-Object Text.UTF8Encoding $true)) }
foreach($n in 'AppsUseLightTheme','SystemUsesLightTheme'){ Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' $n 1 -Type DWord }
function Prendre($nom){ [void][S]::SetCursorPos(2,2); Start-Sleep -m 800; ImageF $h $nom; $r=New-Object S+R; [void][S]::GetWindowRect($h,[ref]$r)
 $ty=[Windows.Automation.AutomationElement]::ControlTypeProperty; foreach($bt in [Windows.Automation.AutomationElement]::FromHandle($h).FindAll('Descendants',(New-Object Windows.Automation.PropertyCondition $ty,([Windows.Automation.ControlType]::Button)))){
  foreach($x in @($bt)+@($bt.FindAll('Descendants',[Windows.Automation.Condition]::TrueCondition))){ $q=$x.Current.BoundingRectangle; if($q.Width -gt 0){ "RECT|$nom|$($bt.Current.Name)|$($x.Current.ControlType.ProgrammaticName -replace '.*\.')|$($x.Current.Name)|$([int]($q.X-$r.L))|$([int]($q.Y-$r.T))|$([int]$q.Width)|$([int]$q.Height)" } } } }
$ps="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"; $p=Start-Process $ps "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -STA -File `"$c\InstallationPC.ps1`" -Relaunched -Utilisateur -SansMiseAJour" -PassThru
$h=Attendre 'Configurer mon poste' 60; Verif 'societes' (Voir 'Societe 9' 40); Devant $h
Prendre 'societes-clair'; Presser 'Passer en sombre'; Prendre 'societes-sombre'; Presser 'Passer en clair'
Presser 'Societe 1'; Verif 'tuiles' (Voir 'Me guider'); Verif 'sans Tout lancer' (-not (Elt 'Tout lancer')); Prendre 'tuiles-clair'; Presser 'Passer en sombre'; Prendre 'tuiles-sombre'; Presser 'Passer en clair'
Presser 'Me guider'; Verif 'guide' (Voir 'Voir tout'); Presser "Fond d'écran"; Prendre 'guide-clair'; Presser 'Passer en sombre'; Prendre 'guide-sombre'
"$echecs echec(s)"; exit $echecs
