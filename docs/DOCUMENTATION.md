# Documentation

## Principe
`InstallationPC.ps1` gère seulement l'ordre, le suivi, la reprise, les identifiants, les journaux et les alertes.
Chaque action a son propre fichier dans `InstallationPCData\scripts\phaseN`. Pour changer les vérifications du poste, on ne modifie que `InstallationPCData\scripts\phase1\010-verifications.ps1`.

## Ajouter une étape
1. Créer un fichier dans `InstallationPCData\scripts\phaseN`, par exemple `025-antivirus.ps1`, en UTF-8 avec BOM.
2. Y mettre l'en-tête et le bloc `Invoke-Etape` :

```powershell
# Titre       : Nom affiche de l'etape
# Si erreur   : arreter
# Delai       : 60

. (Join-Path $PSScriptRoot '..\_commun.ps1')

Invoke-Etape {
    Write-Info 'A completer'
}
```

3. Décrire l'étape dans `docs/scripts`, dans un fichier au nom du script, par exemple `025-antivirus.md`, et l'ajouter au tableau ci-dessous.

L'ordre est celui des noms de fichiers. Un fichier qui commence par `_` est ignoré. Renommer une étape en fait une nouvelle étape.

| En-tête | Valeur |
|---|---|
| `Titre` | Nom affiché |
| `Si erreur` | `arreter` (bloquant, par défaut) ou `continuer` (avertissement) |
| `Delai` | Minutes avant arrêt forcé, 60 par défaut, 0 = illimité |
| `Essais` | Lancements avant blocage, reprises comprises, 5 par défaut |
| `Questions` | `oui` si l'étape a une question à poser au début de la phase |
| `Windows` | `10` ou `11` si l'étape ne concerne que ce Windows. Sur l'autre, sa case est décochée d'office, l'état affiche « Autre Windows » et la phase se termine sans poser de question |
| `Cochee` | `non` pour une étape facultative : sa case est décochée d'office, il faut la cocher pour la lancer. Décochée, elle ne bloque pas la fin de la phase et ne pose pas de question |
| `Phase sautee` | `executer` pour une étape qui défait ce qu'une phase d'avant a laissé : elle passe même si sa phase est sautée |

**Windows 10 et Windows 11 :** si le travail diffère beaucoup, faire deux scripts, un par Windows, avec chacun sa ligne `Windows`. Le programme ne coche que celui du PC. Prévoir quand même un `Exit-Ignoree` sur l'autre Windows, car la case peut être recochée à la main. Pour une petite différence, un seul script suffit.

Une étape peut être relancée après une coupure : elle doit vérifier ce qui est déjà fait.

## Questions au début de la phase
Au clic sur **Démarrer**, le programme pose d'abord les questions de toutes les étapes cochées de la phase, l'une après l'autre. Le travail commence ensuite et s'enchaîne sans personne.

- Les questions **attendent toujours une réponse**, même en mode automatique. Fermer une fenêtre sans répondre : rien ne démarre, les réponses déjà données sont gardées.
- Les réponses restent après un redémarrage, une erreur ou un abandon. Elles sont redemandées si on relance ou force une étape déjà terminée, si on décoche puis recoche une étape, ou si on repart de zéro.
- Une étape relancée seule pose sa question elle-même. Fermer la fenêtre est alors une erreur bloquante.
- Une question ne peut pas dépendre du résultat d'une étape précédente.

**Ajouter une question ne demande pas de modifier `InstallationPC.ps1`.** Tout est dans le fichier de l'étape :

```powershell
# Titre       : Logiciels
# Questions   : oui

. (Join-Path $PSScriptRoot '..\_commun.ps1')

Invoke-Etape -Questions {
    # Ouvrir la fenetre ici, sans rien changer sur le PC
    if (-not $Choix.Action) { return }            # fenetre fermee : pas de reponse
    Save-Reponse @{ Logiciels = $Choix.Liste }    # s'il n'y a rien a demander, enregistrer aussi une reponse
} -Action {
    param($Reponse)
    Write-Info "A installer : $($Reponse.Logiciels -join ', ')"
}
```

- `-Valide { param($Reponse) ... }`, facultatif : retourner faux si la réponse gardée ne vaut plus, la question est alors reposée.
- `Clear-Reponse` : oublier une réponse refusée par Windows, pour la redemander à la relance.
- Une réponse est un fichier lisible : **jamais de mot de passe dedans**.
- Le travail se fait plus tard : vérifier que ce qui a été choisi existe toujours.

## Mode automatique
Coché par défaut dans les options. Sans réponse au bout de 30 secondes (`DelaiAuto`, en haut de `InstallationPC.ps1`) :

| Situation | Mode automatique | Sans |
|---|---|---|
| Question du début de phase | Attend | Attend |
| Avertissement simple | Continue, noté dans le journal | Attend |
| Fenêtre Windows Update terminée sans problème | Se ferme | Se ferme aussi |
| Fenêtre Windows Update terminée avec un avertissement | Se ferme | Attend |
| Erreur bloquante, avertissement rouge, étapes décochées en fin de phase | Attend | Attend |

Un clic dans le texte ou dans la liste arrête le compte à rebours : la fenêtre attend alors une réponse. Le redémarrage a son propre réglage.

## Étapes disponibles
Les étapes sont ajoutées une par une. Une phase sans étape affiche « Aucun script trouvé » et le programme s'arrête là.

Chaque étape a sa page dans `docs/scripts`, au nom du script.

