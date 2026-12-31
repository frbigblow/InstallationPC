# Titre       : Logiciels winget
# Si erreur   : arreter
# Delai       : 0
# Questions   : oui
#
# Installe avec winget les logiciels courants, les composants Microsoft (.NET, Visual C++) et une suite bureautique.
# Au debut de la phase, une fenetre demande quoi installer. Liste : reglages.json, rubrique Winget.
#   winget absent ou trop ancien : active ou installe par l'etape (cas d'une session toute neuve)
#   Deja installe                : passe, sans mise a jour
#   Echec d'un logiciel          : avertissement, les autres sont quand meme installes
#   Microsoft 365                : suite de bureau complete, Outlook classique compris, sans le nouvel Outlook ni Skype
# Demande un seul redemarrage a la fin, si un logiciel en a besoin (y compris ceux de 010-logiciels-installateurs).
# Peut etre relancee sans risque.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$VersionMin    = [version]'1.7'
$AttenteMaxMin = 90     # par logiciel ; Microsoft 365 telecharge plusieurs Go
$IdNet35       = 'NetFx3'   # pas winget : une fonctionnalite de Windows
$IdTeams       = 'Microsoft.Teams'

# Codes de winget : https://github.com/microsoft/winget-cli/blob/master/doc/windows/package-manager/winget/returnCodes.md
$CodesDejaLa      = @('8A15002B', '8A150061', '8A15010D')   # pas de version plus recente, deja installe
$CodesRedemarrer  = @('8A150109', '8A15010B')               # installe, redemarrage pour finir
$CodeAvantRedem   = '8A15010A'                              # redemarrer avant de pouvoir installer
$CodesSansPortee  = @('8A150010')                           # paquet qui ne dit pas s'il s'installe pour tout le PC
$Bureautiques     = @('LibreOffice', 'Microsoft 365')   # aucune, une seule ou les deux
$Ui               = @{}
$Etat             = @{ Winget = '' }

# --- winget
function Find-Winget {
    $alias = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if (Test-Path -LiteralPath $alias) { return $alias }
    $commande = Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($commande) { return $commande.Source }
    return ''
}

# Lance winget. Retourne @{ Code; Texte; Message } : code en hexadecimal, sortie complete, derniere phrase.
function Invoke-Winget([string]$Arguments, [int]$Minutes = 10) {
    Write-Detail "winget $Arguments"
    $info = New-Object System.Diagnostics.ProcessStartInfo($Etat.Winget, $Arguments)
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $info.WorkingDirectory = $env:SystemRoot
    $processus = [System.Diagnostics.Process]::Start($info)
    $sortie = $processus.StandardOutput.ReadToEndAsync()
    $erreurs = $processus.StandardError.ReadToEndAsync()
    if (-not $processus.WaitForExit($Minutes * 60000)) {
        try { $processus.Kill() } catch { }
        throw "pas termine apres $Minutes minutes. Son installation continue peut-etre : a verifier."
    }
    # Un logiciel ouvert par son installation peut garder la sortie ouverte : ne pas l'attendre sans fin
    $texte = ''
    if ($sortie.Wait(5000)) { $texte = $sortie.Result }
    if ($erreurs.Wait(1000)) { $texte += "`n" + $erreurs.Result }
    $lignes = @($texte -split '[\r\n]+' | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '\p{L}{2}' -and $_ -notmatch '[\u2588\u2592]' })   # sans les barres de progression
    foreach ($ligne in $lignes) { Write-Detail "  $ligne" }
    return @{ Code = $processus.ExitCode.ToString('X8'); Texte = $texte; Message = [string]($lignes | Select-Object -Last 1) }
}

function Get-VersionWinget {
    $Etat.Winget = Find-Winget
    if (-not $Etat.Winget) { return $null }
    try { if ((Invoke-Winget '--version').Texte -match '(\d+\.\d+(\.\d+)*)') { return [version]$Matches[1] } }
    catch { Write-Detail "winget ne repond pas : $($_.Exception.Message)" }
    return $null
}

function Save-Fichier([string]$Adresse, [string]$Fichier) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $Adresse -OutFile $Fichier -UseBasicParsing
}

