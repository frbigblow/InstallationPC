# 030-applis-par-defaut : Applications par défaut

Phase 4, script [`InstallationPCData/scripts/phase4/030-applis-par-defaut.ps1`](../../InstallationPCData/scripts/phase4/030-applis-par-defaut.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Règle les applications par défaut des futurs utilisateurs du PC. Chacun peut ensuite changer les siennes.

## Au début de la phase
Une fenêtre propose une application par catégorie. Fenêtre fermée : la phase ne démarre pas. **Ne rien changer** garde les choix de Windows.

| Catégorie | Proposée au départ | Autres choix |
|---|---|---|
| Navigateur | Chrome | Edge, Firefox |
| PDF | Foxit PDF Reader | Adobe Acrobat Reader, Edge, Chrome, Firefox |
| Vidéo | VLC | Application de Windows |
| Musique | VLC | Application de Windows |
| Images | Photos de Windows | Ne pas changer, Paint |
| Mail et agenda | Outlook classique | Ne pas changer |
| Archives | 7-Zip | Application de Windows |
| Texte | Bloc-notes | Ne pas changer |
| Word, Excel, PowerPoint, csv | Microsoft 365, sinon LibreOffice | Ne pas changer |

Seules les applications installées sont dans les listes. Si celle proposée au départ manque, la fenêtre le signale et choisit la suivante.

Les fichiers `.odt`, `.ods` et `.odp` ne sont pas demandés : LibreOffice s'il est installé, sinon Microsoft 365.

## Pour qui
- **Nouveaux utilisateurs :** Windows applique les choix à leur première ouverture de session sur ce PC.
- **Utilisateurs qui ont déjà un profil sur le PC :** rien ne change, y compris pour la session qui lance le programme.
- **Stratégie du domaine :** si une GPO « Définir un fichier de configuration des associations par défaut » existe, elle passe avant ces choix. L'étape finit alors en avertissement.

## À savoir
- L'étape complète la liste de Windows et l'importe avec [DISM](https://learn.microsoft.com/windows-hardware/manufacture/desktop/export-or-import-default-application-associations). La liste d'origine est gardée dans `InstallationPCData\applis-windows.xml` : ne pas supprimer ce fichier, il sert si l'étape est relancée.
- Une application installée après cette étape n'est pas prise en compte : relancer l'étape avant la première session de l'utilisateur.
- 7-Zip ne se déclare pas à Windows pendant son installation. L'étape le fait pour les archives.
- L'étape ne redémarre pas le PC et peut être relancée sans risque.

## Changer les choix
Au début du script : `$Categories` contient les types de fichiers et l'ordre des propositions, `$Applis` la façon de reconnaître chaque application.