| Phase | Étape | Rôle |
|---|---|---|
| 1 | [`010-verifications`](scripts/010-verifications.md) | Contrôle le PC sans rien changer |
| 1 | [`020-pilotes`](scripts/020-pilotes.md) | Installe les pilotes par Windows Update |
| 1 | [`030-windows-update`](scripts/030-windows-update.md) | Installe les mises à jour de Windows, redémarrages compris |
| 1 | [`040-hostname`](scripts/040-hostname.md) | Demande le nom du PC et le renomme |
| 1 | [`050-admin-local`](scripts/050-admin-local.md) | Active le compte Administrateur, applique son mot de passe et ouvre sa session au redémarrage |
| 2 | [`010-fin-connexion-auto`](scripts/010-fin-connexion-auto.md) | Efface le mot de passe gardé pour cette ouverture automatique |
| 2 | [`020-session-temporaire`](scripts/020-session-temporaire.md) | Demande quels utilisateurs supprimer du PC, avec leurs fichiers |
| 2 | [`030-integration-domaine`](scripts/030-integration-domaine.md) | Demande l'OU, joint le PC au domaine et écrit son numéro de série dans l'AD |
| 3 | [`010-logiciels-installateurs`](scripts/010-logiciels-installateurs.md) | Installe les `.exe` et `.msi` du dossier `InstallationPCData\software`, ceux avec des clics en premier |
| 3 | [`015-logiciels-winget`](scripts/015-logiciels-winget.md) | Demande quoi installer avec winget : logiciels courants, .NET, Visual C++, LibreOffice et Microsoft 365 |
| 3 | [`020-debloat`](scripts/020-debloat.md) | Supprime les applis préinstallées, coupe widgets, pubs et Recall, allège Edge |
| 3 | [`025-telemetrie`](scripts/025-telemetrie.md) | Coupe la télémétrie de Windows et de NVIDIA, et la localisation |
| 3 | [`030-systeme`](scripts/030-systeme.md) | Démarrage rapide coupé, IPv4 prioritaire, écran bleu détaillé, pavé numérique actif |
| 3 | [`035-menu-clic-droit`](scripts/035-menu-clic-droit.md) | Remet le menu clic droit classique de Windows 11 |
| 3 | [`040-cles-registre`](scripts/040-cles-registre.md) | Applique les fichiers `.reg` du dossier `InstallationPCData\registre` |
| 3 | [`045-ecran-verrouillage`](scripts/045-ecran-verrouillage.md) | Met l'image de l'écran de verrouillage et empêche les utilisateurs d'en changer |
| 3 | [`055-raccourcis-windows`](scripts/055-raccourcis-windows.md) | Ajoute Son, Imprimantes et Cartes réseau au menu Démarrer de tous les utilisateurs |
| 4 | [`010-profil-default`](scripts/010-profil-default.md) | Préférences de départ des nouveaux utilisateurs |
| 4 | [`012-fond-ecran`](scripts/012-fond-ecran.md) | Fond d'écran de départ des nouveaux utilisateurs |
| 4 | [`014-eclairage-nocturne`](scripts/014-eclairage-nocturne.md) | Allume une fois l'éclairage nocturne pour chaque utilisateur |
| 4 | [`020-menu-demarrer-w10`](scripts/020-menu-demarrer-w10.md) | Menu Démarrer de départ des nouveaux utilisateurs, Windows 10 |
| 4 | [`025-menu-demarrer-w11`](scripts/025-menu-demarrer-w11.md) | Menu Démarrer de départ des nouveaux utilisateurs, Windows 11 |
| 4 | [`030-applis-par-defaut`](scripts/030-applis-par-defaut.md) | Demande les applications par défaut des nouveaux utilisateurs : navigateur, PDF, vidéo, etc. |
| 4 | [`045-mode-utilisateur`](scripts/045-mode-utilisateur.md) | Ouvre **Configurer mon poste** à la première session des nouveaux utilisateurs |
| 4 | [`050-nettoyage-bureau`](scripts/050-nettoyage-bureau.md) | Enlève les raccourcis du Bureau public et du profil Default |
| 4 | [`999-nettoyage-disque`](scripts/999-nettoyage-disque.md) | Efface les fichiers temporaires et lance le Nettoyage de disque de Windows, après les autres étapes |
| 4 | [`controle-final`](scripts/controle-final.md) | Toujours en dernier : contrôle le PC et écrit son compte rendu |

## Mode utilisateur
**Configurer mon poste** est le même programme, lancé avec `-Utilisateur` : une fenêtre simple, avec une image par société et par étape. Il n'y a ni phases, ni droits administrateur, ni sonnerie, ni mise à jour.

- Son raccourci est créé au premier lancement d'InstallationPC, dans le menu Démarrer de tout le PC et dans le dossier d'installation. Un raccourci d'InstallationPC est créé aux deux mêmes endroits.
- Trois écrans :
  - **Choix de la société**, à la première ouverture. Aucune n'est choisie d'avance et rien ne démarre avant. Les fois suivantes, la dernière société choisie est reprise ; **Changer de société**, sur l'écran des images, permet d'en prendre une autre.
  - **Pas à pas**, seulement quand Windows ouvre le programme à la première session (raccourci avec `-PremiereSession`), ou avec le bouton **Me guider** : une étape à la fois. L'utilisateur la fait, la passe avec **Je n'en ai pas besoin**, ou va à une autre avec les images du bas.
  - **Images**, à chaque lancement à la main, ou avec **Voir tout** : l'état de chaque étape. Un clic lance ou refait l'étape. **Me guider** ouvre le pas à pas à la première étape qui reste à faire, **Tout lancer** enchaîne ce qui reste à faire, **Journaux** ouvre leur dossier.
  - Après un clic, une carte **Lancement en cours...** avec un cercle qui tourne reste affichée jusqu'à l'ouverture de la fenêtre de l'étape.
