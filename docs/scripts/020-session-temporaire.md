# 020-session-temporaire : Suppression des utilisateurs

Phase 2, script [`InstallationPCData/scripts/phase2/020-session-temporaire.ps1`](../../InstallationPCData/scripts/phase2/020-session-temporaire.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Au début de la phase 2, une fenêtre liste les utilisateurs du PC et demande lesquels supprimer. **Rien n'est supprimé à ce moment.** Quand vient le tour de l'étape, pour chaque utilisateur coché, l'étape ferme sa session si elle est encore ouverte, puis supprime son compte et son profil : son dossier dans `C:\Users` et sa partie du registre.

> **Attention :** la suppression se fait sans corbeille. Tous les fichiers de ces utilisateurs (Bureau, Documents, Téléchargements) sont perdus. **Presque tout est coché au départ** : vérifier la liste avant de cliquer sur **Supprimer**.

Seul ce qui a été montré et coché est supprimé. La liste est relue juste avant : un compte ou un dossier apparu après la question est gardé, et l'administrateur local et la session en cours restent protégés.

## La liste

| Type | Case au départ |
|---|---|
| Session temporaire (phase 1) | Cochée |
| Compte local | Cochée |
| Profil sans compte : profil d'un compte local déjà supprimé | Cochée |
| Dossier sans compte : dossier de `C:\Users` qui n'est plus à personne | Cochée |
| Compte du domaine qui a un profil sur ce PC | Vide |
| Profil provisoire de Windows : `TEMP` ou `TEMP.…`, créé quand un vrai profil ne se charge pas | Vide |
| Administrateur local | Vide, impossible à cocher |
| Session en cours | Vide, impossible à cocher |

- La colonne **Taille** donne l'espace disque utilisé par chaque dossier. Elle se remplit fenêtre ouverte, en finissant par les comptes protégés. Une taille suivie de `...` augmente encore : inutile d'attendre pour choisir. Les fichiers OneDrive restés en ligne et les dossiers illisibles ne sont pas comptés.
- Cocher l'administrateur local ou la session en cours affiche un avertissement, et la case reste vide.
- Pour un compte du domaine, seul son profil est supprimé de ce PC. Le compte reste dans le domaine. Si le domaine ne répond pas, le nom du dossier est affiché à la place du nom du compte.
- `Default`, `Public` et les comptes internes de Windows (Invité, DefaultAccount, WDAGUtilityAccount) ne sont pas dans la liste.
- Les dossiers des comptes virtuels de Windows ne sont pas dans la liste non plus : `UMFD-0`, `DWM-1`, `….Font Driver Host`, `….Window Manager`, services, IIS. Ce ne sont pas des utilisateurs. Ils sont notés dans le journal.

## Les choix

| Choix | Suite |
|---|---|
| **Supprimer** | Garde le choix, la suppression se fait au tour de l'étape. Si rien n'est coché, la fenêtre le signale et reste ouverte |
| **Ne rien supprimer** | Rien n'est changé, l'étape est ignorée |
| Fenêtre fermée | La phase ne démarre pas. Étape relancée seule : erreur bloquante, rien n'est changé |

L'étape ne redémarre pas le PC. Elle peut être relancée sans risque : la liste montre seulement ce qui reste. S'il ne reste personne à supprimer, la fenêtre ne s'ouvre pas.

## En cas de problème

| Situation | Suite |
|---|---|
| Un compte ne peut pas être supprimé | Les autres sont traités, puis erreur bloquante |
| Le compte est supprimé, mais une partie du profil reste | Avertissement. Redémarrer le PC, puis relancer l'étape |

## Revenir en arrière
Impossible : ni les comptes ni leurs fichiers ne peuvent être récupérés.
