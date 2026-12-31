# 040-office : Office

Mode utilisateur, script [`InstallationPCData/scripts/utilisateur/040-office.ps1`](../../InstallationPCData/scripts/utilisateur/040-office.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Aide l'utilisateur à connecter Office à son compte Microsoft 365.

| Situation | Ce que fait l'étape |
|---|---|
| Ni Word ni Excel sur le PC | Une fenêtre le dit, l'étape est ignorée. LibreOffice ne compte pas |
| Office déjà connecté | Une fenêtre affiche le compte, l'étape est ignorée |
| Office pas connecté | Une fenêtre propose **Me connecter** ou **Je n'ai pas de licence** |

**Me connecter** ouvre Word, ou Excel si Word est absent. Office affiche lui-même la connexion Microsoft. L'étape continue quand l'application est fermée, 30 secondes après la connexion, ou au bout de 15 minutes. Sans connexion, elle finit en avertissement et peut être relancée.

**Je n'ai pas de licence** passe à la suite sans rien ouvrir. C'est le choix des licences Kiosk, qui n'ont pas les applications Office installées sur le PC. Sans licence, Word et Excel permettent seulement de lire et d'imprimer.

## À savoir
- Office est trouvé par la clé `App Paths` de Word et d'Excel, dans `HKEY_LOCAL_MACHINE`.
- Le compte est lu dans `HKEY_CURRENT_USER\Software\Microsoft\Office\16.0\Common\Identity\Identities`. L'étape ne vérifie pas la licence de ce compte.
- L'étape ne change aucun réglage et ne voit jamais le mot de passe.