- Les couleurs suivent Windows, clair ou sombre. Le bouton soleil ou lune les change ; ce choix tient jusqu'à ce que Windows change de mode. Les fenêtres des étapes ont les mêmes couleurs.
- Les étapes sont dans `InstallationPCData\scripts\utilisateur`, avec les mêmes règles et les mêmes outils que les autres. Leur en-tête a cinq lignes de plus, facultatives, avec les accents :

  | En-tête | Valeur |
  |---|---|
  | `Nom` | Nom court sous l'image. Sans lui : `Titre` |
  | `Groupe` | Titre de la colonne : `Mon écran`, `Mes fichiers`, `Mon travail`, ou un nouveau. Sans lui : `Autres` |
  | `Image` | Nom d'une image de `icones\etapes`, sans `.png`. Une image `xxx-sombre.png` la remplace en sombre |
  | `Bouton` | Texte du bouton vert du pas à pas |
  | `Aide` | Une phrase qui dit à quoi sert l'étape |

- Les sociétés sont la liste de `reglages.json`, rubrique `Societes`. Une étape lit le choix avec `Get-Valeur 'Societe'`. L'image d'une société est celle de `icones\societes` qui a le même nom que son `FondEcran`, ou le nom donné dans le champ facultatif `Icone`. Elle peut être carrée, ou en largeur comme un logo (350 x 168). Une image `xxx-sombre.png` la remplace en sombre. Sans société dans les réglages, cet écran n'apparaît pas.
- L'avancement, les réponses et les journaux sont propres à chaque utilisateur, dans `%LOCALAPPDATA%\InstallationPC\InstallationPCData`.
- L'utilisateur ne peut pas modifier `reglages.json`, les scripts ni les images : le dossier du programme est en lecture seule pour lui. Une modification faite par l'administrateur compte dès l'étape suivante.
- Une étape ne doit rien écrire hors du profil de l'utilisateur, ni demander un redémarrage.
- Tout le code propre à ce mode est à la fin de `InstallationPC.ps1`, dans le bloc `MODE UTILISATEUR`. Un texte `xxx_utilisateur` du fichier de langue y remplace le texte `xxx`.

| Étape | Rôle |
|---|---|
| [`005-applis-par-defaut`](scripts/utilisateur-005-applis-par-defaut.md) | Listes déroulantes pour choisir les applications par défaut, à confirmer dans les Paramètres |
| [`010-fond-ecran`](scripts/utilisateur-010-fond-ecran.md) | Demande le fond d'écran : une image, un diaporama ou Windows à la une |
| [`015-theme-windows`](scripts/utilisateur-015-theme-windows.md) | Demande Windows en sombre ou en clair, avec une capture de chaque |
| [`020-lecteurs`](scripts/utilisateur-020-lecteurs.md) | Ajoute et retire les lecteurs réseau, avec le compte de chacun |
| [`030-imprimantes`](scripts/utilisateur-030-imprimantes.md) | Installe les imprimantes choisies sur les serveurs d'impression, triées par site, et celle par défaut |
| [`040-office`](scripts/utilisateur-040-office.md) | Ouvre Word pour connecter Office au compte de l'utilisateur, si Office est installé |
| [`050-outlook`](scripts/utilisateur-050-outlook.md) | Demande quel Outlook utiliser : web, Store ou classique, puis l'installe ou l'ouvre |
| [`060-onedrive`](scripts/utilisateur-060-onedrive.md) | Connecte OneDrive et ouvre sa fenêtre de sauvegarde, ou le retire du démarrage |
| [`070-signature`](scripts/utilisateur-070-signature.md) | Ouvre le générateur de signature mail, et ajoute la signature à Outlook classique |
| [`085-navigateurs`](scripts/utilisateur-085-navigateurs.md) | Ouvre les pages d'import des mots de passe et des favoris de Chrome, Edge et Firefox |
| [`999-raccourcis`](scripts/utilisateur-999-raccourcis.md) | Toujours en dernier : demande les raccourcis du Bureau, Outlook, navigateurs et autres logiciels |

## Réglages
Un seul fichier JSON pour toutes les étapes, avec une rubrique par sujet :

```json
{
  "NomPC": {
    "Prefixe": "PC-",
    "Suffixe": ""
  },
  "Domaine": {
    "Nom": "exemple.local",
    "OU": ["OU=Ordinateurs"]
  }
}
```

| Fichier | Rôle |
|---|---|
| `reglages.json`, à côté de `InstallationPC.ps1` | Vrais réglages. Copié dans le dossier d'installation, jamais remplacé par le dépôt |
| `InstallationPCData\scripts\reglages.json`, sur le dépôt | Exemple, utilisé pour une rubrique absente du premier |

Le dépôt est public : ne pas y mettre les vrais réglages. Sur un dépôt privé, ils peuvent aller directement dans `InstallationPCData\scripts\reglages.json`.
Sur un PC déjà installé, copier le fichier à la main dans le dossier d'installation.

### Dossier d'installation
Par défaut `C:\sources\InstallationPC`, écrit dans le programme (`$InstallFolder`, en haut du script).

