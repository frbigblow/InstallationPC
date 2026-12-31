# 010-profil-default : Profil Default

Phase 4, script [`InstallationPCData/scripts/phase4/010-profil-default.ps1`](../../InstallationPCData/scripts/phase4/010-profil-default.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Écrit les préférences de départ dans le profil Default. Windows le copie à la première ouverture de session de chaque nouvel utilisateur.

| Sujet | Effet |
|---|---|
| Mode sombre | Windows et applis |
| Barre des tâches | Icônes à gauche (Windows 11), bouton Vue des tâches masqué |
| Touches rémanentes | Plus de proposition en appuyant cinq fois sur Maj |
| Mode jeu | Coupé |
| Historique du presse-papiers | Activé (Windows + V), sur le PC seulement : rien n'est synchronisé avec d'autres appareils |
| Télémétrie Office | Coupée, pour Office 2016 et suivants, Microsoft 365 compris |

- **Les utilisateurs qui ont déjà un profil sur le PC ne changent pas**, y compris l'administrateur local et celui du domaine.
- Chacun peut ensuite modifier ses préférences.
- Les pubs, les suggestions et le menu clic droit classique sont réglés pour tous en phase 3, par les étapes [`020-debloat`](020-debloat.md) et [`035-menu-clic-droit`](035-menu-clic-droit.md).
- L'étape ne pose pas de question et ne redémarre pas le PC. Elle peut être relancée sans risque.

## Ouverture du profil

Vaut aussi pour les étapes `020-debloat`, `025-telemetrie`, `030-systeme`, `040-cles-registre` (phase 3) et `012-fond-ecran` (phase 4).

- Windows demande le droit « Restaurer des fichiers et des répertoires » pour ouvrir un profil. **Si une GPO le retire aux administrateurs**, le programme ouvre et referme le profil avec le compte système, par une tâche planifiée supprimée aussitôt. Le journal le signale. La GPO n'est pas modifiée.
- Un profil déjà ouvert par un autre programme est réutilisé.
- En cas d'échec, le journal donne le message de Windows.
