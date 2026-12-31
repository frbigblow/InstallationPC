# InstallationPC

<img src="docs/img/InstallationPC.png" width="128" alt="Icône d'InstallationPC">

Lanceur PowerShell 5.1 pour préparer les PC Windows 10/11, en 4 phases, avec reprise après redémarrage et changement de session.
Construit sur [BigBlow_PoshTemplate](https://github.com/frbigblow/BigBlow_PoshTemplate).

| Phase | Session |
|---|---|
| 1 | Session temporaire (compte local administrateur) |
| 2 | Administrateur local intégré |
| 3 | Administrateur du domaine |
| 4 | Administrateur du domaine : configuration du profil Default |

## Lancer
1. Copier `Lancer.cmd` sur une clé USB ou sur le PC (pas depuis un lecteur réseau). Seul, il télécharge `InstallationPC.ps1`, sans vérifier le certificat si le PC ne le reconnaît pas ; avec ce fichier à côté de lui, il ne télécharge rien. Un clic droit **Exécuter avec PowerShell** sur le `.ps1` ne marche pas sur un PC neuf : Windows y bloque les scripts. Le dossier `InstallationPCData`, avec les scripts et les ressources, est téléchargé depuis ce dépôt ; sans connexion Internet, copier le dossier complet. Pour un logiciel privé, le mettre dans un dossier `InstallationPCData\software` à côté du fichier. Ajouter à côté son `reglages.json` (préfixe et suffixe des noms de PC), sur le modèle de `InstallationPCData/scripts/reglages.json`.
2. Double-cliquer sur `Lancer.cmd`, accepter l'UAC, puis confirmer. Une fois le programme installé, le fichier `InstallationPC.ps1` lancé depuis un disque interne est supprimé. Il est gardé sur une clé ou un disque USB, ou si des scripts ou des ressources dans `InstallationPCData` sont à côté.
3. Le programme s'installe dans `C:\sources\InstallationPC`. La fenêtre du premier lancement permet de changer ce dossier, avec un avertissement. Saisir les identifiants, puis cliquer sur **Démarrer**.

**Tester d'abord dans une machine virtuelle** : le programme change les droits du dossier, crée une tâche planifiée et un raccourci sur le Bureau public.

Les étapes sont ajoutées une par une. Pour l'instant, la phase 1 contient la vérification du poste, qui lit le PC sans rien modifier, les pilotes et les mises à jour de Windows, **qui sont vraiment installés** par Windows Update, le nom du PC, **qui est vraiment changé**, puis le compte Administrateur, **vraiment activé avec son mot de passe**. La phase 2 contient la fin de l'ouverture automatique de sa session, puis la suppression des utilisateurs choisis, **avec leurs fichiers**. Les questions sont posées au début de chaque phase, puis tout s'enchaîne. Le réglage `$Installer`, en haut de `020-pilotes.ps1` et de `030-windows-update.ps1`, choisit entre installer (`$true`) et lister (`$false`). Les redémarrages sont réels, après un compte à rebours. Voir [docs/DOCUMENTATION.md](docs/DOCUMENTATION.md) pour ajouter une étape.

Le script qui prépare chaque utilisateur est un projet séparé.