- La fenêtre du premier lancement permet d'écrire un autre chemin, ou de le choisir dans la fenêtre de l'Explorateur avec **Parcourir**. Un avertissement rappelle que ce PC n'aura pas la même configuration que les autres, puis une confirmation est demandée.
- Sont refusés : le réseau, les clés et disques USB, un disque qui n'est pas en NTFS, les dossiers de Windows et des utilisateurs, les liens, et un dossier qui contient déjà d'autres fichiers.
- Le dossier choisi est noté dans le registre, `HKLM\SOFTWARE\InstallationPC`, valeur `Dossier`. Une nouvelle copie lancée depuis une clé met donc à jour le programme au bon endroit, sans reposer la question.
- Le dossier est en lecture seule pour les utilisateurs. Le programme le vérifie à chaque lancement et corrige si besoin. Les dossiers parents, comme `C:\sources`, gardent leurs droits : les utilisateurs peuvent y écrire, mais pas les renommer ni les supprimer. Avant la 1.21.7, un dossier parent sans autre contenu passait aussi en lecture seule ; ses droits normaux sont remis une fois par PC.
- Dans un script d'étape, ne jamais écrire ce chemin : utiliser `$Contexte.Racine`.

## Sonnerie
Dès qu'une fenêtre attend quelqu'un, un son déjà présent dans Windows tourne en boucle, sans pause. Aucun fichier son n'est ajouté. Il s'arrête :

- quand la fenêtre est validée ou fermée, compte à rebours compris ;
- dès que quelqu'un touche la souris ou le clavier. Il reprend après 1 minute sans action si la fenêtre attend toujours (`$ReposReprise`, dans `InstallationPC.ps1`).

Une fenêtre qui s'ouvre pendant que quelqu'un utilise le PC (une action depuis moins de 10 secondes) ne sonne pas tout de suite, mais après 1 minute sans action. Windows donne seulement l'heure de la dernière action : le programme ne voit ni les touches ni ce qui est fait.

