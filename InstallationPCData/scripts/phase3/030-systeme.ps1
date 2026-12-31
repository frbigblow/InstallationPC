# Titre       : Reglages systeme
# Si erreur   : continuer
# Delai       : 5
#
# Demarrage rapide coupe, IPv4 prioritaire, ecran bleu detaille, logiciels du BIOS refuses, pave numerique actif. Compte apres le prochain redemarrage.
# La veille et la veille prolongee ne sont pas touchees : elles sont gerees par GPO.
# Verifie aussi, sans rien changer, que le disque de Windows est un SSD et que le TRIM est actif.
# L'optimisation planifiee des disques reste active : sur un SSD, elle envoie le TRIM.
# Un reglage qui echoue donne un avertissement, les autres continuent. Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Systeme = 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet'

# Groupe, cle, nom, valeur
$Reglages = @(
    , @('Systeme', "$Systeme\Control\Session Manager\Power", 'HiberbootEnabled', 0)      # demarrage rapide
    , @('Systeme', "$Systeme\Services\Tcpip6\Parameters", 'DisabledComponents', 32)      # IPv4 avant IPv6, sans couper IPv6
    , @('Systeme', "$Systeme\Control\CrashControl", 'DisplayParameters', 1)              # ecran bleu detaille
    , @('Systeme', "$Systeme\Control\Session Manager", 'DisableWpbtExecution', 1)        # logiciels ajoutes par le BIOS du fabricant
    , @('Pave numerique', 'HKEY_USERS\.DEFAULT\Control Panel\Keyboard', 'InitialKeyboardIndicators', '2147483650')   # ecran de connexion
)

# Pave numerique actif (Verr. num.) pour les utilisateurs presents et futurs.
# A la fermeture d'une session, Windows enregistre l'etat du moment : la touche est donc aussi allumee maintenant, et chacun peut ensuite la couper.
function Enable-PaveNumerique {
    $echecs = Invoke-Profils -Tous { param($Cle) Set-Registre "$Cle\Control Panel\Keyboard" 'InitialKeyboardIndicators' '2' }
    if (-not [Console]::NumberLock) { (New-Object -ComObject WScript.Shell).SendKeys('{NUMLOCK}') }
    if (-not $echecs) { Write-Succes 'Pave numerique actif au demarrage, pour les utilisateurs presents et futurs.' }
}

# Type du disque de Windows : SSD, HDD ou Unspecified (frequent sur une machine virtuelle)
function Get-TypeDisque {
    $numero = (Get-Partition -DriveLetter $env:SystemDrive[0]).DiskNumber
    return [string](Get-PhysicalDisk | Where-Object { $_.DeviceId -eq "$numero" } | Select-Object -First 1).MediaType
}

function Test-Disque {
    try { $type = Get-TypeDisque } catch { $type = ''; Write-Detail "Type du disque : $($_.Exception.Message)" }
    if ($type -eq 'SSD') { Write-Succes 'Disque de Windows : SSD.' }
    elseif ($type -eq 'HDD') { Write-Attention 'Le disque de Windows est reconnu comme un disque dur, pas comme un SSD.' }
    else { Write-Info 'Type du disque de Windows non precise, normal sur une machine virtuelle.' }

    # Valeur absente ou 0 : TRIM actif
    $trim = [Microsoft.Win32.Registry]::GetValue("$Systeme\Control\FileSystem", 'DisableDeleteNotification', 0)
    if ($trim) { Write-Attention 'Le TRIM est desactive. Pour le remettre : fsutil behavior set DisableDeleteNotify 0' }
    else { Write-Succes 'TRIM actif.' }
}

Invoke-Etape {
    Set-Reglages $Reglages
    try { Enable-PaveNumerique } catch { Write-Attention "Pave numerique : $($_.Exception.Message)" }
    Test-Disque
    Write-Info 'Ces reglages comptent apres le prochain redemarrage.'
}
