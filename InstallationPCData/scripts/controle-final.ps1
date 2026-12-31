# Titre       : Controle final
# Si erreur   : continuer
# Delai       : 15
#
# Lance par InstallationPC apres la derniere etape de la phase 4. Lecture seule : ne corrige rien sur le PC.
# Verifie le domaine, l'antivirus, les logiciels choisis en phase 3, les pilotes, l'activation et le redemarrage,
# puis ecrit un compte rendu : InstallationPCData\compte-rendu\NOM-DU-PC_NUMERO-DE-SERIE.html
# reglages.json, rubrique CompteRendu : Dossier = ou en mettre une copie, par exemple un partage reseau.
# Un point a verifier donne un avertissement, jamais un blocage. Peut etre relance a tout moment.

. (Join-Path $PSScriptRoot '_commun.ps1')

$Points = New-Object 'System.Collections.Generic.List[object]'

# $Etat : ok, info ou attention
function Add-Point([string]$Groupe, [string]$Nom, [string]$Etat, [string]$Texte) {
    $Points.Add([pscustomobject]@{ Groupe = $Groupe; Nom = $Nom; Etat = $Etat; Texte = $Texte })
    $ligne = "$Nom : $Texte"
    switch ($Etat) { 'attention' { Write-Attention $ligne } 'ok' { Write-Succes $ligne } default { Write-Info $ligne } }
}

# Un controle illisible est un point a verifier et ne coupe pas les autres
function Invoke-Controle([string]$Groupe, [string]$Nom, [scriptblock]$Action) {
    try { & $Action }
    catch { Add-Point $Groupe $Nom 'attention' "verification impossible ($($_.Exception.GetBaseException().Message.Trim()))" }
}

function Read-Fichier([string]$Chemin) {
    if (-not $Contexte.Donnees) { return $null }
    $fichier = Join-Path $Contexte.Donnees $Chemin
    if (-not (Test-Path -LiteralPath $fichier)) { return $null }
    return ([System.IO.File]::ReadAllText($fichier) | ConvertFrom-Json)
}

# Phases decochees par l'informaticien
function Get-PhasesSautees {
    $etat = Read-Fichier 'etat.json'
    foreach ($phase in 1..4) { if ($etat.Sautees."$phase") { $phase } }
}

# --- Antivirus declares dans la Securite Windows, tous fabricants
function Get-Antivirus {
    foreach ($produit in @(Get-CimInstance -Namespace 'root\SecurityCenter2' -ClassName AntiVirusProduct)) {
        # productState n'est pas documente par Microsoft : 0x1000 = protection active, 0x10 = signatures anciennes
        $etat = [int]$produit.productState
        [pscustomobject]@{ Nom = [string]$produit.displayName; Actif = ($etat -band 0xF000) -eq 0x1000; Ancien = ($etat -band 0x10) -ne 0 }
    }
}