# Rend winget utilisable dans cette session. Dans une session neuve, Windows ne l'a pas toujours encore active.
# https://learn.microsoft.com/windows/package-manager/winget/
function Initialize-Winget {
    $version = Get-VersionWinget
    if (-not $version) {
        Write-Info 'winget n''est pas encore actif dans cette session : activation.'
        try { Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe }
        catch { Write-Detail $_.Exception.Message }
        $version = Get-VersionWinget
    }
    if (-not $version -or $version -lt $VersionMin) {
        Write-Info $(if ($version) { "winget $version est trop ancien : mise a jour." } else { 'winget est absent : installation.' })
        $dossier = Join-Path $env:TEMP "winget-$([guid]::NewGuid().ToString('N'))"
        [void][System.IO.Directory]::CreateDirectory($dossier)
        try {
            Save-Fichier 'https://github.com/microsoft/winget-cli/releases/latest/download/DesktopAppInstaller_Dependencies.zip' "$dossier\dependances.zip"
            Save-Fichier 'https://github.com/microsoft/winget-cli/releases/latest/download/Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle' "$dossier\winget.msixbundle"
            Expand-Archive -LiteralPath "$dossier\dependances.zip" -DestinationPath "$dossier\dependances"
            $type = @{ AMD64 = 'x64'; ARM64 = 'arm64'; x86 = 'x86' }[$env:PROCESSOR_ARCHITECTURE]
            foreach ($paquet in @(Get-ChildItem -LiteralPath "$dossier\dependances\$type" -File | Where-Object { @('.appx', '.msix') -contains $_.Extension })) {
                try { Add-AppxPackage -Path $paquet.FullName -ForceApplicationShutdown }
                catch { Write-Detail "$($paquet.Name) : $($_.Exception.Message)" }   # version plus recente deja presente
            }
            Add-AppxPackage -Path "$dossier\winget.msixbundle" -ForceApplicationShutdown   # Windows verifie la signature
        }
        finally { Remove-Item -LiteralPath $dossier -Recurse -Force -ErrorAction SilentlyContinue }
        $version = Get-VersionWinget
        if (-not $version) { throw 'winget ne fonctionne pas dans cette session, meme apres son installation.' }
    }
    Write-Info "winget $version"
    if ((Invoke-Winget 'source update --name winget --disable-interactivity').Code -ne '00000000') {
        Write-Info 'Liste des logiciels winget illisible : remise a zero.'
        [void](Invoke-Winget 'source reset --force --disable-interactivity')
        $resultat = Invoke-Winget 'source update --name winget --disable-interactivity'
        if ($resultat.Code -ne '00000000') { throw "winget ne peut pas lire sa liste de logiciels (code 0x$($resultat.Code)). Verifier la connexion." }
    }
}

# --- Installations
# $Verifier : $false pour installer meme si winget voit deja le logiciel
function Install-Paquet([string]$Nom, [string]$Id, [string]$Suite = '', [bool]$Verifier = $true) {
    if ($Id -notmatch '^[\w.+-]+$') { throw "identifiant winget incorrect : $Id" }
    $commun = "--id $Id --exact --source winget --accept-source-agreements --disable-interactivity"
    if ($Verifier -and (Invoke-Winget "list $commun").Code -eq '00000000') { Write-Succes "$Nom : deja installe."; return }
    $installer = "install $commun --accept-package-agreements --silent $Suite".Trim()
    $resultat = Invoke-Winget "$installer --scope machine" $AttenteMaxMin
    if ($CodesSansPortee -contains $resultat.Code) { $resultat = Invoke-Winget $installer $AttenteMaxMin }
    if ($CodesDejaLa -contains $resultat.Code) { Write-Succes "$Nom : deja installe."; return }
    if ($resultat.Code -eq $CodeAvantRedem) { Set-RedemarrageLogiciels; throw 'Windows doit redemarrer avant. Relancer cette etape apres le redemarrage.' }
    if ($CodesRedemarrer -contains $resultat.Code) { Set-RedemarrageLogiciels }
    elseif ($resultat.Code -ne '00000000') { throw "code winget 0x$($resultat.Code). $($resultat.Message)" }
    Write-Succes "$Nom installe."
}

