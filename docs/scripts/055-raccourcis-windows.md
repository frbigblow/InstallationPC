# 055-raccourcis-windows : raccourcis Windows

Phase 3, script [`InstallationPCData/scripts/phase3/055-raccourcis-windows.ps1`](../../InstallationPCData/scripts/phase3/055-raccourcis-windows.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Ajoute trois raccourcis au menu Démarrer de tous les utilisateurs du PC, présents et futurs, dans la liste des applications. Ils ne sont pas épinglés.

| Raccourci | Ouvre | Icône de Windows |
|---|---|---|
| Son | `control.exe mmsys.cpl` | `mmsys.cpl,0` |
| Imprimantes | `explorer.exe shell:PrintersFolder` | `shell32.dll,16` |
| Cartes réseau | `control.exe ncpa.cpl` | `ncpa.cpl,0` |

## À savoir
- Mêmes raccourcis sous Windows 10 et 11. Essayés sous Windows 11 25H2 : les trois ouvrent la fenêtre classique, pas les Paramètres. À vérifier sous Windows 10.
- Pour en ajouter un, compléter la liste `$Raccourcis` en haut du script.
- Pour les retirer, les supprimer de `C:\ProgramData\Microsoft\Windows\Start Menu\Programs` et décocher l'étape.