# --- Logiciels
# Identifiants winget de tout ce qui est installe, ou $null si winget ne repond pas
function Get-PaquetsWinget {
    $winget = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if (-not (Test-Path -LiteralPath $winget)) { $winget = (Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
    if (-not $winget) { return $null }
    $fichier = Join-Path $env:TEMP "InstallationPC-$([guid]::NewGuid().ToString('N')).json"
    try {
        $processus = Start-Process -FilePath $winget -ArgumentList "export --output `"$fichier`" --source winget --accept-source-agreements --disable-interactivity" -WindowStyle Hidden -PassThru
        if (-not $processus.WaitForExit(180000)) { $processus.Kill(); return $null }
        if (-not (Test-Path -LiteralPath $fichier)) { return $null }
        return , @(([System.IO.File]::ReadAllText($fichier) | ConvertFrom-Json).Sources.Packages.PackageIdentifier)
    }
    catch { Write-Detail "winget : $($_.Exception.Message)"; return $null }
    finally { Remove-Item -LiteralPath $fichier -Force -ErrorAction SilentlyContinue }
}

# Logiciels choisis au debut de la phase 3 : @{ Nom; Detection; Id }
function Get-LogicielsChoisis {
    $reponse = Read-Fichier 'reponses\phase3_010-logiciels-installateurs.json'
    if ($reponse) {
        $connus = @((Get-Reglage 'Installateurs').Logiciels)
        foreach ($nom in @($reponse.Logiciels | Where-Object { $_ })) {
            $reglage = $connus | Where-Object { $_.Nom -eq $nom } | Select-Object -First 1
            @{ Nom = $nom; Detection = [string]$reglage.Detection; Id = '' }
        }
    }
    $reponse = Read-Fichier 'reponses\phase3_015-logiciels-winget.json'
    if ($reponse) {
        $connus = @((Get-Reglage 'Winget').Logiciels)
        foreach ($nom in @($reponse.Logiciels | Where-Object { $_ })) {
            $reglage = $connus | Where-Object { $_.Nom -eq $nom } | Select-Object -First 1
            @{ Nom = $nom; Detection = "*$nom*"; Id = [string]$reglage.Id }
        }
        if ($reponse.Bureautique -eq 'LibreOffice') { @{ Nom = 'LibreOffice'; Detection = 'LibreOffice*'; Id = 'TheDocumentFoundation.LibreOffice' } }
        if ($reponse.Bureautique -eq 'Microsoft 365') { @{ Nom = 'Microsoft 365'; Detection = ''; Id = 'Office' } }
    }
}

function Test-Logiciels {
    if (@(Get-PhasesSautees) -contains 3) { Add-Point 'Logiciels' 'Logiciels' 'info' 'phase 3 sautee'; return }
    $choisis = @(Get-LogicielsChoisis)
    if (-not $choisis) { Add-Point 'Logiciels' 'Logiciels' 'info' 'aucun logiciel choisi en phase 3'; return }
    $paquets = $null
    if ($choisis | Where-Object { $_.Id -and @('NetFx3', 'Office') -notcontains $_.Id }) { $paquets = Get-PaquetsWinget }
    foreach ($logiciel in $choisis) {
        $present = $false
        $texte = 'installe'
        if ($logiciel.Id -eq 'NetFx3') { $present = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v3.5' -ErrorAction SilentlyContinue).Install -eq 1 }
        elseif ($logiciel.Id -eq 'Microsoft.Teams') { $present = Test-TeamsInstalle }
        elseif ($logiciel.Id -eq 'Office') { $present = [bool](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -ErrorAction SilentlyContinue).ProductReleaseIds }
        else {
            $installe = Find-LogicielInstalle $logiciel.Detection
            if ($installe) { $present = $true; $texte = $installe }
            elseif ($logiciel.Id -and $paquets -contains $logiciel.Id) { $present = $true }
        }
        if ($present) { Add-Point 'Logiciels' $logiciel.Nom 'ok' $texte }
        elseif (-not $logiciel.Id -and -not $logiciel.Detection) { Add-Point 'Logiciels' $logiciel.Nom 'info' 'non verifiable : pas de Detection dans reglages.json' }
        elseif ($logiciel.Id -and @('NetFx3', 'Office') -notcontains $logiciel.Id -and $null -eq $paquets) { Add-Point 'Logiciels' $logiciel.Nom 'attention' 'introuvable, et winget ne repond pas : a verifier' }
        else { Add-Point 'Logiciels' $logiciel.Nom 'attention' 'choisi en phase 3, mais pas installe' }
    }
}

# --- Etapes de la preparation qui ne se sont pas finies normalement
function Get-EtapesAVoir {
    $etat = Read-Fichier 'etat.json'
    if (-not $etat) { return }
    $windows = if ([Environment]::OSVersion.Version.Build -ge 22000) { '11' } else { '10' }
    $libelles = @{ avertissement = 'Avertissement'; erreur = 'Erreur'; forcee = 'Marquee faite sans etre lancee'; interrompue = 'Interrompue'; reprise = 'Pas terminee'; encours = 'Pas terminee' }
    $sautees = @(Get-PhasesSautees)
    foreach ($phase in 1..4) {
        if ($sautees -contains $phase) { [pscustomobject]@{ Phase = $phase; Titre = 'toute la phase'; Etat = 'Sautee'; Message = 'Phase decochee, etapes non faites sauf mention contraire' } }
        $dossier = Join-Path $PSScriptRoot "phase$phase"
        if (-not (Test-Path -LiteralPath $dossier)) { continue }
        foreach ($script in @(Get-ChildItem -LiteralPath $dossier -Filter '*.ps1' -File | Where-Object { $_.Name -notlike '_*' } | Sort-Object Name)) {
            $entete = @(Get-Content -LiteralPath $script.FullName -TotalCount 30 -Encoding UTF8)
            $titre = $script.BaseName
            $autre = $false   # etape qui n'avait pas a etre faite : autre Windows ou facultative
            foreach ($ligne in $entete) {
                if ($ligne -match '^\s*#\s*Titre\s*:\s*(.+?)\s*$') { $titre = $Matches[1] }
                if ($ligne -match '^\s*#\s*Windows\s*:\s*(10|11)\s*$') { $autre = $autre -or $Matches[1] -ne $windows }
                if ($ligne -match '^\s*#\s*Cochee\s*:\s*non\s*$') { $autre = $true }
            }
            $fiche = $etat.Etapes."$phase/$($script.BaseName)"
            $statut = if ($fiche) { [string]$fiche.Statut } else { 'attente' }
            if ($statut -eq 'attente' -and $sautees -contains $phase) { continue }
            if (@('ok', 'ignoree') -contains $statut -or ($autre -and $statut -eq 'attente')) { continue }
            $libelle = if ($statut -eq 'attente') { 'Pas faite' } else { $libelles[$statut] }
            [pscustomobject]@{ Phase = $phase; Titre = $titre; Etat = $libelle; Message = [string]$fiche.Message }
        }
    }
}

# --- Compte rendu
function Format-Html([string]$Texte) { return [System.Net.WebUtility]::HtmlEncode($Texte) }

function New-CompteRendu($Poste, $Etapes) {
    $aVoir = @($Points | Where-Object { $_.Etat -eq 'attention' }).Count
    $html = New-Object System.Text.StringBuilder
    [void]$html.Append(@"
<!DOCTYPE html>
<html lang="fr"><head><meta charset="utf-8"><title>$(Format-Html $Poste.Nom)</title><style>
body { font: 14px 'Segoe UI', sans-serif; color: #222; max-width: 860px; margin: 32px auto; padding: 0 16px; }
h1 { font-size: 24px; margin: 0 0 4px; } h2 { font-size: 16px; margin: 28px 0 6px; }
table { border-collapse: collapse; width: 100%; } td { border-top: 1px solid #ddd; padding: 6px 8px; vertical-align: top; overflow-wrap: anywhere; }
td:first-child { width: 220px; } .etat { width: 130px; font-weight: 600; } .ok { color: #1a7f37; } .attention { color: #b35900; } .info { color: #666; }
.bilan { font-size: 16px; font-weight: 600; }
</style></head><body>
<h1>$(Format-Html $Poste.Nom)</h1>
"@)
    $bilan = if ($aVoir) { "$aVoir point(s) a verifier" } else { 'Tous les controles sont bons' }
    [void]$html.Append("<p class=`"bilan $(if ($aVoir) { 'attention' } else { 'ok' })`">$bilan</p><table>")
    foreach ($ligne in $Poste.Lignes) { [void]$html.Append("<tr><td>$(Format-Html $ligne[0])</td><td>$(Format-Html $ligne[1])</td></tr>") }
    [void]$html.Append('</table>')
    $noms = @{ ok = 'OK'; attention = 'A verifier'; info = 'Info' }
    foreach ($groupe in ($Points | Group-Object Groupe)) {
        [void]$html.Append("<h2>$(Format-Html $groupe.Name)</h2><table>")
        foreach ($point in $groupe.Group) { [void]$html.Append("<tr><td>$(Format-Html $point.Nom)</td><td class=`"etat $($point.Etat)`">$($noms[$point.Etat])</td><td>$(Format-Html $point.Texte)</td></tr>") }
        [void]$html.Append('</table>')
    }
    [void]$html.Append('<h2>Etapes a revoir</h2>')
    if (-not $Etapes) { [void]$html.Append('<p>Toutes les etapes se sont terminees normalement.</p>') }
    else {
        [void]$html.Append('<table>')
        foreach ($etape in $Etapes) { [void]$html.Append("<tr><td>Phase $($etape.Phase), $(Format-Html $etape.Titre)</td><td class=`"etat attention`">$(Format-Html $etape.Etat)</td><td>$(Format-Html $etape.Message)</td></tr>") }
        [void]$html.Append('</table>')
    }
    [void]$html.Append('</body></html>')
    return $html.ToString()
}

Invoke-Etape {
    # --- Poste
    Write-Avancement 5 'Poste'
    $pc = Get-CimInstance Win32_ComputerSystem
    $os = Get-CimInstance Win32_OperatingSystem
    $version = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $serie = Get-NumeroSerie
    $poste = @{
        Nom    = [string]$pc.Name
        Lignes = @(
            , @('Numero de serie', $(if ($serie) { $serie } else { 'non renseigne par le fabricant' }))
            , @('Modele', "$($pc.Manufacturer) $($pc.Model)".Trim())
            , @('Windows', "$("$($os.Caption)".Trim()) $($version.DisplayVersion), version $($os.Version).$($version.UBR)")
            , @('Controle fait le', (Get-Date).ToString('dd/MM/yyyy HH:mm'))
        )
    }
    foreach ($ligne in $poste.Lignes) { Write-Info "$($ligne[0]) : $($ligne[1])" }

    # --- Controles
    Write-Avancement 15 'Windows et domaine'
    Invoke-Controle 'Windows' 'Activation' {
        if (Test-WindowsActive) { Add-Point 'Windows' 'Activation' 'ok' 'Windows est active' } else { Add-Point 'Windows' 'Activation' 'attention' 'Windows n''est pas active' }
    }
    Invoke-Controle 'Windows' 'Redemarrage' {
        $raisons = @(Get-RaisonsRedemarrage)
        if ($raisons) { Add-Point 'Windows' 'Redemarrage' 'attention' "en attente ($($raisons -join ', '))" } else { Add-Point 'Windows' 'Redemarrage' 'ok' 'aucun en attente' }
    }
    Invoke-Controle 'Windows' 'Domaine' {
        if (-not $pc.PartOfDomain -and @(Get-PhasesSautees) -contains 2) { Add-Point 'Windows' 'Domaine' 'info' 'le PC n''est dans aucun domaine, phase 2 sautee' }
        elseif (-not $pc.PartOfDomain) { Add-Point 'Windows' 'Domaine' 'attention' 'le PC n''est dans aucun domaine' }
        elseif (Test-ComputerSecureChannel) { Add-Point 'Windows' 'Domaine' 'ok' "membre de $($pc.Domain), liaison verifiee" }
        else { Add-Point 'Windows' 'Domaine' 'attention' "membre de $($pc.Domain), mais la liaison avec le domaine ne repond pas" }
    }
    Write-Avancement 30 'Antivirus'
    Invoke-Controle 'Securite' 'Antivirus' {
        $antivirus = @(Get-Antivirus)
        $actifs = @($antivirus | Where-Object { $_.Actif })
        if (-not $actifs) { Add-Point 'Securite' 'Antivirus' 'attention' $(if ($antivirus) { "aucun actif, trouve : $($antivirus.Nom -join ', ')" } else { 'aucun antivirus' }) }
        foreach ($produit in $actifs) {
            if ($produit.Ancien) { Add-Point 'Securite' $produit.Nom 'attention' 'actif, mais pas a jour' } else { Add-Point 'Securite' $produit.Nom 'ok' 'actif et a jour' }
        }
    }
    Write-Avancement 40 'Logiciels'
    Invoke-Controle 'Logiciels' 'Logiciels' { Test-Logiciels }
    Write-Avancement 80 'Pilotes'
    Invoke-Controle 'Pilotes' 'Pilotes' {
        $defauts = @(Get-PeripheriqueEnDefaut)
        foreach ($p in $defauts) { Add-Point 'Pilotes' 'Peripherique' 'attention' $p.Texte }
        if (-not $defauts) { Add-Point 'Pilotes' 'Pilotes' 'ok' 'tous les peripheriques fonctionnent' }
    }
    $etapes = @()
    try { $etapes = @(Get-EtapesAVoir) } catch { Add-Point 'Preparation' 'Etapes' 'attention' "avancement illisible ($($_.Exception.Message))" }
    foreach ($etape in $etapes) { Write-Info "Phase $($etape.Phase), $($etape.Titre) : $($etape.Etat). $($etape.Message)" }

    # --- Compte rendu
    Write-Avancement 90 'Compte rendu'
    $aVoir = @($Points | Where-Object { $_.Etat -eq 'attention' } | ForEach-Object { "$($_.Nom) : $($_.Texte)" })
    $dossier = Join-Path $(if ($Contexte.Donnees) { $Contexte.Donnees } else { $env:TEMP }) 'compte-rendu'
    [void][System.IO.Directory]::CreateDirectory($dossier)
    $nom = "$($poste.Nom)_$(if ($serie) { $serie } else { 'sans-numero' })" -replace '[^\w.-]', '-'
    $fichier = Join-Path $dossier "$nom.html"
    [System.IO.File]::WriteAllText($fichier, (New-CompteRendu $poste $etapes), (New-Object System.Text.UTF8Encoding $true))
    Write-Info "Compte rendu : $fichier"
    $partage = [string](Get-Reglage 'CompteRendu').Dossier
    if ($partage) {
        try {
            [void][System.IO.Directory]::CreateDirectory($partage)
            Copy-Item -LiteralPath $fichier -Destination (Join-Path $partage "$nom.html") -Force
            Write-Info "Copie : $partage"
        }
        catch { $aVoir += "copie du compte rendu impossible dans $partage ($($_.Exception.Message.Trim()))" }
    }
    if ($aVoir) { Exit-Avertissement "$($aVoir.Count) point(s) a verifier : $($aVoir -join ' ; ')" }
    Write-Succes 'Controle final : tout est bon.'
}
