# 025-menu-demarrer-w11 : Menu Démarrer Windows 11

Phase 4, script [`InstallationPCData/scripts/phase4/025-menu-demarrer-w11.ps1`](../../InstallationPCData/scripts/phase4/025-menu-demarrer-w11.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Copie dans le profil Default un menu Démarrer préparé sur un PC modèle. Chaque nouvel utilisateur commence avec ce menu et peut ensuite le modifier.

## Préparer le modèle
1. Sur un PC Windows 11, installer les logiciels à épingler, comme sur un PC préparé par InstallationPC.
2. Arranger le menu Démarrer : épingles, dossiers.
3. Copier `InstallationPCData\startmenu\windows11\Exporter-menu-w11.cmd` sur ce PC et double-cliquer dessus, dans la même session, sans « Exécuter en tant qu'administrateur ». Sur l'autre Windows, il prévient et n'exporte rien.
4. Poser le fichier créé, `start2.bin`, dans `InstallationPCData\startmenu\windows11`, sur la clé USB ou sur le PC à préparer.

Le modèle n'est pas sur le dépôt, car il est public. Il n'est jamais effacé ni remplacé par une mise à jour.

## À savoir
- La case n'est cochée d'office que sous Windows 11.
- Sans modèle, l'étape finit en avertissement et le menu de Windows est gardé.
- L'épingle d'un logiciel absent du PC n'apparaît pas : l'installer avant, en phase 3.
- Les utilisateurs qui ont déjà un profil sur le PC gardent leur menu.
- **Astuce non officielle.** `start2.bin` est le fichier interne où Windows 11 garde les épingles. La méthode de Microsoft (`ConfigureStartPins`) ne gère pas les dossiers. Une mise à jour de Windows peut casser cette copie : refaire alors le modèle sur un PC à jour, puis essayer avec un nouvel utilisateur.
- L'étape ne pose pas de question et ne redémarre pas le PC. Elle peut être relancée sans risque.
