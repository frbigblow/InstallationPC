Add-Type -AssemblyName System.Security, System.Windows.Forms, System.Drawing, UIAutomationClient, UIAutomationTypes
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class W {
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowW(string c, string t);
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowExW(IntPtr p, IntPtr a, string c, string t);
 [DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr h, uint m, IntPtr w, IntPtr l);
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessageW(IntPtr h, uint m, IntPtr w, string l);
 [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, System.Text.StringBuilder s, int n);
}
'@
$script:echecs=0
function Verif($nom,$ok){ if($ok){"OK    $nom"}else{"ECHEC $nom";$script:echecs++} }
function Image($nom){ $e=[Windows.Forms.Screen]::PrimaryScreen.Bounds; $b=New-Object Drawing.Bitmap $e.Width,$e.Height; [Drawing.Graphics]::FromImage($b).CopyFromScreen(0,0,0,0,$b.Size); $m=New-Object IO.MemoryStream; $b.Save($m,'Png'); Write-Host "IMG $nom $([Convert]::ToBase64String($m.ToArray()))" }
function Fenetre($titre){ [W]::FindWindowW([NullString]::Value,"InstallationPC - $titre") }
function Clic($h,$texte){ $b=[W]::FindWindowExW($h,0,[NullString]::Value,$texte); [void][W]::PostMessageW($b,0xF5,0,0); $b -ne 0 }
function Secrets($local,$domaine='Dom-1!'){ $u=[Text.Encoding]::UTF8; $c={param($m)[Convert]::ToBase64String([Security.Cryptography.ProtectedData]::Protect($u.GetBytes($m),$u.GetBytes('InstallationPC'),'LocalMachine'))}
 [void](mkdir "$env:IPC_DONNEES\secrets" -Force); [IO.File]::WriteAllText("$env:IPC_DONNEES\secrets\identifiants.json",(@{AdminLocal=@{Domaine='';Compte='';Secret=(& $c $local)};Domaine=@{Domaine='ABSENT';Compte='adm';Secret=(& $c $domaine)}}|ConvertTo-Json)) }
# Lance un script. $pilote recoit le handle de la fenetre $titre.
function Lancer($nom,$script,$mode,$titre,$pilote){ $env:IPC_MODE=$mode; $i=New-Object Diagnostics.ProcessStartInfo 'powershell.exe',"-NoProfile -ExecutionPolicy Bypass -File `"$script`""; $i.UseShellExecute=$false; $i.CreateNoWindow=$true; $i.RedirectStandardInput=$true; $i.RedirectStandardOutput=$true; $i.RedirectStandardError=$true; $i.StandardOutputEncoding=[Text.Encoding]::UTF8
 $p=[Diagnostics.Process]::Start($i); $p.StandardInput.Close(); $so=$p.StandardOutput.ReadToEndAsync(); $se=$p.StandardError.ReadToEndAsync(); $h=[IntPtr]::Zero; $vue=$false
 if($titre){ for($k=0;$k -lt 200 -and $h -eq 0 -and -not $p.HasExited;$k++){ Start-Sleep -m 200; $h=Fenetre $titre } }
 if($h -ne 0){ $vue=$true; Start-Sleep 2; if($pilote){ & $pilote $h } }
 if(-not $p.WaitForExit(90000)){ Image "bloque-$nom"; $p.Kill(); 'ECHEC bloque'|Write-Host }
 $r=@{Code=$p.ExitCode;Texte=$so.Result+$se.Result;Vue=$vue}; Write-Host "--- $nom ($mode) code $($r.Code) fenetre $vue`n$($r.Texte)"; $r }
