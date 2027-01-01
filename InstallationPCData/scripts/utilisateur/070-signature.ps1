# Titre       : Signature mail
# Si erreur   : continuer
# Delai       : 60
# Nom         : Signature mail
# Groupe      : Mon travail
# Image       : signature
# Bouton      : Créer ma signature
# Aide        : Créez la signature qui apparaît en bas de vos mails.
#
# Ouvre le generateur de signature dans le navigateur. L'utilisateur remplit ses infos, puis :
#   - Outlook classique, si c'est celui choisi a l'etape 050-outlook ou si l'utilisateur coche la case de la page : le bouton de la page envoie la signature a cette etape, qui la cree dans le profil de l'utilisateur ;
#   - Outlook web ou du Store : il copie la signature et la colle dans Outlook. Elle est gardee en ligne, pas sur le PC.
# Page : adresse de la societe (reglages.json, rubrique Societes, Signature), sinon adresse commune (rubrique Signature, Url),
# sinon InstallationPCData\signature\generateur-signature.html, sinon la page d'exemple du depot (generateur-signature-exemple.html). Une adresse qui n'est pas le generateur s'ouvre simplement.
# Sur un PC du domaine, la page est preremplie avec la fiche de l'utilisateur dans l'AD ; tout reste modifiable.
# Sans mail, l'etape est ignoree. Peut etre relancee sans risque : la signature de la meme societe est remplacee.

. (Join-Path $PSScriptRoot '..\_commun.ps1')

$MarquePoste = '/*POSTE*/null'                  # remplace dans la page par les infos du PC
$MarqueSignature = 'generateur-signature'       # reconnait la page, et les signatures faites par cette etape
$CleOffice = 'HKCU:\Software\Microsoft\Office\16.0'
$Echange = @{ Serveur = $null; Port = 0; Jeton = ''; Page = $null; Connexions = @(); Ajoutees = @(); Copie = $false; Etat = $null; Minuteur = $null; Limite = $null }

# Un probleme avec Outlook n'empeche pas d'ouvrir la page de signature
function Open-OutlookSignature([string]$Choix) {
    if (-not $Choix) { Write-Info 'Aucun Outlook choisi (etape 050-outlook) : seule la page de signature s''ouvre.'; return }
    try {
        if (Open-Outlook $Choix) { Write-Succes "Outlook ouvert ($Choix)." }
        elseif ($Choix -eq 'pwa') {
            Start-Process -FilePath $AdresseOutlook
            Write-Succes 'Outlook web ouvert dans le navigateur : il n''est pas installe comme application.'
        }
        else { Write-Attention "L'Outlook choisi ($Choix) n'est pas installe sur ce PC. Relancer l'etape Outlook." }
    }
    catch { Write-Attention "Outlook ne s'est pas ouvert : $($_.Exception.Message)" }
}

# --- Page du generateur
function Read-PageWeb([string]$Adresse) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $reponse = Invoke-WebRequest -Uri $Adresse -UseBasicParsing -TimeoutSec 10
    return [System.Text.Encoding]::UTF8.GetString($reponse.RawContentStream.ToArray())   # un serveur simple ne dit pas l'encodage
}

# Met dans la page son fichier de reglages, range a cote d'elle. S'il manque, la page le dit et marche sans.
function Add-Reglages([string]$Texte, [scriptblock]$Lire) {
    $balise = [regex]::Match($Texte, '<script src="([\w-]+\.js)"></script>')
    if (-not $balise.Success) { return $Texte }
    $nom = $balise.Groups[1].Value
    try { $reglages = [string](& $Lire $nom) }
    catch { Write-Info "Reglages de la page pas lus ($nom) : $($_.Exception.Message)"; return $Texte }
    Write-Info "Reglages de la page : $nom"
    return $Texte.Replace($balise.Value, "<script>`n" + $reglages.TrimStart([char]0xFEFF).Replace('</', '<\/') + "`n</script>")
}