# Teams doit etre prevu pour tous les utilisateurs. winget ne suffit pas pour le savoir : il compte la version vide de Windows 11,
# et un Teams installe pour un seul utilisateur.
function Install-Teams([string]$Nom) {
    if (Test-TeamsInstalle) { Write-Succes "$Nom : deja installe."; return }
    Install-Paquet $Nom $IdTeams '--force' $false
    if (-not (Test-TeamsInstalle)) { throw 'installe pour cette session seulement, pas pour les autres utilisateurs du PC.' }
}

# Fonctionnalite de Windows, telechargee par Windows Update
function Install-Net35 {
    $fonction = Get-WindowsOptionalFeature -Online -FeatureName $IdNet35 -ErrorAction SilentlyContinue
    if (-not $fonction) { throw 'cette version de Windows ne le propose plus. Installateur a part : https://learn.microsoft.com/dotnet/framework/install/dotnet-35-windows-11' }
    if ($fonction.State -eq 'Enabled') { Write-Succes '.NET Framework 3.5 : deja installe.'; return }
    $resultat = Enable-WindowsOptionalFeature -Online -FeatureName $IdNet35 -All -NoRestart -WarningAction SilentlyContinue
    if ($resultat.RestartNeeded) { Set-RedemarrageLogiciels }
    Write-Succes '.NET Framework 3.5 installe.'
}

# Produits Office deja installes (O365BusinessRetail, O365HomePremRetail...), souvent mis par le fabricant
function Get-OfficePresent {
    $cle = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -ErrorAction SilentlyContinue
    return @("$($cle.ProductReleaseIds)" -split ',' | Where-Object { $_ })
}

