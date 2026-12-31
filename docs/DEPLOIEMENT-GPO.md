# Déploiement par GPO

Installe InstallationPC et « Configurer mon poste » sur les PC **déjà dans le domaine et déjà configurés**, sans aucune fenêtre. Aucune phase n'est lancée : le PC est noté comme déjà préparé.

## Ce que fait le mode silencieux
La tâche lance `InstallationPC.ps1 -Silencieux` en compte système.

| Situation | Action |
|---|---|
| Programme absent | Installation dans `C:\sources\InstallationPC`, scripts et ressources du dépôt compris |
| Programme installé | Mise à jour, puis remise en place de ce qui manque dans la liste ci-dessous |
| Préparation en cours | Rien. La GPO arrive dès l'entrée dans le domaine, en phase 2 |
| Windows Server | Rien, avec une erreur |

Sont créés, et remis s'ils manquent :
- les raccourcis InstallationPC et Configurer mon poste, dans le menu Démarrer de toutes les sessions et dans le dossier du programme ;
- l'ouverture de « Configurer mon poste » à la première session des **prochains** utilisateurs. Rien ne s'ouvre pour un administrateur ;
- la tâche « Mise à jour du programme ».

InstallationPC demande toujours un compte administrateur. « Configurer mon poste » n'en demande pas.

**Sécurité**
- `C:\sources\InstallationPC` est en lecture seule pour les utilisateurs. Ils peuvent écrire dans `C:\sources`, mais pas le renommer ni le supprimer.
- Un dossier `C:\sources\InstallationPC` qui ne vient pas du programme est renommé en `InstallationPC.ancien-date`, jamais utilisé ni effacé.

## Avant de commencer
- L'adresse de `InstallationPC.ps1` doit s'ouvrir **sans compte ni jeton** depuis le réseau interne. Un jeton écrit dans une GPO est lisible par tout le domaine.
- L'adresse doit être en `https`, avec un certificat que les PC acceptent.
- Le dépôt doit contenir les vrais réglages (`InstallationPCData\scripts\reglages.json`) : sociétés, lecteurs, imprimantes. Avec le dépôt public d'essai, les utilisateurs verraient « Societe A ».
- Toute personne qui peut écrire sur la branche `main` peut agir sur tous les PC : limiter ces comptes et activer la double authentification.
- Si une GPO impose déjà la stratégie d'exécution de PowerShell (`AllSigned` ou `RemoteSigned`), elle passe avant `-ExecutionPolicy Bypass`.

## 1. La tâche planifiée
Dans la console de gestion des stratégies de groupe, créer une GPO liée à l'OU des PC, puis :

**Configuration ordinateur > Préférences > Paramètres du Panneau de configuration > Tâches planifiées > Nouveau > Tâche planifiée (au minimum Windows 7)**

| Onglet | Réglage |
|---|---|
| Général | Action : **Mettre à jour**. Nom : `Deploiement InstallationPC` |
| Général | Compte : `NT AUTHORITY\System`, exécuter même si l'utilisateur n'est pas connecté, avec les autorisations maximales |
| Déclencheurs | À chaque connexion au réseau : « Sur un événement », De base, journal `Microsoft-Windows-NetworkProfile/Operational`, source `NetworkProfile`, ID `10000`, reporter la tâche de 1 minute |
| Déclencheurs | En secours : tous les jours à 10:00, délai aléatoire de 1 heure |
| Actions | Démarrer un programme : `powershell.exe`, avec les arguments ci-dessous |
| Conditions | Décocher « uniquement si l'ordinateur est relié au secteur », cocher « uniquement si une connexion réseau est disponible » |
| Paramètres | Exécuter dès que possible si un démarrage est manqué. Arrêter après 1 heure |

Arguments, sur une seule ligne, avec la vraie adresse à la place de `https://ADRESSE/InstallationPC.ps1` :

```text
-NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $d=[string](Get-ItemProperty HKLM:\SOFTWARE\InstallationPC -ErrorAction SilentlyContinue).Dossier; $f=$d+'\InstallationPC.ps1'; $n=-not $d -or -not (Test-Path $f); if($n){$f=$env:windir+'\InstallationPC.ps1'; [Net.ServicePointManager]::SecurityProtocol='Tls12'; $ProgressPreference='SilentlyContinue'; Invoke-WebRequest 'https://ADRESSE/InstallationPC.ps1' -UseBasicParsing -OutFile $f}; & powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File $f -Relaunched -Silencieux; $c=$LASTEXITCODE; if($n){Remove-Item $f}; exit $c"
```

Le fichier est téléchargé seulement si le programme est absent. Ensuite, la tâche lance la copie installée.

Adresse du fichier :
- Forgejo : `https://SERVEUR/PROPRIETAIRE/DEPOT/raw/branch/main/InstallationPC.ps1`
- GitHub, pour un essai : `https://raw.githubusercontent.com/frbigblow/InstallationPC/main/InstallationPC.ps1`

## 2. Le raccourci sur le Bureau des utilisateurs
Facultatif, et sans code. Dans une GPO liée à l'OU des **utilisateurs** :

**Configuration utilisateur > Préférences > Paramètres Windows > Raccourcis > Nouveau > Raccourci**

| Champ | Valeur |
|---|---|
| Action | Créer |
| Nom | `Configurer mon poste` |
| Emplacement | Bureau |
| Chemin cible | `C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe` |
| Arguments | `-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -STA -File "C:\sources\InstallationPC\InstallationPC.ps1" -Relaunched -Utilisateur` |
| Exécuter | Réduite |
| Fichier d'icône | `C:\sources\InstallationPC\InstallationPCData\icones\utilisateur.ico` |

Onglet **Commun** :
- **Exécuter dans le contexte de sécurité de l'utilisateur connecté** ;
- **Appliquer une fois et ne pas réappliquer** : un raccourci supprimé ne revient pas ;
- **Ciblage au niveau de l'élément** > Correspondance de fichier > Le fichier existe : `C:\sources\InstallationPC\InstallationPC.ps1`.

À vérifier sur un PC dont le Bureau est synchronisé par OneDrive. Un utilisateur qui a deux PC et un Bureau synchronisé partage le même raccourci entre les deux.

## 3. Essayer, puis étendre
1. Limiter d'abord la GPO à 2 ou 3 PC, avec un groupe dans le filtrage de sécurité.
2. Sur un PC : `gpupdate /force`, puis démarrer la tâche `Deploiement InstallationPC` dans le Planificateur.
3. Résultat de la tâche : `0x0` = fait ou rien à faire, `0x1` = erreur. Le détail est dans `C:\sources\InstallationPC\InstallationPCData\journaux\journal.log`.

## Suivre le parc
Facultatif. Dans `reglages.json`, rubrique `Deploiement`, `Dossier` : un partage où chaque PC écrit son fichier `NOM-DU-PC.csv`, avec le nom, la date, la version et le résultat. Le groupe « Ordinateurs du domaine » doit pouvoir y écrire.

Pour tout voir dans un seul tableau :

```powershell
Get-Content '\\SERVEUR\PARTAGE\*.csv' | ConvertFrom-Csv -Delimiter ';' -Header PC, Date, Version, Resultat | Out-GridView
```

## Arrêter
Supprimer la GPO ne retire ni la tâche ni le programme. Pour retirer la tâche, passer son action à **Supprimer** dans la GPO.
