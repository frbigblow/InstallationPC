# 035-menu-clic-droit : Menu clic droit classique

Phase 3, script [`InstallationPCData/scripts/phase3/035-menu-clic-droit.ps1`](../../InstallationPCData/scripts/phase3/035-menu-clic-droit.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Remet le menu clic droit classique sous Windows 11. Sous Windows 10, qui a déjà ce menu, sa case est décochée d'office.

Ce réglage est propre à chaque utilisateur, et Windows ne le reprend pas depuis le profil Default. L'étape l'inscrit donc dans *Active Setup* : Windows l'applique une fois par utilisateur, à sa prochaine ouverture de session, avant d'afficher le Bureau. Une fenêtre noire peut apparaître un instant.

Il utilise deux clés. La seconde est nécessaire depuis la mise à jour KB5132061 de novembre 2026. **C'est une astuce non officielle : une prochaine mise à jour de Windows peut l'annuler.** Maj + clic droit ouvre toujours le menu classique.

**Pour l'annuler :** supprimer la clé `HKLM\SOFTWARE\Microsoft\Active Setup\Installed Components\InstallationPC-MenuClassique`, puis, chez chaque utilisateur, les deux clés de `HKCU\Software\Classes\CLSID` nommées dans le script.

L'étape ne pose pas de question et peut être relancée sans risque.
