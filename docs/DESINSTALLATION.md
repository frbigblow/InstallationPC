# Désinstallation complète

Enlève InstallationPC et « Configurer mon poste » d'un PC. À la fin, **il ne reste que `InstallationPC.ps1`**, dans son dossier. [Retour à la documentation](DOCUMENTATION.md)

- Script : [`docs/DESINSTALLATION.ps1`](DESINSTALLATION.ps1)
- [Lancer le script](#lancer-le-script)
- [Tout ce qui est supprimé](#tout-ce-qui-est-supprimé)
- [Ce qui reste sur le PC](#ce-qui-reste-sur-le-pc)
- [Commandes à la main](#commandes-à-la-main)

Pour repartir de zéro sans désinstaller, utiliser plutôt **Paramètres** > **Reset complet** : voir la [documentation](DOCUMENTATION.md#reset-complet).

## Avant de commencer
- **GPO :** si une GPO déploie le programme, elle le réinstallera, dès la prochaine connexion au réseau. Le script ne laisse rien qui l'en empêche, contrairement au reset complet. Retirer d'abord ce PC de la GPO, puis faire `gpupdate /force`. La GPO peut aussi remettre le raccourci du Bureau.
- **Fichiers perdus :** copier avant ce qui sert encore dans le dossier du programme : installateurs et fichiers `.reg` ajoutés à la main, `reglages.json`, comptes rendus.
- **Sessions :** fermer InstallationPC et « Configurer mon poste » dans toutes les sessions du PC. Le mieux est de déconnecter les autres utilisateurs.
- **Préparation en cours :** les mots de passe enregistrés sont effacés, ainsi que l'ouverture automatique de session si elle attendait encore.

## Lancer le script
Copier `DESINSTALLATION.ps1` sur le PC, par exemple dans `C:\Temp`, puis dans PowerShell **en administrateur** :

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\Temp\DESINSTALLATION.ps1
```

Il demande de taper `OUI`, efface, puis affiche chaque élément effacé et ce qui n'a pas pu l'être. Il peut être relancé sans risque.

| Option ou code | Sens |
|---|---|
| `-Oui` | Aucune question, pour un lancement à distance ou en compte système |
| Code `0` | Tout est effacé |
| Code `1` | Refusé ou annulé, ou des éléments restent : ils sont listés à la fin |

- Si le programme est ouvert, ou si un fichier de son dossier est utilisé, le script s'arrête avant d'avoir effacé quoi que ce soit.
- **Utilisateur déconnecté :** l'administrateur efface dans son profil, après avoir vérifié qu'aucun dossier n'est un lien vers un autre endroit.
- **Utilisateur connecté :** l'effacement tourne avec son propre compte. S'il est impossible, le script demande de fermer sa session, puis de le relancer.

## Tout ce qui est supprimé
`C:\sources\InstallationPC` est le dossier par défaut. S'il a été changé à l'installation, le vrai est dans le registre : `HKLM\SOFTWARE\InstallationPC`, valeur `Dossier`.

### Tâches planifiées
| Tâche | Rôle |
|---|---|
| `\InstallationPC\Reprise de la preparation` | Rouvre le programme après un redémarrage, jusqu'à la fin de la préparation |
| `\InstallationPC\Mise a jour du programme` | Mise à jour en compte système |
| `\InstallationPC` | Le dossier du Planificateur de tâches |
| `\Deploiement InstallationPC` | Tâche posée par la GPO |
| `\InstallationPC-<identifiant>` | Tâche temporaire d'une étape interrompue |

### Dossiers et fichiers du PC
| Élément | Contenu |
|---|---|
| `C:\sources\InstallationPC\InstallationPCData` | Tout : avancement, journaux, réponses, comptes rendus, identifiants chiffrés, scripts, logiciels, images. Détail : [Données](DOCUMENTATION.md#données) |
| `C:\sources\InstallationPC\InstallationPCData.efface-<date>` | Reste d'un reset complet interrompu |
| `C:\sources\InstallationPC\reglages.json` | Réglages propres au PC |
| `C:\sources\InstallationPC\softwares` | Logiciels, avant la 1.9.0 |
| `C:\sources\InstallationPC\InstallationPC.ps1.bak` et `.new` | Version d'avant une mise à jour, et mise à jour interrompue |
| `C:\sources\InstallationPC\InstallationPC.lnk` et `Configurer mon poste.lnk` | Raccourcis du dossier |
| `C:\Windows\InstallationPC-temp` et `C:\Windows\InstallationPC.ps1` | Fichiers de travail du déploiement par GPO |
| `C:\Windows\Setup\Scripts\PremiereSession.cmd` et `Lancer.cmd` | Ouverture du programme après une installation de Windows par clé USB |
| `C:\Windows\Temp\InstallationPC-*` et `%TEMP%\InstallationPC-*` | Fichiers temporaires |

### Raccourcis de toutes les sessions
| Élément | Emplacement |
|---|---|
| `InstallationPC.lnk` et `Configurer mon poste.lnk` | Menu Démarrer : `C:\ProgramData\Microsoft\Windows\Start Menu\Programs` |
| `InstallationPC.lnk` et `Configurer mon poste.lnk` | Bureau public : `C:\Users\Public\Desktop` |

### Profil Default, modèle des futurs utilisateurs
| Élément | Rôle |
|---|---|
| `C:\Users\Default\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\Configurer mon poste.lnk` | Ouvre « Configurer mon poste » à la première session |
| `NTUSER.DAT`, `Software\Policies\Microsoft\Windows\Personalization`, valeur `ThemeFile` | Fond d'écran, seulement s'il vient du dossier du programme |
| `NTUSER.DAT`, `Control Panel\Desktop`, valeur `Wallpaper` | Même condition. Remis à l'image de Windows |

### Chaque utilisateur
| Élément | Contenu |
|---|---|
| `%LOCALAPPDATA%\InstallationPC` | Avancement, réponses et journaux de « Configurer mon poste » |
| `%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\Configurer mon poste.lnk` | Ouverture à la première session, si elle n'a pas encore eu lieu |
| `Configurer mon poste.lnk` et `InstallationPC.lnk` sur le Bureau | Raccourci posé par la GPO, ou par une ancienne version. Sur un Bureau synchronisé par OneDrive, il disparaît aussi des autres PC de l'utilisateur |

### Registre
| Clé ou valeur | Rôle |
|---|---|
| `HKLM\SOFTWARE\InstallationPC`, avec ses sous-clés | Dossier choisi, date du reset, redémarrages en attente |
| `HKLM\SOFTWARE\Microsoft\Active Setup\Installed Components\InstallationPC-MenuClassique` | Menu clic droit classique des futurs utilisateurs |
| `HKLM\SOFTWARE\Microsoft\Active Setup\Installed Components\InstallationPC-EclairageNocturne` | Éclairage nocturne des futurs utilisateurs |
| `HKLM\SOFTWARE\Policies\Microsoft\Windows\Personalization`, valeurs `LockScreenImage` et `NoChangingLockScreen` | Écran de verrouillage, seulement si l'image vient du dossier du programme : elle n'existe plus |
| `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP`, valeurs `LockScreenImagePath`, `LockScreenImageUrl` et `LockScreenImageStatus` | Même condition |
| `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon` et son mot de passe chiffré | Ouverture automatique de session, seulement si la phase 1 l'a préparée et qu'elle attend encore |

## Ce qui reste sur le PC
- `InstallationPC.ps1`, dans son dossier. Pour l'enlever aussi, voir la dernière commande ci-dessous. Le dossier reste en lecture seule pour les utilisateurs.
- Un fichier ajouté à la main dans le dossier du programme, à côté de `InstallationPC.ps1`. Le script en donne la liste.
- Un dossier `C:\sources\InstallationPC.ancien-<date>` : il était là avant le programme, qui l'a seulement renommé.
- Tout ce que les étapes ont fait à Windows : nom du PC, domaine, comptes, logiciels, pilotes, menu Démarrer, applications par défaut, stratégies, télémétrie, raccourcis Windows.
- Ce que chaque utilisateur a configuré : lecteurs, imprimantes, signature Outlook, thème, raccourcis de ses logiciels. Un fond d'écran déjà en place reste affiché, mais Windows peut le perdre plus tard, car l'image d'origine est effacée.
- Le menu clic droit classique et l'éclairage nocturne des utilisateurs qui les ont déjà.
- Les droits de `C:\sources` : les utilisateurs peuvent y écrire, mais pas renommer ni supprimer ce dossier.

## Commandes à la main
À coller dans PowerShell **en administrateur**, bloc par bloc et dans l'ordre, dans la même fenêtre. Fermer d'abord le programme dans toutes les sessions.

**1. Dossier du programme**

```powershell
$dossier = (Get-ItemProperty 'HKLM:\SOFTWARE\InstallationPC' -ErrorAction SilentlyContinue).Dossier
if (-not $dossier) { $dossier = 'C:\sources\InstallationPC' }
$dossier
```

**2. Ouverture automatique de session**, seulement si la préparation s'est arrêtée en phase 1 ou 2. À faire avant d'effacer le dossier :

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$dossier\InstallationPCData\scripts\phase2\010-fin-connexion-auto.ps1"
```

**3. Tâches planifiées**

```powershell
Get-ScheduledTask -TaskPath '\InstallationPC\' -ErrorAction SilentlyContinue | Unregister-ScheduledTask -Confirm:$false
Get-ScheduledTask -TaskPath '\' | Where-Object TaskName -match '^(Deploiement InstallationPC|InstallationPC-[0-9a-f-]{36})$' | Unregister-ScheduledTask -Confirm:$false
$planificateur = New-Object -ComObject Schedule.Service
$planificateur.Connect()
$planificateur.GetFolder('\').DeleteFolder('InstallationPC', 0)
```

**4. Dossiers et fichiers.** `rd` enlève un lien sans toucher au dossier qu'il vise.

```powershell
Get-ChildItem $dossier -Directory -Force | Where-Object Name -match '^(InstallationPCData(\.efface-.+)?|softwares)$' | ForEach-Object { cmd /c rd /s /q $_.FullName }
Remove-Item "$dossier\reglages.json", "$dossier\*.lnk", "$dossier\InstallationPC.ps1.bak", "$dossier\InstallationPC.ps1.new" -Force -ErrorAction SilentlyContinue
if (Test-Path "$env:windir\InstallationPC-temp") { cmd /c rd /s /q "$env:windir\InstallationPC-temp" }
Remove-Item "$env:windir\InstallationPC.ps1", "$env:windir\Setup\Scripts\PremiereSession.cmd", "$env:windir\Setup\Scripts\Lancer.cmd" -Force -ErrorAction SilentlyContinue
```

**5. Raccourcis**

```powershell
foreach ($nom in 'InstallationPC.lnk', 'Configurer mon poste.lnk') {
    Remove-Item "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\$nom", "$env:PUBLIC\Desktop\$nom" -Force -ErrorAction SilentlyContinue
}
Remove-Item 'C:\Users\Default\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\Configurer mon poste.lnk' -Force -ErrorAction SilentlyContinue
```

**6. Registre**

```powershell
Remove-Item 'HKLM:\SOFTWARE\InstallationPC' -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item 'HKLM:\SOFTWARE\Microsoft\Active Setup\Installed Components\InstallationPC-*' -Recurse -Force -ErrorAction SilentlyContinue
```

**7. Écran de verrouillage**, seulement si son image venait du dossier du programme :

```powershell
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization' -Name LockScreenImage, NoChangingLockScreen -ErrorAction SilentlyContinue
Remove-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP' -Name LockScreenImagePath, LockScreenImageUrl, LockScreenImageStatus -ErrorAction SilentlyContinue
```

**8. Fond d'écran des futurs utilisateurs**, même condition. Si `reg load` répond qu'un privilège manque, une GPO l'a retiré aux administrateurs : utiliser le script, qui passe par le compte système.

```powershell
reg load HKU\InstallationPC_Default C:\Users\Default\NTUSER.DAT
reg delete 'HKU\InstallationPC_Default\Software\Policies\Microsoft\Windows\Personalization' /v ThemeFile /f
reg add 'HKU\InstallationPC_Default\Control Panel\Desktop' /v Wallpaper /d "$env:windir\web\wallpaper\Windows\img0.jpg" /f
reg unload HKU\InstallationPC_Default
```

**9. Utilisateurs.** À coller dans la session de **chaque** utilisateur, sans droits administrateur. Un administrateur ne doit pas effacer à la main dans le profil d'un autre : un lien posé par l'utilisateur pourrait viser un autre dossier. Le script le vérifie.

```powershell
if (Test-Path "$env:LOCALAPPDATA\InstallationPC") { cmd /c rd /s /q "$env:LOCALAPPDATA\InstallationPC" }
$bureau = [Environment]::GetFolderPath('Desktop')
Remove-Item "$([Environment]::GetFolderPath('Startup'))\Configurer mon poste.lnk", "$bureau\Configurer mon poste.lnk", "$bureau\InstallationPC.lnk" -Force -ErrorAction SilentlyContinue
```

**10. Facultatif : enlever aussi `InstallationPC.ps1`**

```powershell
Remove-Item "$dossier\InstallationPC.ps1" -Force
Remove-Item $dossier   # demande une confirmation si le dossier n'est pas vide
```

## Limites
- Essayé sous Windows 11, pas sous Windows 10.
- Un Bureau déplacé sur le réseau n'est nettoyé que si son utilisateur est connecté.