- **Icône du haut-parleur**, en haut à droite de la fenêtre principale : un clic coupe ou remet le son. Elle change de dessin et de couleur quand le son est coupé. Le son est activé par défaut. Coupé, il le reste malgré les redémarrages et les changements de session, puis revient à la fin de la phase 4.
- **Curseur**, à côté : volume de la sonnerie seule. Au relâchement, un court extrait se joue si le son est activé. Le volume est gardé sur le PC, dans `config.json`.
- L'icône et le curseur agissent tout de suite, même quand un avertissement du programme bloque le reste de la fenêtre.
- **Volume de départ** : 25 %, dans `reglages.json`, tant que le curseur n'a pas servi sur le PC : `"Sonnerie": { "Volume": 25 }`.
- **Choix de la sonnerie** : Paramètres, puis **Options de préparation**. La liste montre les fichiers `Ring01` à `Ring10` et `Alarm01` à `Alarm10` de `C:\Windows\Media`. `Ring06` par défaut. Sans aucun de ces fichiers, pas de son.
- **Sonnent** : questions, identifiants, avertissements, erreurs, redémarrage, fin de phase, fenêtres des étapes, fenêtre Windows Update terminée, installateur qui attend des clics (jusqu'à la fin de cet installateur, avec les mêmes pauses).
- **Ne sonnent pas** : Paramètres, Options, Mises à jour, fenêtre Windows Update pendant le travail.
- Le volume de Windows n'est jamais modifié : 100 % sur le curseur correspond au volume réglé dans Windows.
- Seul le programme joue le son. Une étape lui signale sa fenêtre par les lignes `[SONNERIE] debut` et `[SONNERIE] fin`, écrites par `Show-FenetreEtape` : rien à ajouter dans un nouveau script. Si l'étape est coupée ou si le programme se ferme, le son s'arrête.

## PC gardé éveillé
Tant que la fenêtre d'InstallationPC est ouverte, même réduite, Windows ne met pas le PC en veille, n'éteint pas l'écran et ne lance pas l'écran de veille : la session ne se verrouille pas seule.

- Aucune touche n'est simulée et aucun réglage de Windows n'est modifié. La sonnerie reprend donc toujours après 1 minute sans action.
- Tout redevient normal dès que le programme se ferme, même après un plantage.
- **Configurer mon poste** n'est pas concerné : la session de l'utilisateur se verrouille comme d'habitude.
- Pas empêchés : `Windows + L`, le capot fermé, le bouton de mise en veille.
- À vérifier sur un PC du domaine : la stratégie « Ouverture de session interactive : limite d'inactivité de l'ordinateur », si une GPO la règle.

## Outils de `_commun.ps1`

| Commande | Effet |
|---|---|
| `Write-Detail`, `Write-Info`, `Write-Succes` | Message dans la console et le journal |
| `Write-Attention`, `Write-Erreur` | Message ; l'étape finira au mieux en avertissement |
| `Write-Avancement 40 'texte'` | Barre de progression |
| `Exit-Redemarrage` | Étape réussie, redémarrer, puis étape suivante |
| `Exit-Reprise` | Redémarrer, puis relancer la même étape |
| `Exit-Avertissement` | Terminée avec un avertissement |
| `Exit-Ignoree` | Rien à faire sur ce poste |
| `Exit-Erreur` | Échec |
| `Get-Identifiant 'Domaine'` | Identifiant prêt pour `-Credential` ; `'AdminLocal'` pour l'administrateur local |
| `Test-Identifiant 'Domaine'` | Faux si cet identifiant n'a pas été demandé, par exemple quand la phase 2 est sautée |
| `Get-NomDomaine` | Domaine saisi au lancement, pour `-DomainName` |
| `Get-NumeroSerie` | Numéro de série du PC, vide si le fabricant ne l'a pas renseigné |
| `Get-PeripheriqueEnDefaut` | Périphériques sans pilote ou en erreur |
| `Test-WindowsActive`, `Get-RaisonsRedemarrage` | Activation de Windows, redémarrage en attente |
| `Find-ControleurDomaine` | Contrôleur du domaine, ou rien s'il est introuvable |
| `Find-OrdinateurDomaine 'PC-001'` | Ordinateur de ce nom dans le domaine, ou rien |
| `Get-Identite $ordinateur` | Dit si cet ordinateur du domaine est ce PC : `meme`, `autre` ou `inconnu` |
| `Open-Annuaire` | Connexion à l'AD avec le compte administrateur du domaine, pour lire ou écrire |
| `Exit-Refus 'Domaine'` | Mot de passe refusé : il est redemandé une fois, puis l'étape attend un clic sur Reprendre |
| `Invoke-Programme` | Lance un installeur et contrôle son code retour |
| `Show-FenetreEtape` | Fenêtre avec des boutons, et sa propre icône Windows dans la barre des tâches. Avec un fichier de suivi : une liste et un avancement en plus. Avec `-Contenu` : des champs |
| `Show-FenetreCases` | Fenêtre avec une liste de cases à cocher, retourne le bouton choisi et les noms cochés |
| `Start-Sonnerie`, `Stop-Sonnerie` | Fait sonner le programme, seulement pour une fenêtre ouverte sans `Show-FenetreEtape` |
| `Find-LogicielInstalle 'Nom*'` | Nom et version d'un logiciel installé pour tout le PC, ou texte vide |
| `Write-SuiviFenetre` | Met à jour la liste et l'avancement de cette fenêtre |
| `Enable-ConnexionAuto`, `Disable-ConnexionAuto` | Ouvre une session toute seule au prochain démarrage, ou annule et efface le mot de passe gardé pour cela |
| `Invoke-Etape -Questions`, `Save-Reponse`, `Clear-Reponse` | Question posée au début de la phase, voir plus haut |
| `Get-MarqueIdentifiant 'AdminLocal'` | Texte qui change si ce mot de passe est modifié |
| `Get-Reglage 'NomPC'` | Rubrique de `reglages.json` |
| `Set-Registre`, `Set-Reglages` | Écrit une valeur du registre et la vérifie, ou une liste de valeurs |
| `Invoke-Profils` | Applique des réglages au profil Default, et avec `-Tous` aux utilisateurs déjà présents |
| `Set-Valeur`, `Get-Valeur` | Valeur gardée entre les étapes |

Ne jamais mettre de mot de passe dans un script ou une valeur. `Read-Host` ne fonctionne pas dans une étape.

Codes retour, pour un script sans `_commun.ps1` : 0 réussi, 3010 ou 1641 redémarrage, 101 avertissement, 102 ignorée, 103 reprise, 104 identifiant refusé, 105 question sans réponse, autre = erreur.
Une ligne `ATTENTION`, `ERREUR` ou écrite sur la sortie d'erreur transforme un succès en avertissement.

## Reprise
- L'avancement est écrit avant et après chaque étape. Une étape coupée est relancée, 5 essais au maximum, sauf si son en-tête `Essais` dit autre chose.
- Une tâche planifiée ouvre le programme quand un administrateur ouvre une session, et reprend la phase commencée si c'est la bonne session.
- Un raccourci reste sur le Bureau public. Le raccourci et la tâche sont retirés à la fin de la phase 4.
- **Chaque phase attend un clic sur Démarrer**, y compris la phase 4, qui se fait dans la même session que la phase 3. Une phase déjà commencée reprend seule après un redémarrage.
- Après une erreur bloquante, rien ne repart sans un clic.
- Après un avertissement, le programme propose un choix, et continue seul en mode automatique : continuer, relancer l'étape ou arrêter. Un redémarrage demandé par l'étape vient après ce choix. Pour ne pas attendre, décocher **S'arrêter à chaque avertissement pour choisir** dans les options ; l'avertissement reste dans le journal et dans la liste.
- Un redémarrage demandé est obligatoire avant de continuer.
- **Les redémarrages sont toujours réels.** Un compte à rebours les précède, avec un bouton **Plus tard**.

## Choisir et relancer les étapes
- **Cases à cocher :** chaque étape a sa case, cochée par défaut. Une étape décochée n'est pas exécutée. Le choix est gardé après un redémarrage ou un abandon, et se change aussi pendant une exécution. Repartir de zéro recoche tout.
- Quand toutes les étapes cochées sont faites, le programme demande s'il faut terminer la phase sans les autres. Répondre Non laisse la phase ouverte.
- **Relancer l'étape** agit sur l'étape sélectionnée, cochée ou non, dans n'importe quelle phase :
  - *Rien ne tourne* : l'étape est lancée seule, puis le programme s'arrête.
  - *Une autre étape tourne* : choisir **Après l'étape en cours** ou **Maintenant**. Dans ce second cas, l'étape en cours est arrêtée, puis reprise depuis son début après la relance.
  - *L'étape tourne déjà* : elle est arrêtée et recommencée.
  - Couper une étape affiche toujours un avertissement rouge avec une case à cocher : une installation en cours peut s'arrêter au milieu.
- Un avertissement s'affiche si la session n'est pas la bonne, si un redémarrage est en attente ou si l'étape est lancée en avance.

## Sauter une phase
Chaque bouton de phase, en haut, a une case cochée par défaut. La décocher saute la phase, après un avertissement rouge qui liste les étapes et les conséquences. Recocher ne demande rien.

- Les cases des étapes ne changent pas. Une étape d'une phase sautée peut toujours être relancée seule.
- La case se change tant que la phase et les suivantes n'ont pas commencé. Le choix est gardé après un redémarrage ou un abandon. Repartir de zéro recoche tout.
- **Mots de passe :** seuls ceux des phases gardées sont demandés, administrateur local pour la phase 1 et compte du domaine pour la phase 2. Ils sont effacés dès que plus aucune des phases 1 à 3 ne reste à faire.
- **Sans phase 1 :** le compte Administrateur n'est pas préparé, il faut ouvrir sa session à la main pour la phase 2.
- **Sans phase 2 :** les phases 3 et 4 acceptent tout administrateur, local ou du domaine. En phase 1, le domaine n'est pas vérifié. Si une phase d'avant a été faite, l'étape `010-fin-connexion-auto` passe quand même au début de la phase suivante, sinon le mot de passe administrateur resterait dans Windows.
- **Sans phase 4 :** le contrôle final et le compte rendu se font quand même. Ils suivent la dernière phase tout seuls, ou après le redémarrage si elle en demande un.
- Le compte rendu note chaque phase sautée.

## Forcer et abandonner
Ces actions affichent un avertissement rouge avec une case à cocher.

- **Forcer l'étape** agit sur l'étape sélectionnée, dans n'importe quelle phase. Cliquer sur une phase en haut affiche ses étapes.
  - *Exécuter seule* : lance l'étape, même déjà faite, en avance ou dans la mauvaise session, puis s'arrête. La reprise automatique attend ensuite un clic sur Reprendre.
  - *Marquer comme faite* : ne lance rien, la suite considère l'étape comme faite.
- **Abandonner** arrête l'étape en cours, puis retire les identifiants, le raccourci et la tâche planifiée. L'avancement et les journaux sont gardés.
- Abandonner **n'annule pas** ce qui a déjà été fait sur le PC.
- Après un abandon, le programme reste ouvert. Cliquer sur **Reprendre**, tout de suite ou après l'avoir relancé à la main. Il propose de **reprendre** au début de l'étape interrompue ou en erreur, ou de **repartir de zéro** (une copie datée de l'avancement est gardée). Les identifiants sont redemandés s'ils servent encore, et le raccourci et la tâche planifiée sont remis.

## Reset complet
**Paramètres** > **Reset complet** ouvre une liste, où rien n'est coché au départ :

- **InstallationPC** : remet le programme à neuf sur le PC, puis rouvre sa fenêtre d'installation.
- **Tous les utilisateurs**, ou seulement ceux cochés dessous : leur « Configurer mon poste » repart de zéro à sa prochaine ouverture.

Un avertissement rouge dit ensuite ce qui sera effacé.

Pour **InstallationPC** :
1. Il cherche une mise à jour et propose de l'installer avant : le programme repart alors avec la nouvelle version.
2. L'avertissement liste les fichiers ajoutés ou modifiés à la main dans `InstallationPCData` (installateurs, `.reg`...) ainsi que `reglages.json` à côté du programme : ils seraient perdus.
3. Sont effacés : `InstallationPCData` en entier, le dossier **InstallationPC** du Planificateur de tâches, les raccourcis du dossier du programme et du démarrage du profil Default, les valeurs de `HKLM\SOFTWARE\InstallationPC`, et l'ouverture automatique de session si elle attendait encore.
4. Restent `InstallationPC.ps1`, qui s'ouvre sur la fenêtre d'installation, et les raccourcis du menu Démarrer et du Bureau, avec l'icône de PowerShell jusqu'à l'installation. Si on ferme la fenêtre, le raccourci InstallationPC la rouvre.

- Ce que les étapes ont fait à Windows n'est pas annulé : nom, comptes, domaine, logiciels, réglages.
- Un utilisateur peut aussi remettre à zéro **son** « Configurer mon poste », sans droits administrateur : roue dentée en haut à droite, puis **Reset complet**.
- L'avancement d'un utilisateur est dans son profil, `%LOCALAPPDATA%\InstallationPC`. L'administrateur n'y efface rien : la clé `HKLM\SOFTWARE\InstallationPC\Resets` note les comptes cochés, et « Configurer mon poste » efface lui-même ses données.
- Entre le reset et l'installation, « Configurer mon poste » dit que le programme n'est pas installé.
- Reset d'InstallationPC impossible pendant une étape, ou si le programme est ouvert dans une autre session.
- Déploiement par GPO : jusqu'à l'installation suivante ou au prochain redémarrage de Windows, la tâche de la GPO ne réinstalle pas le programme. Après un redémarrage sans installation, elle le réinstalle et note le PC comme déjà préparé.

## Désinstallation
Pour enlever complètement le programme d'un PC et ne garder que `InstallationPC.ps1` : [DESINSTALLATION.md](DESINSTALLATION.md). Cette page donne le script, la liste de tout ce qui est supprimé (tâches planifiées, dossiers, registre, raccourcis, profils) et les commandes à la main.

Si une GPO déploie le programme, retirer d'abord le PC de la GPO, sinon elle le réinstalle.

## Identifiants
- Demandés au premier lancement : mot de passe de l'administrateur local, puis domaine, utilisateur et mot de passe de l'administrateur du domaine.
- Rien ne démarre après la saisie : décocher si besoin des étapes, puis cliquer sur **Démarrer** ou **Reprendre**.
- Chaque mot de passe a sa case **Voir** pour vérifier la saisie. Elles sont décochées à chaque ouverture.
- Chiffrés avec la clé du PC (DPAPI) dans `secrets\identifiants.json`, lisible par les seuls administrateurs. Le fichier est inutilisable sur un autre PC.
- Après un abandon, le domaine et l'utilisateur sont déjà remplis. À partir de la phase 2, ce compte est verrouillé : il suffit de son mot de passe. La case **Utiliser un autre compte** permet d'en changer, après un avertissement.
- En phases 3 et 4, un avertissement s'affiche aussi si la session Windows n'est plus celle qui avait commencé.
- En phase 4, aucun mot de passe n'est demandé : les étapes tournent avec la session ouverte.
- Masqués dans les journaux s'ils apparaissent tels quels (à partir de 4 caractères).
- Effacés à la fin de la phase 3, lors d'un abandon ou d'une remise à zéro. Si l'effacement échoue, la phase 3 reste ouverte.
- **Limite :** avant cela, un administrateur du poste peut les déchiffrer. Si une préparation est abandonnée, utiliser **Abandonner**.

## Dépôt
Les étapes viennent du dépôt GitHub [frbigblow/InstallationPC](https://github.com/frbigblow/InstallationPC), branche `main`.

- Le fichier `InstallationPC.ps1` seul suffit. À chaque lancement, il demande si le dépôt a changé. Si oui, il le télécharge et met à jour `InstallationPCData\scripts` et ses ressources. Si non, rien n'est téléchargé.
- **Modifier les étapes sur le dépôt**, pas sur le PC : une modification locale est remplacée au lancement suivant. L'ancien dossier reste dans `scripts.ancien`.
- Le journal, à droite dans la fenêtre, indique le résultat : dossier récupéré (avec les fichiers ajoutés `+`, modifiés `*` et retirés `-`), déjà à jour, ou dépôt injoignable.
- **Les ressources** sont dans `InstallationPCData`, au même endroit sur le dépôt, sur le PC et sur la clé USB. Une étape y accède avec `Get-DossierRessource 'software'`.

  | Dossier | Contenu |
  |---|---|
  | `software` | Installateurs, et outils dans un sous-dossier |
  | `registre` | Fichiers `.reg` |
  | `fonds-ecran` | Fonds d'écran des sociétés |
  | `ecran-verrouillage` | Images de l'écran de verrouillage |
  | `exemples` | Captures montrées dans les questions |
  | `icones` | Icône du mode utilisateur, images des étapes (`etapes`) et des sociétés (`societes`) |
  | `signature` | [Générateur de signature](GENERATEUR-SIGNATURE.md) : page d'exemple et réglages. La vraie se pose sur le PC ou la clé USB, jamais sur le dépôt |
  | `startmenu\windows10`, `startmenu\windows11` | Menu Démarrer |
  | `lang`, `themes` | Langues et thèmes de la template, téléchargés seulement quand on les choisit |

  - Pour une nouvelle ressource, créer un dossier dans `InstallationPCData` sur le dépôt : le programme le copie sans modification. Les noms `journaux`, `secrets`, `reponses`, `depot` et `compte-rendu` sont réservés, et les fichiers posés directement dans `InstallationPCData` sont ignorés.
  - Le programme ajoute les fichiers du dépôt et remplace ceux qu'il a lui-même mis. Un fichier ajouté ou modifié sur le PC n'est jamais effacé ni remplacé, et un fichier retiré du dépôt reste sur le PC.
  - Le dépôt est public : un installateur privé se met directement sur le PC, ou dans un dossier `InstallationPCData\software` à côté de `InstallationPC.ps1` sur la clé USB, copié à l'installation. **Ne jamais envoyer sur le dépôt le `InstallationPCData` d'un PC** : il contient aussi l'avancement et les identifiants chiffrés. Le `.gitignore` écarte ces fichiers, mais pas un envoi depuis le site de GitHub.
  - GitHub refuse un fichier de plus de 100 Mo. Quand le dépôt change, toute l'archive est téléchargée de nouveau, logiciels compris.
  - Avant la 1.9.0, les logiciels étaient dans `softwares`, à côté du programme. Ce dossier est déplacé au premier lancement, et toujours accepté sur une clé USB.
- Sans connexion, les étapes déjà présentes sont utilisées. S'il n'y en a aucune, un message demande de vérifier la connexion.
- Le programme signale dans le journal si le dépôt contient une autre version de `InstallationPC.ps1`, mais seule une release le met à jour.

Ces scripts sont lancés avec les droits administrateur : toute personne qui peut écrire sur la branche `main` peut donc agir sur les PC préparés.

**PC déjà en service :** une GPO peut installer le programme sans fenêtre, voir [DEPLOIEMENT-GPO.md](DEPLOIEMENT-GPO.md).

**Passage à Forgejo :** changer `$GithubOwner`, `$RepoUrl`, `$ApiUrl` et `$RawUrl`, en haut du script. `$UrlDepot` en découle. Le dépôt doit être lisible sans jeton depuis le réseau interne. Forgejo n'envoie pas d'ETag pour l'archive : le programme reconnaît un dépôt inchangé au numéro du commit, dans l'en-tête `Link`.

**Certificat d'un serveur interne :** si le certificat du dépôt vient de l'autorité du domaine, un PC pas encore dans le domaine ne le reconnaît pas. À l'ouverture, le programme demande alors s'il faut télécharger sans vérifier le certificat. **Oui** vaut pour ce serveur et ce certificat, jusqu'à la fermeture du programme. **Non** garde les étapes déjà présentes. Un certificat périmé ou au nom d'un autre serveur est toujours refusé. La question n'est pas posée à la reprise automatique après un redémarrage, ni par les tâches sans fenêtre (GPO, mise à jour), qui refusent toujours un certificat non reconnu.

## Données
Dans `InstallationPCData`, dans le [dossier d'installation](#dossier-dinstallation) :

| Élément | Contenu |
|---|---|
| `etat.json` (et `.bak`) | Avancement |
| `valeurs.json` | Valeurs partagées entre étapes |
| `reponses\` | Réponses aux questions, un fichier par étape |
| `compte-rendu\` | Compte rendu du contrôle final |
| `journaux\journal.log` | Journal complet |
| `journaux\phaseN\` | Un fichier par exécution d'étape |
| `scripts\`, `scripts.ancien\` | Étapes venues du dépôt, et leur version d'avant |
| `software\`, `registre\`, `startmenu\`... | Ressources, voir [Dépôt](#dépôt) |
| `lang\`, `themes\` | Langues et thèmes |
| `depot.json` | Dernière version reçue du dépôt |
| `maj.json`, `depot.verrou`, `temp\` | Date de la dernière mise à jour par la tâche système, verrou et fichiers temporaires |
| `depot\` | Archive du dépôt, effacée après chaque lancement |
| `secrets\` | Identifiants chiffrés, jusqu'à la fin de la phase 3 |
| `config.json` | Options, communes au poste |

Les utilisateurs ont le dossier en lecture seule, car la tâche lance ces scripts avec les droits administrateur.

## Options
Paramètres, puis **Options de préparation** : reprise automatique, compte à rebours, arrêt sur avertissement, mode automatique, lignes DEBUG, choix de la sonnerie, identifiants, choix de la phase et remise à zéro.

Dans **Paramètres** :
- **Raccourci dans le menu Démarrer**, coché par défaut. Il est visible dans toutes les sessions du PC. Il reste après la phase 4. Dans la session d'un utilisateur simple, Windows demande le compte d'un administrateur.
- **Réduire dans la zone de notification**, coché par défaut : réduire la fenêtre la range près de l'horloge. Elle reste visible au lancement des étapes.

## Écarts avec le framework de la template
- Paramètres : options retirées (démarrer avec Windows, raccourci sur le Bureau, réduire dans la barre des tâches, fermer après l'action principale), fenêtre raccourcie, bouton d'exemple remplacé par **Options de préparation**.
- Langues : le français remplace l'anglais comme langue intégrée et comme secours pour un texte manquant.
- `Update-RemoteList` et `Install-Resources` : les langues et les thèmes sont lus dans `InstallationPCData` sur le dépôt, et non plus à sa racine.
- Adresses du dépôt : regroupées dans `$RepoUrl`, `$ApiUrl` et `$RawUrl`, pour pouvoir passer à Forgejo. `Get-AssetUrl` n'accepte que les fichiers des releases de ce dépôt.
- `Show-FirstLaunch` : le bouton Parcourir ouvre la fenêtre de l'Explorateur (`Select-Dossier`), et non plus l'ancienne arborescence. Toujours utiliser `Select-Dossier` pour choisir un dossier.
- `Update-Integration` : le raccourci du menu Démarrer va dans le menu commun à toutes les sessions.

## Icône
Les fichiers sont dans `docs/img`. Le programme utilise leur copie en base64, en haut du script : `$AppIconBase64` (fenêtre, barre des tâches, raccourcis) et `$TrayIconBase64` (zone de notification). Pour changer l'icône, remplacer les fichiers `.ico` et ces deux textes, chacun sur une seule ligne.

## Mise à jour
- Relancer `Lancer.cmd` depuis une nouvelle copie remplace le programme et `InstallationPCData\scripts\` (l'ancien dossier devient `scripts.ancien`), complète les ressources et garde l'avancement.
- Au démarrage, le programme cherche une nouvelle « release » sur GitHub et propose de l'installer. La reprise automatique attend la réponse. Réglage : Paramètres, puis **Mises à jour**.
- La mise à jour ne remplace que `InstallationPC.ps1` et garde l'ancien en `.bak`. `InstallationPCData\scripts\` et les ressources suivent la branche `main` à chaque lancement, sans release.
- **« Configurer mon poste » met aussi le programme à jour, sans droits administrateur.** À son ouverture, il démarre la tâche planifiée **Mise a jour du programme**, qui tourne en compte système : dernière release, puis `InstallationPCData\scripts\` et ressources de la branche `main`. Il attend 30 secondes au plus. Sans réseau, il s'ouvre avec la version présente.
  - Un utilisateur peut seulement démarrer la tâche. Il ne peut ni la modifier, ni choisir l'adresse ou les fichiers, et le dossier du programme reste en lecture seule pour lui.
  - Le dossier `scripts` n'est pas remplacé pendant qu'une étape tourne : la mise à jour se fait à l'ouverture suivante.
  - Le compte système n'utilise pas le proxy réglé dans la session de l'utilisateur.
  - Conséquence : ce qui est publié sur le dépôt arrive seul sur les PC, avec tous les droits. Protéger le compte du dépôt par une double authentification.
- Les tâches planifiées sont dans le dossier **InstallationPC** du Planificateur de tâches : **Reprise de la preparation**, retirée à la fin, et **Mise a jour du programme**, gardée.
- Pour publier une version : changer `$Version` dans `InstallationPC.ps1` et envoyer sur `main`. L'action `.github/workflows/release.yml` crée la release `vX.Y.Z` avec le programme et sa somme de contrôle.

## Limites
- Une stratégie de groupe qui impose des scripts signés bloquerait les étapes après l'entrée dans le domaine.
- Seuls le français et le thème sombre sont dans le script. L'anglais et le thème clair sont proposés dans Paramètres avec une flèche, et téléchargés depuis GitHub seulement quand on les choisit. `InstallationPCData\lang\fr.json` est une copie des textes du script.