# Texte de la page, ou texte vide si ni l'adresse ni le PC n'ont le generateur
function Get-Generateur([string]$Adresse) {
    if ($Adresse) {
        try {
            $texte = Read-PageWeb $Adresse
            if ($texte.Contains($MarqueSignature) -and $texte.Contains($MarquePoste)) {
                Write-Info "Generateur lu a l'adresse $Adresse"
                return Add-Reglages $texte { param($nom) Read-PageWeb ([Uri]::new([Uri]$Adresse, $nom).AbsoluteUri) }
            }
        }
        catch { Write-Info "Page de signature injoignable : $($_.Exception.Message)" }
    }
    $dossier = Get-DossierRessource 'signature'
    foreach ($nom in 'generateur-signature.html', 'generateur-signature-exemple.html') {
        $fichier = Join-Path $dossier $nom
        if (-not (Test-Path -LiteralPath $fichier)) { continue }
        $texte = [System.IO.File]::ReadAllText($fichier)
        if (-not $texte.Contains($MarquePoste)) { Write-Attention "Ce fichier n'est pas le generateur : $fichier"; continue }
        Write-Info "Generateur lu sur ce PC : $fichier"
        if ($nom -like '*-exemple.html') { Write-Info 'Page d''exemple, avec des societes inventees : poser la vraie page generateur-signature.html dans ce dossier.' }
        return Add-Reglages $texte { param($nom) [System.IO.File]::ReadAllText((Join-Path $dossier $nom)) }
    }
    return ''
}

# Fiche de l'utilisateur dans l'AD, pour preremplir la page. Vide pour un compte du PC, ou si le domaine ne repond pas en 10 s.
function Get-FicheAD {
    if ($env:USERDOMAIN -eq $env:COMPUTERNAME) { return @{} }
    $lecture = [PowerShell]::Create().AddScript({
        $ErrorActionPreference = 'Stop'
        $fiche = [ADSI]"LDAP://<SID=$([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)>"
        $fiche.psbase.RefreshCache()   # sans cela, un domaine injoignable donne des champs vides, sans erreur
        $valeurs = @{}
        foreach ($champ in @{ prenom = 'givenName'; nom = 'sn'; poste = 'title'; mail = 'mail'; tel = 'telephoneNumber'; port = 'mobile'; rue = 'streetAddress'; cp = 'postalCode'; ville = 'l'; pays = 'co' }.GetEnumerator()) {
            $valeurs[$champ.Key] = [string]$fiche.Properties[$champ.Value].Value
        }
        $valeurs
    })
    try {
        $attente = $lecture.BeginInvoke()
        if (-not $attente.AsyncWaitHandle.WaitOne(10000)) { Write-Info 'Le domaine ne repond pas : page de signature pas preremplie.'; return @{} }   # pas de Dispose : il attendrait la reponse
        $valeurs = $lecture.EndInvoke($attente)[0]
        $lecture.Dispose()
        Write-Info "Page preremplie depuis l'AD : $(@($valeurs.Keys | Where-Object { $valeurs[$_] } | Sort-Object) -join ', ')"
        return $valeurs
    }
    catch { Write-Info "Fiche AD pas lue, page de signature pas preremplie : $($_.Exception.GetBaseException().Message)"; return @{} }
}

# --- Signature d'Outlook classique, dans le profil de l'utilisateur
# Comptes mail du profil Outlook par defaut : cles du registre. Vide si Outlook n'a jamais ete ouvert.
function Get-ComptesOutlook([string]$Mail) {
    $profil = [string](Get-ItemProperty -LiteralPath "$CleOffice\Outlook" -ErrorAction SilentlyContinue).DefaultProfile
    if (-not $profil) { return @() }
    $comptes = @(Get-ChildItem -LiteralPath "$CleOffice\Outlook\Profiles\$profil\9375CFF0413111d3B88A00104B2A6676" -ErrorAction SilentlyContinue | ForEach-Object {
        $nom = $_.GetValue('Account Name')
        if ($nom -is [byte[]]) { $nom = [System.Text.Encoding]::Unicode.GetString($nom).TrimEnd([char]0) }   # anciennes versions
        if ([string]$nom -match '@') { @{ Cle = $_.PSPath; Nom = [string]$nom } }
    })
    $exact = @($comptes | Where-Object { $_.Nom -eq $Mail })
    if ($exact.Count) { return $exact }
    return $comptes
}