# Office se configure par un fichier XML : https://learn.microsoft.com/microsoft-365-apps/deploy/office-deployment-tool-configuration-options
function Install-Microsoft365($Reglages) {
    $edition = [string]$Reglages.Microsoft365.Edition
    $langue = [string]$Reglages.Microsoft365.Langue
    if (-not $edition) { $edition = 'O365BusinessRetail' }
    if (-not $langue) { $langue = 'fr-fr' }
    if ("$edition $langue" -notmatch '^\w+ [\w-]+$') { throw 'reglage Microsoft365 incorrect.' }
    if ((Get-OfficePresent) -contains $edition) { Write-Succes "Microsoft 365 ($edition) : deja installe."; return }
    $xml = Join-Path $env:TEMP 'InstallationPC-office.xml'
    [System.IO.File]::WriteAllText($xml, @"
<Configuration>
  <Add OfficeClientEdition="64" Channel="Current">
    <Product ID="$edition">
      <Language ID="$langue" />
      <ExcludeApp ID="OutlookForWindows" />
      <ExcludeApp ID="Lync" />
    </Product>
  </Add>
  <Updates Enabled="TRUE" />
  <Display Level="None" AcceptEULA="TRUE" />
</Configuration>
"@)
    try { Install-Paquet 'Microsoft 365' 'Microsoft.Office' "--override `"/configure \`"$xml\`"`"" }
    finally { Remove-Item -LiteralPath $xml -Force -ErrorAction SilentlyContinue }
    if ((Get-OfficePresent) -notcontains $edition) { throw 'installation terminee, mais Office est introuvable.' }
}

# --- Question
function Show-FenetreLogiciels($Reglages) {
    $office = @(Get-OfficePresent)
    $Ui.Office = if ($office) { "Office deja present sur ce PC : $($office -join ', ')" } else { '' }
    $Ui.Bureautique = @($Bureautiques | Where-Object { @($Reglages.Bureautique) -contains $_ })   # un texte ou une liste
    $elements = @(foreach ($logiciel in @($Reglages.Logiciels)) { @{ Nom = $logiciel.Nom; Genre = $logiciel.Type; Etat = $logiciel.Note; Coche = $logiciel.Coche; Refus = '' } })
    return Show-FenetreCases 'Logiciels winget' "Logiciels a installer sur ce PC.`r`nUn logiciel deja installe sera passe." 0xE8F1 $elements @(
        @{ Texte = 'Installer'; Icone = 0xE896 }
        @{ Texte = 'Ne rien installer' }
    ) {
        param($fenetre, $px, $y)
        $label = New-Object System.Windows.Forms.Label
        $label.Text = 'Suite bureautique'
        $label.SetBounds((& $px 12), ($y + (& $px 4)), (& $px 120), (& $px 20))
        $fenetre.Controls.Add($label)
        $x = 136
        foreach ($suite in $Bureautiques) {
            $case = New-Object System.Windows.Forms.CheckBox
            $case.Text = $suite
            $case.Name = $suite
            $case.Checked = $Ui.Bureautique -contains $suite
            $case.SetBounds((& $px $x), ($y + (& $px 2)), (& $px 110), (& $px 24))
            $case.Add_CheckedChanged({
                $Ui.Bureautique = @($Bureautiques | Where-Object { $FenetreEtape.Controls[$_].Checked })
            })
            $fenetre.Controls.Add($case)
            $x += 116
        }
        $presence = New-Object System.Windows.Forms.Label
        $presence.Text = $Ui.Office
        $presence.ForeColor = Get-Couleur 'attention'
        $presence.AutoEllipsis = $true
        $presence.SetBounds((& $px 376), ($y + (& $px 4)), (& $px 332), (& $px 20))
        $fenetre.Controls.Add($presence)
        return $y + (& $px 38)
    }
}

Invoke-Etape -Questions {
    $reglages = Get-Reglage 'Winget'
    if (-not $reglages) { throw 'Rubrique Winget absente de reglages.json.' }
    Write-Info 'En attente du choix dans la fenetre.'
    $choix = Show-FenetreLogiciels $reglages
    if (-not $choix.Bouton) { return }
    $reponse = @{ Logiciels = @(); Bureautique = @() }
    if ($choix.Bouton -eq 'Installer') { $reponse = @{ Logiciels = @($choix.Noms); Bureautique = @($Ui.Bureautique) } }
    $tous = @($reponse.Logiciels) + @($reponse.Bureautique)
    Write-Info $(if ($tous) { "A installer : $($tous -join ', ')" } else { 'Rien a installer.' })
    Save-Reponse $reponse
} -Action {
    param($Reponse)
    $reglages = Get-Reglage 'Winget'
    $aInstaller = @($Reponse.Logiciels | Where-Object { $_ })
    $aInstaller += @($Bureautiques | Where-Object { @($Reponse.Bureautique) -contains $_ })
    $echecs = @()
    if ($aInstaller) {
        Write-Avancement 0 'Preparation de winget'
        if (@($aInstaller | Where-Object { $nom = $_; -not ($reglages.Logiciels | Where-Object { $_.Nom -eq $nom -and $_.Id -eq $IdNet35 }) })) { Initialize-Winget }
        $fait = 0
        foreach ($nom in $aInstaller) {
            Write-Avancement ([int](100 * $fait++ / $aInstaller.Count)) $nom
            try {
                if ($nom -eq 'Microsoft 365') { Install-Microsoft365 $reglages }
                elseif ($nom -eq 'LibreOffice') { Install-Paquet $nom 'TheDocumentFoundation.LibreOffice' }
                else {
                    $logiciel = $reglages.Logiciels | Where-Object { $_.Nom -eq $nom } | Select-Object -First 1
                    if (-not $logiciel) { throw 'absent de reglages.json depuis la question.' }
                    if ($logiciel.Id -eq $IdNet35) { Install-Net35 }
                    elseif ($logiciel.Id -eq $IdTeams) { Install-Teams $nom }
                    else {
                        $options = [string]$logiciel.Options   # ajoutees a celles de l'installateur
                        if ($options -match '"') { throw 'guillemets interdits dans Options (reglages.json).' }
                        Install-Paquet $nom $logiciel.Id $(if ($options) { "--custom `"$options`"" })
                    }
                }
            }
            catch { $echecs += $nom; Write-Erreur "$nom : $($_.Exception.GetBaseException().Message)" }
        }
    }
    if ($echecs) { Write-Attention "Pas installes : $($echecs -join ', '). Relancer cette etape pour reessayer." }
    if (Test-RedemarrageLogiciels) { Exit-Redemarrage 'Redemarrage pour terminer l''installation des logiciels' }
    if ($echecs) { exit 101 }
    if (-not $aInstaller) { Exit-Ignoree 'Aucun logiciel a installer.' }
}
