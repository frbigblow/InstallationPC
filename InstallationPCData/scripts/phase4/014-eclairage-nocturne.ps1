# Titre       : Eclairage nocturne
# Si erreur   : continuer
# Delai       : 5
#
# Allume une seule fois l'eclairage nocturne de Windows (filtre de lumiere bleue), pour les utilisateurs presents et futurs.
# Active Setup lance la commande une fois par utilisateur, a sa prochaine ouverture de session, avant le Bureau.
# Ensuite rien ne le rallume : chacun peut le couper ou le remettre. Relancer l'etape ne change rien chez ceux qui l'ont deja eu.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$Cle = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Active Setup\Installed Components\InstallationPC-EclairageNocturne'
$Etat = 'windows.data.bluelightreduction.bluelightreductionstate'
$CleEtat = "HKCU\Software\Microsoft\Windows\CurrentVersion\CloudStore\Store\DefaultAccount\Current\default`$$Etat\$Etat"

# Nombre au format de Windows : 7 bits par octet, le bit de poids fort annonce une suite
function ConvertTo-Octets([long]$Nombre) {
    while ($Nombre -gt 127) { [byte](($Nombre -band 127) -bor 128); $Nombre = $Nombre -shr 7 }
    [byte]$Nombre
}

# Etat "allume" tel que Windows l'enregistre. Format non documente : Bond CompactBinary, deux blocs "CB" (43 42 01 00) dates.
# Le second bloc contient 10 00 seulement si l'eclairage est allume.
function Get-EtatAllume([DateTime]$Date) {
    $contenu = [byte[]](@(0x43, 0x42, 1, 0, 0x10, 0, 0xD0, 0x0A, 2, 0xC6, 0x14) + @(ConvertTo-Octets $Date.ToFileTimeUtc()) + 0)
    $secondes = [long][math]::Floor(($Date.ToUniversalTime() - [DateTime]'1970-01-01').TotalSeconds)
    return [byte[]](@(0x43, 0x42, 1, 0, 0x0A, 2, 1, 0, 0x2A, 6) + @(ConvertTo-Octets $secondes) + @(0x2A, 0x2B, 0x0E, $contenu.Length) + $contenu + @(0, 0, 0))
}

Invoke-Etape {
    if ([Microsoft.Win32.Registry]::GetValue($Cle, 'StubPath', $null)) { Write-Succes 'Eclairage nocturne : deja prevu pour chaque utilisateur.'; return }
    $donnees = -join (Get-EtatAllume ([DateTime]::Now) | ForEach-Object { $_.ToString('X2') })
    Set-Registre $Cle '' 'Eclairage nocturne'
    Set-Registre $Cle 'Version' '1,0'
    Set-Registre $Cle 'StubPath' "$env:SystemRoot\System32\reg.exe add $CleEtat /v Data /t REG_BINARY /d $donnees /f"
    Write-Succes 'Eclairage nocturne : allume une fois pour chaque utilisateur, a sa prochaine ouverture de session.'
}