# Cree la signature et retourne la phrase a montrer dans la page
function Add-SignatureOutlook($Demande) {
    $nom = ([string]$Demande.nom -replace '[\\/:*?"<>|\x00-\x1f]', ' ').Trim(' .')
    if (-not $nom) { $nom = 'Signature' }
    if ($nom.Length -gt 60) { $nom = $nom.Substring(0, 60).Trim(' .') }
    $sousDossier = [string](Get-ItemProperty -LiteralPath "$CleOffice\Common\General" -ErrorAction SilentlyContinue).Signatures
    if (-not $sousDossier -or $sousDossier -match '[\\/:]') { $sousDossier = 'Signatures' }
    $dossier = Join-Path (Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'Microsoft') $sousDossier
    [void][System.IO.Directory]::CreateDirectory($dossier)

    # Une signature faite a la main avec le meme nom n'est pas remplacee
    $fichier = Join-Path $dossier "$nom.htm"
    if ((Test-Path -LiteralPath $fichier) -and -not [System.IO.File]::ReadAllText($fichier).Contains($MarqueSignature)) {
        $nom = "$nom (generateur)"
        $fichier = Join-Path $dossier "$nom.htm"
    }

    # Images de la page : de vrais fichiers a cote de la signature, Outlook ne lit pas celles qui sont dans le texte
    $dossierImages = Join-Path $dossier "${nom}_files"
    [void][System.IO.Directory]::CreateDirectory($dossierImages)
    Get-ChildItem -LiteralPath $dossierImages -Filter 'image*' -File | Remove-Item -Force
    $html = [string]$Demande.html
    $faites = @{}
    foreach ($image in [regex]::Matches($html, 'data:image/(png|gif|jpeg);base64,([A-Za-z0-9+/=]+)')) {
        if ($faites.ContainsKey($image.Value)) { continue }
        $nomImage = 'image{0:000}.{1}' -f ($faites.Count + 1), ($image.Groups[1].Value -replace 'jpeg', 'jpg')
        [System.IO.File]::WriteAllBytes((Join-Path $dossierImages $nomImage), [Convert]::FromBase64String($image.Groups[2].Value))
        $faites[$image.Value] = [Uri]::EscapeDataString("${nom}_files") + "/$nomImage"
    }
    foreach ($cle in $faites.Keys) { $html = $html.Replace($cle, $faites[$cle]) }
    $page = "<html><head><meta http-equiv=`"Content-Type`" content=`"text/html; charset=utf-8`"><meta name=`"Generator`" content=`"$MarqueSignature`"></head><body>$html</body></html>"
    [System.IO.File]::WriteAllText($fichier, $page)
    [System.IO.File]::WriteAllText((Join-Path $dossier "$nom.txt"), [string]$Demande.texte, [System.Text.Encoding]::Unicode)
    Remove-Item -LiteralPath (Join-Path $dossier "$nom.rtf") -Force -ErrorAction SilentlyContinue   # ancienne version, si Outlook en avait fait une
    $Echange.Ajoutees = @($Echange.Ajoutees | Where-Object { $_ -ne $nom }) + $nom
    Write-Succes "Signature creee pour Outlook classique : $fichier ($($faites.Count) image(s))"

    if (-not $Demande.defaut) { return "La signature `"$nom`" est dans Outlook classique : menu Insertion, Signature." }
    $comptes = @(Get-ComptesOutlook ([string]$Demande.mail))
    if (-not $comptes.Count) {
        Write-Info 'Aucun compte dans Outlook classique : signature pas mise par defaut.'
        return "La signature `"$nom`" est creee, mais Outlook n'a pas encore de compte mail. Ouvrez Outlook, terminez sa configuration, puis cliquez de nouveau ici pour la mettre par defaut."
    }
    # Avec les signatures gardees en ligne, Outlook n'accepte pas une signature du PC par defaut. Reglage de l'utilisateur, Outlook classique seulement.
    $cleSetup = "$CleOffice\Outlook\Setup"
    if (-not (Test-Path -LiteralPath $cleSetup)) { [void](New-Item -Path $cleSetup -Force) }
    Set-ItemProperty -LiteralPath $cleSetup -Name 'DisableRoamingSignatures' -Value 1 -Type DWord
    foreach ($compte in $comptes) {
        foreach ($valeur in 'New Signature', 'Reply-Forward Signature') { [void](New-ItemProperty -LiteralPath $compte.Cle -Name $valeur -Value $nom -PropertyType String -Force) }
        Write-Succes "Signature par defaut du compte $($compte.Nom)."
    }
    $suite = if (Get-Process -Name OUTLOOK -ErrorAction SilentlyContinue) { 'Fermez Outlook et rouvrez-le pour la voir.' } else { 'Elle sera la a la prochaine ouverture d''Outlook.' }
    return "La signature `"$nom`" est ajoutee par defaut dans Outlook classique. $suite"
}

# --- Echange avec la page : petit serveur web, joignable seulement depuis ce PC et avec le jeton de cette ouverture
function Start-Serveur([string]$Texte, [string]$Societe, [bool]$Classique, [hashtable]$Fiche) {
    $Echange.Serveur = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
    $Echange.Serveur.Start()
    $Echange.Port = $Echange.Serveur.LocalEndpoint.Port
    $Echange.Jeton = [Guid]::NewGuid().ToString('N')
    $poste = (@{ societe = $Societe; classique = $Classique; fiche = $Fiche } | ConvertTo-Json -Compress).Replace('<', '\u003c')
    $Echange.Page = [System.Text.Encoding]::UTF8.GetBytes($Texte.Replace($MarquePoste, $poste))
    return "http://127.0.0.1:$($Echange.Port)/$($Echange.Jeton)/"
}

function Send-Reponse($Connexion, [string]$Statut, [string]$Type, [byte[]]$Corps) {
    $entete = "HTTP/1.1 $Statut`r`nContent-Type: $Type; charset=utf-8`r`nContent-Length: $($Corps.Length)`r`nCache-Control: no-store`r`nX-Frame-Options: DENY`r`nReferrer-Policy: no-referrer`r`nConnection: close`r`n`r`n"
    $octets = [System.Text.Encoding]::ASCII.GetBytes($entete)
    $Connexion.Flux.Write($octets, 0, $octets.Length)
    $Connexion.Flux.Write($Corps, 0, $Corps.Length)
}
function Send-Json($Connexion, [string]$Statut, [bool]$Ok, [string]$Message) {
    Send-Reponse $Connexion $Statut 'application/json' ([System.Text.Encoding]::UTF8.GetBytes((@{ ok = $Ok; message = $Message } | ConvertTo-Json -Compress)))
}

# Lit ce qui est arrive. Vrai quand la connexion est finie, a fermer.
function Read-Connexion($Connexion) {
    $bloc = New-Object byte[] 65536
    while ($Connexion.Flux.DataAvailable) {
        $lus = $Connexion.Flux.Read($bloc, 0, $bloc.Length)
        if ($lus -le 0) { break }
        $Connexion.Recu.Write($bloc, 0, $lus)
        $Connexion.Date = [DateTime]::UtcNow
        if ($Connexion.Recu.Length -gt 20MB) { return $true }
    }
    if (-not $Connexion.Debut) {
        $texte = [System.Text.Encoding]::ASCII.GetString($Connexion.Recu.GetBuffer(), 0, [math]::Min(65536, [int]$Connexion.Recu.Length))
        $fin = $texte.IndexOf("`r`n`r`n")
        if ($fin -lt 0) { return ($Connexion.Recu.Length -ge 65536 -or ([DateTime]::UtcNow - $Connexion.Date).TotalSeconds -gt 30) }   # le navigateur ouvre aussi des connexions d'avance, vides
        $lignes = $texte.Substring(0, $fin) -split "`r`n"
        $Connexion.Debut = $fin + 4
        $Connexion.Demande = $lignes[0]
        foreach ($ligne in ($lignes | Select-Object -Skip 1)) {
            $nom, $valeur = $ligne -split ':', 2
            $Connexion.Entetes[$nom.Trim().ToLowerInvariant()] = ([string]$valeur).Trim()
        }
    }
    $taille = 0
    [void][int]::TryParse([string]$Connexion.Entetes['content-length'], [ref]$taille)
    if ($Connexion.Recu.Length - $Connexion.Debut -lt $taille) { return (([DateTime]::UtcNow - $Connexion.Date).TotalSeconds -gt 30) }
    Resolve-Demande $Connexion ([System.Text.Encoding]::UTF8.GetString($Connexion.Recu.GetBuffer(), $Connexion.Debut, $taille))
    return $true
}

function Resolve-Demande($Connexion, [string]$Corps) {
    $hote = "127.0.0.1:$($Echange.Port)"
    $methode, $chemin, $reste = $Connexion.Demande -split ' '
    if ($Connexion.Entetes['host'] -ne $hote -or -not $chemin.StartsWith("/$($Echange.Jeton)/")) { Send-Json $Connexion '404 Not Found' $false 'Page inconnue.'; return }
    $action = $chemin.Substring($Echange.Jeton.Length + 2)
    if ($methode -eq 'GET' -and $action -eq '') { Send-Reponse $Connexion '200 OK' 'text/html' $Echange.Page; return }
    if ($methode -ne 'POST' -or $Connexion.Entetes['origin'] -ne "http://$hote") { Send-Json $Connexion '404 Not Found' $false 'Page inconnue.'; return }
    try {
        switch ($action) {
            'copie' {
                $Echange.Copie = $true
                Set-Etat 'Signature copiee : collez-la dans les parametres de signature d''Outlook.'
                Send-Json $Connexion '200 OK' $true ''
            }
            'signature' {
                $message = Add-SignatureOutlook ($Corps | ConvertFrom-Json)
                Set-Etat $message
                Send-Json $Connexion '200 OK' $true $message
            }
            default { Send-Json $Connexion '404 Not Found' $false 'Action inconnue.' }
        }
    }
    catch {
        Write-Attention "Signature pas creee : $($_.Exception.Message)"
        Send-Json $Connexion '500 Internal Server Error' $false "La signature n'a pas pu etre creee : $($_.Exception.Message)"
    }
}

# Resultat montre dans la fenetre. En mode automatique, elle se ferme ensuite seule.
function Set-Etat([string]$Texte) {
    if ($Echange.Etat) { $Echange.Etat.Text = $Texte; $Echange.Etat.ForeColor = Get-Couleur 'ok' }
    if ($Contexte.Auto -gt 0) { $Echange.Limite = [DateTime]::UtcNow.AddSeconds([math]::Max(60, $Contexte.Auto)) }   # le temps de coller, ou d'essayer un autre format
}

function Update-Serveur {
    while ($Echange.Serveur.Pending()) {
        $client = $Echange.Serveur.AcceptTcpClient()
        $client.SendTimeout = 5000
        $Echange.Connexions += @{ Client = $client; Flux = $client.GetStream(); Recu = (New-Object System.IO.MemoryStream); Date = [DateTime]::UtcNow; Debut = 0; Demande = ''; Entetes = @{} }
    }
    $restent = @()
    foreach ($connexion in $Echange.Connexions) {
        try { $finie = Read-Connexion $connexion } catch { $finie = $true; Write-Detail "Echange avec la page : $($_.Exception.Message)" }
        if ($finie) { $connexion.Client.Close() } else { $restent += $connexion }
    }
    $Echange.Connexions = $restent
    if ($Echange.Limite -and [DateTime]::UtcNow -ge $Echange.Limite) { $FenetreEtape.Close() }
}

Invoke-Etape {
    $outlook = [string](Get-Valeur 'Outlook')   # pwa, store, classique, aucun, ou vide
    if ($outlook -eq 'aucun') { Exit-Ignoree 'L''utilisateur n''a pas de mail.' }
    $nom = [string](Get-Valeur 'Societe')   # choisie au premier ecran
    $adresse = ''
    if ($nom) {
        $societe = (Get-Reglage 'Societes').Liste | Where-Object { $_.Nom -eq $nom } | Select-Object -First 1
        $adresse = [string]$societe.Signature
        if ($adresse) { Write-Info "Page de signature de $nom." }
    }
    if (-not $adresse) { $adresse = [string](Get-Reglage 'Signature').Url }
    $uri = $null
    if ($adresse -and (-not [Uri]::TryCreate($adresse, 'Absolute', [ref]$uri) -or @('http', 'https') -notcontains $uri.Scheme)) { throw "Adresse de signature invalide dans reglages.json : $adresse" }

    $generateur = Get-Generateur $(if ($uri) { $uri.AbsoluteUri })
    if (-not $generateur) {
        if (-not $uri) { Exit-Ignoree 'Aucune page de signature : ni adresse dans reglages.json, ni generateur sur ce PC.' }
        Open-OutlookSignature $outlook
        Start-Process -FilePath $uri.AbsoluteUri
        Write-Succes 'Page de signature ouverte dans le navigateur.'
        return
    }

    $classique = $outlook -eq 'classique' -and [bool](Find-Programme 'OUTLOOK.EXE')   # coche d'avance la case de la page ; l'utilisateur peut la cocher lui-meme
    if (-not $classique) { Open-OutlookSignature $outlook }   # l'Outlook classique s'ouvre a la fin
    $page = Start-Serveur $generateur $nom $classique (Get-FicheAD)
    try {
        Start-Process -FilePath $page
        Write-Succes 'Generateur de signature ouvert dans le navigateur.'
        $consigne = if ($classique) { "Cliquez sur `"Ajouter a Outlook classique`" a cote du format qui vous plait.`nCe bouton ne marche que pour Outlook classique. Pour un autre Outlook, cliquez sur `"Copier`", puis suivez le tuto en haut de la page." }
                    else { 'Cliquez sur "Copier" a cote du format qui vous plait, puis suivez le tuto en haut de la page pour la coller dans Outlook.' }
        Show-FenetreEtape 'Ma signature' "Remplissez vos informations dans la page ouverte dans le navigateur.`n`n$consigne`n`nGardez cette fenetre ouverte pendant ce temps." 0xE70F @(
            @{ Texte = 'J''ai termine'; Icone = 0xE73E; Action = { $FenetreEtape.Close() } }
            @{ Texte = 'Rouvrir la page'; Icone = 0xE774; Action = { Start-Process -FilePath "http://127.0.0.1:$($Echange.Port)/$($Echange.Jeton)/" } }
        ) -Contenu {
            param($fenetre, $px, $y)
            $etat = New-Object System.Windows.Forms.Label
            $etat.Text = 'En attente de la page...'
            $etat.ForeColor = Get-Couleur 'ignoree'
            $etat.SetBounds((& $px 12), $y, (& $px 372), (& $px 66))
            $fenetre.Controls.Add($etat)
            $Echange.Etat = $etat
            $Echange.Minuteur = New-Object System.Windows.Forms.Timer
            $Echange.Minuteur.Interval = 50
            $Echange.Minuteur.Add_Tick({ $this.Stop(); try { Update-Serveur } finally { if ($Echange.Serveur) { $this.Start() } } })
            $Echange.Minuteur.Start()
            $fenetre.Add_Shown({ $this.TopMost = $false })   # ne cache pas la page
            $fenetre.Add_FormClosed({ $Echange.Minuteur.Stop() })
            return $etat.Bottom + (& $px 8)
        } | Out-Null
    }
    finally {
        $serveur = $Echange.Serveur
        $Echange.Serveur = $null
        foreach ($connexion in $Echange.Connexions) { $connexion.Client.Close() }
        $serveur.Stop()
    }
    if ($Echange.Ajoutees.Count) { Open-OutlookSignature 'classique' }   # meme si un autre Outlook est choisi : la case de la page a ete cochee
    if (-not $Echange.Ajoutees.Count -and -not $Echange.Copie) { Exit-Avertissement 'Aucune signature ajoutee ni copiee. Relancez cette etape pour la faire.' }
    if ($Echange.Copie) { Write-Succes 'Signature copiee par l''utilisateur.' }
}
