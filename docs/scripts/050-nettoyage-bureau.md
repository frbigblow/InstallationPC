# 050-nettoyage-bureau : nettoyage du Bureau

Phase 4, script [`InstallationPCData/scripts/phase4/050-nettoyage-bureau.ps1`](../../InstallationPCData/scripts/phase4/050-nettoyage-bureau.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Donne un Bureau sans raccourcis aux futurs utilisateurs du PC. Sans fenêtre ni question.

- Enlève les raccourcis (`.lnk` et `.url`) du **Bureau public**, où les installateurs mettent en général les leurs, et du Bureau du **profil Default**. Les fichiers et les dossiers restent.
- Un raccourci dont l'équivalent n'existe pas dans le menu Démarrer y est déplacé au lieu d'être supprimé. Un raccourci vers un logiciel désinstallé est supprimé.
- Le raccourci d'InstallationPC reste : le programme l'enlève lui-même à la fin de la préparation.
- Active la stratégie [`RemoveDesktopShortcutDefault`](https://learn.microsoft.com/deployedge/microsoft-edge-update-policies#removedesktopshortcutdefault) d'Edge, qui enlève son raccourci du Bureau public à chaque mise à jour, sans toucher à celui d'un utilisateur.
- Les Bureaux des utilisateurs déjà présents ne changent pas.
- Chaque raccourci enlevé est noté dans le journal. L'étape peut être relancée sans risque.

## Raccourcis à garder

Dans `reglages.json`, le nom affiché sous l'icône, avec `*` si besoin :

```json
{ "Bureau": { "Garder": ["TeamViewer*"] } }
```

## Limites

- Edge peut poser son icône sur le Bureau d'un nouvel utilisateur à sa première ouverture.
- La mise à jour d'un autre logiciel peut remettre son raccourci sur le Bureau public. Il suffit alors de relancer l'étape.
